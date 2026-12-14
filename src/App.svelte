<script lang="ts">
  import { onMount } from 'svelte';
  import { startTicker } from './lib/ticker.svelte';
  import { dismiss, notices } from './lib/notify.svelte';
  import TradeWindow from './components/TradeWindow.svelte';
  import AutoDismantleSheet from './components/AutoDismantleSheet.svelte';
  import { salv } from './lib/autosalv.svelte';
  import PvpArena from './components/PvpArena.svelte';
  import NewVersion from './components/NewVersion.svelte';
  import { startPvpWatch } from './lib/pvp.svelte';
  import { configured } from './lib/supabase';
  import { game, initAuth, onIsle, refresh, signOut, wandererOpen } from './lib/game.svelte';
  import SetupNeeded from './components/SetupNeeded.svelte';
  // v0.21.0: big windows that most sessions never open (guide, admin, patch notes, skill tree) load on first use,
  // so the game starts from a much smaller download.
  const loadWhatsNew = () => import('./components/WhatsNew.svelte');
  const loadGuide = () => import('./components/Guide.svelte');
  const loadGuideRu = () => import('./components/GuideRu.svelte');
  const loadAdmin = () => import('./components/Admin.svelte');
  const loadSkillTree = () => import('./components/SkillTree.svelte');
  import Login from './components/Login.svelte';
  import CreateHero from './components/CreateHero.svelte';
  import RacePicker from './components/RacePicker.svelte';
  import SidePicker from './components/SidePicker.svelte';
  import StoryScene from './components/StoryScene.svelte';
  import DialogueWindow from './components/DialogueWindow.svelte';
  import Social from './components/Social.svelte';
  import { mail, countMail } from './lib/mail.svelte';
  import { friends, loadFriends, noticeOnline } from './lib/friends.svelte';
  import NewPassword from './components/NewPassword.svelte';
  import HeroBar from './components/HeroBar.svelte';
  import Adventure from './components/Adventure.svelte';
  import Hero from './components/Hero.svelte';
  import Boss from './components/Boss.svelte';
  import Chat from './components/Chat.svelte';
  import { i18n } from './lib/i18n/index.svelte';
  import Skills from './components/Skills.svelte';
  import QuestLog from './components/QuestLog.svelte';
  import Guild from './components/Guild.svelte';
  import Settings from './components/Settings.svelte';
  import Pouch from './components/Pouch.svelte';
  import { prefs, savePrefs } from './lib/prefs.svelte';
  import { chat } from './lib/chat.svelte';
  import { guild, loadGuild, stopGuild } from './lib/guild.svelte';
  import { loadSieges, stopSieges, watchSieges } from './lib/siege.svelte';
  import { loadSettlements, stopSettlements, watchSettlements } from './lib/settlement.svelte';
  import { city, loadCity, myQuests, refreshQuests, story, PROLOGUE } from './lib/city.svelte';

  type Tab = 'adventure' | 'quests' | 'hero' | 'perks' | 'guild' | 'friends' | 'boss' | 'chat' | 'admin';
  let tab = $state<Tab>('adventure');
  let notesOpen = $state(false);
  let guideOldRu = $state(false);
  let perksView = $state<'skills' | 'perks'>('skills');
  // v0.14.3: the skill tree is a workspace, so like the map it takes the whole window.
  const treeView = $derived(tab === 'perks' && perksView === 'perks');
  let allNotes = $state(false);
  let settingsOpen = $state(false);
  // v0.9.1: the chat can be folded away on wide screens; the game then takes the whole width.
  let narrow = $state(typeof window !== 'undefined' && window.matchMedia('(max-width: 860px)').matches);
  onMount(() => {
    const mq = window.matchMedia('(max-width: 860px)');
    const on = () => (narrow = mq.matches);
    mq.addEventListener('change', on);
    return () => mq.removeEventListener('change', on);
  });
  // v0.14.3: on the skill tree the chat starts folded so that it never covers the tree;
  // opening it there lasts until you leave the tree and does not change the saved choice.
  let treeChat = $state(false);
  $effect(() => { if (!treeView) treeChat = false; });
  const chatFolded = $derived(treeView && !narrow ? !treeChat : prefs.chatHidden);
  const chatVisible = $derived(narrow ? tab === 'chat' : !chatFolded);
  function setChatHidden(v: boolean) {
    if (treeView) { treeChat = !v; return; }
    prefs.chatHidden = v;
    savePrefs();
  }

  onMount(() => {
    if (!configured) return;
    void initAuth();
    startTicker();
    if (localStorage.getItem('tv-seen-version') !== __APP_VERSION__) notesOpen = true;
  });

  // v0.21.5: a brand-new hero hears the prologue once, after choosing a race (and after the patch notes).
  $effect(() => {
    const ch = game.me?.character;
    if (!ch || !ch.race || ch.side || ch.level > 1 || ch.kills > 0 || notesOpen) return;
    const k = `tv-prologue-${ch.id}`;
    if (localStorage.getItem(k)) return;
    localStorage.setItem(k, '1');
    story.scene = { ...PROLOGUE };
  });

  $effect(() => {
    if (game.wantTab) {
      // The city lives inside the Adventure tab since v0.4.1.
      tab = (game.wantTab === 'city' ? 'adventure' : game.wantTab) as Tab;
      if (game.wantTab === 'city') game.mapOpen = false;
      game.wantTab = null;
    }
  });

  // Quest progress for the quest log and the monster markers: load once, then again whenever a fight ends
  // (a new journal line) or a fight starts or stops.
  let questsLoaded = false;
  $effect(() => {
    const me = game.me;
    void me?.log[0]?.id;
    void me?.battle?.id;
    void me?.character.location;
    if (!me) return;
    if (!questsLoaded) {
      questsLoaded = true;
      void loadCity();
    } else refreshQuests();
  });
  // v0.15.0: challenges and live fights are watched from every screen.
  $effect(() => {
    if (!game.me?.character.id) return;
    return startPvpWatch();
  });
  // Guild roster and guild chat follow the signed-in hero (v0.4.4).
  let guildFor: string | null = null;
  $effect(() => {
    const id = game.me?.character.id ?? null;
    if (id === guildFor) return;
    guildFor = id;
    if (id) {
      void loadGuild();
      void loadSieges();
      watchSieges();
      void loadSettlements();
      watchSettlements();
    } else {
      stopGuild();
      stopSieges();
      stopSettlements();
    }
  });
  const guildAsks = $derived(guild.mine?.rank && guild.mine.rank !== 'member' ? (guild.mine.requests?.length ?? 0) > 0 : false);

  // v0.9.3: classless heroes have no tree or specialization to pick, so no dot until the Wanderer's Path opens.
  const skillsDot = $derived.by(() => {
    const me = game.me;
    if (!me) return false;
    const c = me.character;
    if (!c.class) return wandererOpen() && (me.perk_points > 0 || (me.masteries?.length ?? 0) < (me.mastery_slots ?? 0));
    // v0.13.8: a subclass waits at level 10 and a specialization at level 20 (older servers: 5 and a second at 25).
    const ladder = me.spec_level !== undefined;
    return me.perk_points > 0 || (me.branch_points ?? 0) > 0 || (ladder ? (c.level >= (me.role_level ?? 10) && !c.role) || (c.level >= (me.spec_level ?? 20) && !!c.role && !c.subclass) : c.level >= 5 && !c.subclass) ||
      (me.masteries?.length ?? 0) < (me.mastery_slots ?? 0) ||
      (!ladder && !!c.subclass && !c.subclass2 && c.level >= (me.second_spec_level ?? 25));
  });
  const questsReady = $derived(city.state ? myQuests().some((q) => q.status === 'ready') : false);

  const tabs = $derived<{ id: Tab; label: string; mobileOnly?: boolean; desktopOnly?: boolean }[]>([
    { id: 'adventure', label: 'Adventure' },
    { id: 'quests', label: 'Quests' },
    { id: 'hero', label: 'Hero' },
    { id: 'perks', label: 'Skills' },
    { id: 'guild', label: 'Guild' },
    { id: 'friends', label: 'Social' },
    { id: 'boss', label: 'Boss' },
    { id: 'chat', label: 'Chat', mobileOnly: true },
    // v0.5.5: on phones the Admin tab moves to a small button in the hero bar, so 8 tabs never overflow.
    ...(game.isAdmin ? [{ id: 'admin' as Tab, label: 'Admin', desktopOnly: true }] : []),
  ]);

  // v0.8.4: P opens or closes the consumables pouch from anywhere (not while typing).
  // v0.8.6: Escape closes the open window even when nothing inside it has focus.
  function onKey(e: KeyboardEvent) {
    const t = e.target as HTMLElement | null;
    if (e.ctrlKey || e.metaKey || e.altKey || !game.me) return;
    if (e.key === 'Escape') {
      if (t?.closest?.('[role="dialog"]')) return; // the window handles its own Escape
      if (settingsOpen) settingsOpen = false;
      else if (game.guideOpen) game.guideOpen = false;
      else if (game.pouchOpen) game.pouchOpen = false;
      return;
    }
    if (t && (t instanceof HTMLInputElement || t instanceof HTMLTextAreaElement || t instanceof HTMLSelectElement || t.isContentEditable)) return;
    if (e.key.toLowerCase() === 'p') { e.preventDefault(); game.pouchOpen = !game.pouchOpen; }
  }
  // v0.19.7: friends: load once a hero is in, refresh every 3 minutes, and say when a friend comes online.
  let friendsFor = '';
  $effect(() => {
    const id = game.me?.character.id ?? '';
    if (id && id !== friendsFor) { friendsFor = id; void loadFriends(); void countMail(); }
  });
  $effect(() => {
    const h = setInterval(() => { if (game.me) void loadFriends(); }, 180_000);
    // v0.19.8: unread mail for the tab dot.
    const m = setInterval(() => { if (game.me) void countMail(); }, 120_000);
    return () => { clearInterval(h); clearInterval(m); };
  });
  $effect(() => { noticeOnline([...game.online]); });
</script>

<svelte:window onkeydown={onKey} />

{#if !configured}
  <SetupNeeded />
{:else if !game.ready}
  <p class="muted" style="text-align:center;margin-top:30vh">Lighting the lanterns…</p>
{:else if !game.session}
  <Login />
{:else if game.passwordRecovery}
  <NewPassword />
{:else if game.banned}
  <div class="panel stack banned">
    <h2>⛔ Banned</h2>
    <p>{game.banned}</p>
    <p class="small muted">If you think this is a mistake, contact the admins.</p>
    <div class="row"><button onclick={() => void refresh()}>Check again</button><button onclick={() => void signOut()}>Log out</button></div>
  </div>
{:else if !game.me}
  <CreateHero />
{:else}
  <div class="layout" class:wide={prefs.chatHidden} class:mapmode={tab === 'adventure' || treeView}>
    <header>
      <HeroBar adminActive={tab === 'admin'} onsettings={() => (settingsOpen = true)} />
    </header>
    <nav>
      {#each tabs as t (t.id)}
        <button class:active={tab === t.id} class:mobile-only={t.mobileOnly} class:desktop-only={t.desktopOnly} onclick={() => (tab = t.id)}>
          {t.label}
          {#if (t.id === 'quests' && questsReady) || (t.id === 'guild' && guildAsks) || (t.id === 'friends' && (friends.incoming.length > 0 || mail.unread > 0)) || (t.id === 'hero' && game.me.character.stat_points > 0) || (t.id === 'perks' && skillsDot)}<span class="dot"></span>{/if}
        </button>
      {/each}
      <button
        class="news"
        onclick={() => {
          allNotes = true;
          notesOpen = true;
        }}>v{__APP_VERSION__}</button
      >
    </nav>
    <main class:hide-on-mobile={tab === 'chat'} class:mapmain={tab === 'adventure'} class:treemain={treeView}>
      {#if tab === 'adventure' || tab === 'chat'}<Adventure />{/if}
      {#if tab === 'quests'}<QuestLog />{/if}
      {#if tab === 'hero'}<Hero />{/if}
      {#if tab === 'perks'}
        <div class="subnav">
          <button class:active={perksView === 'skills'} onclick={() => (perksView = 'skills')}>Skills</button>
          <button class:active={perksView === 'perks'} onclick={() => (perksView = 'perks')}>Skill tree</button>
        </div>
        {#if perksView === 'skills'}<Skills />{:else}{#await loadSkillTree() then m}<m.default />{/await}{/if}
      {/if}
      {#if tab === 'guild'}<Guild />{/if}
      {#if tab === 'friends'}<Social />{/if}
      {#if tab === 'boss'}<Boss />{/if}
      {#if tab === 'admin' && game.isAdmin}{#await loadAdmin() then m}<m.default />{/await}{/if}
    </main>
    <aside class:show-on-mobile={tab === 'chat'} class:folded={chatFolded}>
      <Chat visible={chatVisible} onhide={narrow ? undefined : () => setChatHidden(true)} />
    </aside>
    {#if chatFolded && !narrow}
      <button class="chat-open" class:left={treeView} title="Show the chat" onclick={() => setChatHidden(false)}>
        💬 Chat{#if chat.unreadTotal > 0}<span class="cn">{chat.unreadTotal > 99 ? '99+' : chat.unreadTotal}</span>{/if}
      </button>
    {/if}
  </div>
{/if}

{#if game.me && !game.me.character.race}
  <RacePicker />
{:else if game.me && !game.me.character.side && story.board}
  <!-- v0.21.5: on Hearthmoor Isle the banner is chosen at the harbour, from the Harbourmaster. -->
  <SidePicker onclose={() => (story.board = false)} />
{:else if game.me && !game.me.character.side && game.me.character.level >= 6 && game.zones.length > 0 && !onIsle()}
  <SidePicker />
{/if}

{#if game.me}
  <StoryScene />
  <DialogueWindow />
  <TradeWindow />
  <PvpArena />
  <NewVersion />
{/if}

{#if notesOpen}
  {#await loadWhatsNew() then m}<m.default all={allNotes} onclose={() => (notesOpen = false)} />{/await}
{/if}

{#if settingsOpen && game.me}
  <Settings onclose={() => (settingsOpen = false)} onnews={() => { allNotes = true; notesOpen = true; }} />
{/if}

{#if game.pouchOpen && game.me}
  <Pouch onclose={() => (game.pouchOpen = false)} />
{/if}

{#if game.guideOpen}
  <!-- v0.14.8: the Russian guide stopped at v0.8.6, so Russian players get the full English one, with a way to the old text. -->
  {#if i18n.lang === 'ru' && guideOldRu}
    {#await loadGuideRu() then m}<m.default onclose={() => { game.guideOpen = false; guideOldRu = false; }} />{/await}
  {:else}
    {#await loadGuide() then m}<m.default onclose={() => (game.guideOpen = false)} ruNote={i18n.lang === 'ru'} onru={() => (guideOldRu = true)} />{/await}
  {/if}
{/if}

{#if salv.open && game.me}<AutoDismantleSheet />{/if}

{#if notices.list.length && game.me}
  <!-- v0.16.1: what ended on its own, at the top of the screen; tap to dismiss. -->
  <div class="notices" role="status" aria-live="polite">
    {#each notices.list as n (n.id)}
      <button class="notice {n.kind}" onclick={() => dismiss(n.id)} title="Dismiss"><span class="ni">{n.icon}</span><span>{n.text}</span></button>
    {/each}
  </div>
{/if}

{#if game.toast}
  <button class="toast {game.toast.kind}" role={game.toast.kind === 'error' ? 'alert' : 'status'} onclick={() => (game.toast = null)} title="Dismiss">{game.toast.kind === 'error' ? '⚠ ' : ''}{game.toast.text}</button>
{/if}

<style>
  .layout {
    display: grid;
    grid-template-columns: minmax(0, 1fr) 360px;
    grid-template-rows: auto auto 1fr;
    grid-template-areas: 'header header' 'nav aside' 'main aside';
    height: 100dvh;
    max-width: 1200px;
    margin: 0 auto;
  }
  .layout.wide { grid-template-columns: minmax(0, 1fr); grid-template-areas: 'header' 'nav' 'main'; max-width: 1600px; }
  aside.folded { display: none; }
  .chat-open { position: fixed; right: 1rem; bottom: 1rem; z-index: 20; border-radius: 999px; padding: 0.5rem 1rem;
    background: var(--panel-2); border-color: var(--accent); box-shadow: 0 4px 14px rgba(0, 0, 0, 0.45); }
  .chat-open .cn { margin-left: 0.4rem; background: var(--accent); color: #1a1408; border-radius: 8px; padding: 0 0.4rem; font-size: 0.75rem; font-weight: 700; }
  .chat-open.left { right: auto; left: 1.6rem; bottom: 1.6rem; }
  /* v0.12.6: on the Adventure tab the map takes the whole width and height; the chat floats over it. */
  .layout.mapmode { grid-template-columns: minmax(0, 1fr); grid-template-areas: 'header' 'nav' 'main'; max-width: none; }
  .layout.mapmode aside:not(.folded) { position: fixed; left: 1rem; bottom: 1rem; width: 340px; height: min(34vh, 320px); z-index: 15; padding: 0; }
  main.mapmain { overflow: hidden; padding: 0 1rem 1rem; display: flex; flex-direction: column; }
  main.mapmain > :global(*) { flex: 1; min-height: 0; }
  main.treemain { display: flex; flex-direction: column; }
  main.treemain > :global(.tree-root) { flex: 1 0 auto; min-height: 0; }
  header { grid-area: header; }
  nav { grid-area: nav; display: flex; gap: 0.4rem; padding: 0.6rem 1rem; }
  main { grid-area: main; overflow-y: auto; padding: 0 1rem 1rem; }
  aside { grid-area: aside; padding: 0.6rem 1rem 1rem 0; min-height: 0; }
  nav button { position: relative; }
  nav button.active { border-color: var(--accent); color: var(--accent); }
  .news { margin-left: auto; font-size: 0.8rem; color: var(--muted); }
  .mobile-only { display: none; }
  @media (max-width: 380px) { nav button { font-size: 0.78rem; } }
  .subnav { display: flex; gap: 0.4rem; margin-bottom: 0.75rem; }
  .subnav button.active { border-color: var(--accent); color: var(--accent); }
  .dot { position: absolute; top: 4px; right: 4px; width: 8px; height: 8px; border-radius: 50%; background: var(--good); }

  @media (max-width: 860px) {
    .layout {
      grid-template-columns: minmax(0, 1fr);
      grid-template-rows: auto minmax(0, 1fr) auto;
      grid-template-areas: 'header' 'main' 'nav';
    }
    .layout.mapmode { grid-template-rows: auto minmax(0, 1fr) auto; grid-template-areas: 'header' 'main' 'nav'; }
    main.mapmain { padding: 0; }
    nav {
      border-top: 1px solid var(--line);
      background: var(--panel);
      padding: 0.4rem 0.4rem calc(0.4rem + env(safe-area-inset-bottom));
      gap: 0.25rem;
    }
    /* v0.22.12: tabs keep their whole label; when they do not fit in one row (long words, narrow phone) they take a second row instead of shrinking to "Б…". */
    nav { flex-wrap: wrap; }
    nav button { flex: 1 1 auto; max-width: 100%; min-height: 36px; padding: 0.3rem 0.4rem; font-size: 0.85rem; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    .desktop-only { display: none; }
    .news { display: none; }
    .mobile-only { display: inline-block; }
    main { padding-top: 0.75rem; }
    main.hide-on-mobile { display: none; }
    aside { display: none; grid-area: main; padding: 0.75rem; }
    aside.show-on-mobile { display: block; }
    .layout.wide { max-width: none; grid-template-areas: 'header' 'main' 'nav'; grid-template-rows: auto minmax(0, 1fr) auto; }
  }

  .notices { position: fixed; top: 0.5rem; left: 50%; transform: translateX(-50%); z-index: 200; display: flex; flex-direction: column; gap: 0.35rem; width: min(34rem, 94vw); pointer-events: none; }
  .notice { pointer-events: auto; display: flex; gap: 0.5rem; align-items: flex-start; text-align: left; padding: 0.5rem 0.8rem; border-radius: 10px; background: var(--panel-2); border: 1px solid var(--good); box-shadow: 0 6px 18px rgba(0, 0, 0, 0.45); font-size: 0.88rem; min-height: 0; animation: notice-in 0.25s ease-out; }
  .notice.warn { border-color: var(--accent); }
  .notice.bad { border-color: var(--bad); }
  .notice .ni { flex: none; }
  @keyframes notice-in { from { opacity: 0; transform: translateY(-8px); } to { opacity: 1; transform: none; } }
  .toast {
    position: fixed;
    left: 50%;
    bottom: 5rem;
    transform: translateX(-50%);
    background: var(--panel-2);
    border: 1px solid var(--accent);
    padding: 0.6rem 1rem;
    border-radius: 10px;
    /* v0.18.0: above every popup (trade, ring, setups, the full tree), so a refusal is never hidden. */
    z-index: 200;
    max-width: 90vw;
    box-shadow: 0 8px 24px rgba(0, 0, 0, 0.6);
    min-height: 0; text-align: center; color: inherit; font-size: 0.95rem;
  }
  .toast.error { border: 2px solid var(--bad); color: #f3c2b8; font-weight: 600; }
  .banned { max-width: 32rem; margin: 20vh auto 0; text-align: center; }
  .banned .row { justify-content: center; }
</style>
