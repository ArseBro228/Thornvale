<script lang="ts">
  import { DISCORD } from './lib/contact';
  import { screen } from './lib/screen.svelte';
  import { store, visit } from './lib/store';
  import { adrift, holdFocus, revealed, topWindow } from './lib/modal';
  import Safe from './components/Safe.svelte';
  import { ahead, lazy } from './lib/lazy';
  import { loadArt } from './lib/gearart.svelte';
  import { flushSync, onMount, tick, untrack } from 'svelte';
  import { startTicker } from './lib/ticker.svelte';
  import { dismiss, notices } from './lib/notify.svelte';
  import { hasNews } from './lib/versions';
  const TradeWindow = lazy('TradeWindow');
  const HeroLook = lazy('HeroLook');
  const ShownPiece = lazy('ShownPiece');
  import { seen } from './lib/herolook.svelte';
  const Ladders = lazy('Ladders');
  import { ladders } from './lib/ladders.svelte';
  import AskWindow from './components/AskWindow.svelte';
  const AutoDismantleSheet = lazy('AutoDismantleSheet');
  import { salv } from './lib/autosalv.svelte';
  const PvpArena = lazy('PvpArena');
  const SeaBattle = lazy('SeaBattle');
  import SecretFound from './components/SecretFound.svelte';
  import HelpCards from './components/HelpCards.svelte';
  import { loadHelp } from './lib/social.svelte';
  import { autoS } from './lib/auto.svelte';
  import { fighting, mustWait } from './lib/greeting';
  import AutoSummary from './components/AutoSummary.svelte';
  import NewVersion from './components/NewVersion.svelte';
  import InstallHint from './components/InstallHint.svelte';
  import SaveCard from './components/SaveCard.svelte';
  import { saveStep } from './lib/authlink';
  import { app, closeWindows, escapeClosesTopWindow, handleBackButton, installApp, installable, startServiceWorker } from './lib/pwa.svelte';
  import { pvp, startPvpWatch } from './lib/pvp.svelte';
  import { trade } from './lib/trade.svelte';
  import { loadWars } from './lib/guildwar.svelte';
  import { onPulse } from './lib/pulse';
  import { myShip, resetShips, ships, startShips } from './lib/ships.svelte';
  import { resetSea, seaFight } from './lib/seabattle.svelte';
  import { configured, kept } from './lib/supabase';
  import { line } from './lib/line.svelte';
  import { game, initAuth, onIsle, refresh, retryLogin, leave, toast, wandererOpen } from './lib/game.svelte';
  import SetupNeeded from './components/SetupNeeded.svelte';
  // v0.40.1: only what the first screen shows is imported here. Every other screen is a file of its own (lib/screens.ts), so the
  // game starts from a much smaller download and a release changes few files. lazy() says so when a file does not come.
  const WhatsNew = lazy('WhatsNew');
  const Guide = lazy('Guide');
  const GuideRu = lazy('GuideRu');
  const Admin = lazy('Admin');
  const SkillTree = lazy('SkillTree');
  const ComboBook = lazy('ComboBook');
  // v0.31.4: where the lab is switched on an admin also gets the Test lab's script interface (window.tvlab) at login.
  // Players never load it, and on the players' server it does not even ask.
  $effect(() => { if (game.isAdmin) void import('./lib/lab.svelte').then((m) => m.labInit()).catch(() => {}); });
  import Login from './components/Login.svelte';
  import Toasts from './components/Toasts.svelte';
  const CreateHero = lazy('CreateHero');
  const RacePicker = lazy('RacePicker');
  const SidePicker = lazy('SidePicker');
  const StoryScene = lazy('StoryScene');
  const RiversNight = lazy('RiversNight');
  const DialogueWindow = lazy('DialogueWindow');
  const Social = lazy('Social');
  import { mail, countMail } from './lib/mail.svelte';
  import { friends, loadFriends, noticeOnline } from './lib/friends.svelte';
  const NewPassword = lazy('NewPassword');
  import HeroBar from './components/HeroBar.svelte';
  import Tabs from './components/Tabs.svelte';
  import NavIcon, { type NavIconName } from './components/NavIcon.svelte';
  import Adventure from './components/Adventure.svelte';
  const Hero = lazy('Hero');
  const Boss = lazy('Boss');
  import Chat from './components/Chat.svelte';
  import { i18n } from './lib/i18n/index.svelte';
  const Skills = lazy('Skills');
  const QuestLog = lazy('QuestLog');
  const Guild = lazy('Guild');
  const Settings = lazy('Settings');
  const AccountData = lazy('AccountData');
  const ClassChooser = lazy('ClassChooser');
  import NextStep from './components/NextStep.svelte';
  import { followTrail, trail } from './lib/nextstep.svelte';
  import { kingsHour, kingWaits } from './lib/king.svelte';
  const Pouch = lazy('Pouch');
  const Support = lazy('Support');
  import { loadSupport, support } from './lib/support.svelte';
  const CookCamp = lazy('CookCamp');
  import { prefs, savePrefs } from './lib/prefs.svelte';
  import { chat } from './lib/chat.svelte';
  import { climeData } from './lib/clime.svelte';
  const SkyWindow = lazy('SkyWindow');
  import { guild, loadGuild, stopGuild } from './lib/guild.svelte';
  import { loadSieges, stopSieges, watchSieges } from './lib/siege.svelte';
  import { loadSettlements, stopSettlements, watchSettlements } from './lib/settlement.svelte';
  import { city, dialogue, loadCity, myQuests, refreshQuests, story, PROLOGUE } from './lib/city.svelte';
  import { cityKey, followHero } from './lib/citykey';
  import { dropHull, keepFrame } from './lib/frame';
  import { shortcut, typing } from './lib/shortcuts';
  import { show } from './lib/showpiece.svelte';

  type Tab = 'adventure' | 'quests' | 'hero' | 'perks' | 'guild' | 'friends' | 'boss' | 'chat' | 'admin';
  let tab = $state<Tab>('adventure');
  /** v0.26.4: true once the Adventure tab was opened; from then on the map stays mounted (hidden on other tabs). */
  let advSeen = $state(true);
  $effect(() => { if (tab === 'adventure' || tab === 'chat') advSeen = true; });
  $effect.pre(() => { screen.map = tab === 'adventure' || (tab === 'chat' && !narrow); });
  let notesOpen = $state(false);
  let guideOldRu = $state(false);
  // v0.14.3: the skill tree is a workspace, so like the map it takes the whole window.
  // v0.35.0: the Echo book is a page of its own for Mimics.
  const mimic = $derived(game.me?.character.class === 'mimic');
  const skillsView = $derived(game.perksView === 'echoes' && !mimic ? 'skills' : game.perksView);
  const treeView = $derived(tab === 'perks' && game.perksView === 'perks');
  let allNotes = $state(false);
  let settingsOpen = $state(false);
  let settingsAt = $state<'display' | 'account' | 'app'>('display');
  function openSettings(at: typeof settingsAt = 'display') { settingsAt = at; settingsOpen = true; }
  // v0.39.8: a guest hero is gone with its browser: a red dot on every way to Settings until it is saved.
  const unsaved = $derived(saveStep(game.session?.user) !== 'saved');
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
    // v0.25.9: in the installed app, the phone's Back button closes windows instead of the whole game.
    handleBackButton((text) => toast(text));
    escapeClosesTopWindow();
    // v0.34.2: someone who opens the game for the first time sees the game, not notes about changes to it.
    const seen = store.get('tv-seen-version');
    if (!seen) store.set('tv-seen-version', __APP_VERSION__);
    else if (hasNews(seen, __APP_VERSION__)) notesOpen = true;
  });

  // v0.45.4: whoever knew the old world sees once how the rivers came back, before the patch notes. A hero who begins now has never known it otherwise.
  $effect(() => {
    const ch = game.me?.character;
    if (!ch || !game.ready || inFight || !game.regions.some((r) => r.bank)) return;
    const k = `tv-rivers-${ch.id}`;
    if (store.get(k)) return;
    store.set(k, '1');
    if (ch.level > 1 || ch.kills > 0) story.night = true;
  });

  // v0.21.5: a brand-new hero hears the prologue once, after choosing a race (and after the patch notes).
  $effect(() => {
    const ch = game.me?.character;
    if (!ch || !ch.race || ch.side || ch.level > 1 || ch.kills > 0 || notesOpen) return;
    const k = `tv-prologue-${ch.id}`;
    if (store.get(k)) return;
    store.set(k, '1');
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

  // Quests on offer, for the quest log and the monster markers: load once, then again whenever something in the city may be different.
  // v0.31.1: keyed on the values themselves. Reading them off game.me re-ran this after every sync (the
  // state object is replaced each time), which reloaded the city state far more often than anything changed.
  // v0.41.6: a fight only moves the quests on and empties the pouch; the hero's state says both (citykey.ts).
  let questsLoaded = false;
  const questKey = $derived(game.me ? cityKey(game.me) : null);
  $effect(() => { if (game.fetchedAt && game.me) untrack(() => followHero(game.me!, city.state, city.town)); });   // with every new state
  $effect(() => {
    if (questKey === null) return;
    if (!questsLoaded) {
      questsLoaded = true;
      void loadCity();
    } else refreshQuests(true);
  });
  // v0.34.2: a quest that asks for a deed (put on a piece, sell, buy, craft, a letter...) is looked at again after every
  // thing the hero does. It used to say "not done" until the next fight or walk. refreshQuests() keeps it to one every 3 s.
  const deedKey = $derived(myQuests().some((q) => q.kind === 'do' && q.status === 'active')
    ? `${game.busy}|${game.me?.character.action}|${game.me?.character.level}|${game.me?.character.class}|${game.me?.character.gold}` : null);
  // v0.41.6: unless the deed brought the hero's new state with it: that says how far the quests are.
  let deedWas: string | null = null, wasBusy = false, stateThen = 0;
  $effect(() => {
    const k = deedKey;
    untrack(() => {
      if (game.busy) { if (!wasBusy) stateThen = game.fetchedAt; }
      else if (k && deedWas && k !== deedWas && !(game.me?.quests_now && game.fetchedAt !== stateThen)) refreshQuests();
      wasBusy = game.busy;
    });
    deedWas = k;
  });
  // v0.34.2: "Take me there" walks leg after leg: each time the hero stands still, the next one starts.
  const legKey = $derived.by(() => {
    const ch = game.me?.character;
    return ch && trail.to ? `${trail.to.zone}|${trail.to.spot}|${ch.location}|${ch.action}|${ch.city_spot}|${game.me?.battle?.id ?? 0}|${game.lastBattle?.id ?? 0}|${game.busy}` : null;
  });
  $effect(() => { if (legKey) void followTrail(); });
  // v0.15.0: challenges and live fights are watched from every screen.
  const heroId = $derived(game.me?.character.id ?? null);
  // v0.34.2: this device has played: the log-in form comes first next time (Login.svelte).
  $effect(() => { if (heroId) store.set('tv-known', '1'); });
  // v0.39.8: only now is there room on the line for the worker that brings the rest of the game onto the device.
  $effect(() => { if (heroId && game.ready) startServiceWorker(); });
  // v0.40.1: the screens somebody is about to open, fetched while nothing else is going on.
  const next = $derived(!game.ready ? '' : heroId ? 'game' : game.session ? '' : 'start');
  $effect(() => {
    if (next === 'start') ahead(['CreateHero', 'RacePicker', 'StoryScene']);
    else if (next === 'game') ahead(['Fight', 'Hero', 'Skills', 'QuestLog'], loadArt);
  });
  /** SeaBattle finds out by itself whether there is a battle, for everybody who has a ship, is on one or sails. */
  const atSea = $derived(!!(seaFight.now || ships.state?.aboard || ships.state?.ships.length || (game.me?.character.action === 'sail' && !game.me.character.action_ends_at)));
  $effect(() => {
    if (!heroId) return;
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
  const guildAsks = $derived((guild.mine?.invites?.length ?? 0) > 0 ? true : guild.mine?.rank && guild.mine.rank !== 'member' ? (guild.mine.requests?.length ?? 0) > 0 : false);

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

  // v0.22.17: phones get a bar of four main screens with icons and a "More" sheet for the rest, so every
  // label is readable and the bar is one row. Wide screens keep the row of text tabs.
  const TAB_ICON: Record<Tab, NavIconName> = { adventure: 'map', quests: 'quests', hero: 'hero', perks: 'skills', guild: 'guild', friends: 'social', boss: 'boss', chat: 'chat', admin: 'admin' };
  const MAIN_TABS: Tab[] = ['adventure', 'quests', 'hero', 'perks'];
  // v0.40.3: a reload comes back to the screen it left. A fight is a window of the Adventure screen, so it wins.
  let tabFor = '';
  $effect.pre(() => {
    const id = game.me?.character.id;
    if (!id) return;
    if (tabFor !== id) {
      tabFor = id;
      const [who, t] = (visit.get('tv-tab') ?? '').split(':');
      // v0.40.9: after an hour away the game opens on Adventure, where the hero and the next step are.
      const fresh = Date.now() - (Number(visit.get('tv-tab-at')) || Date.now()) < 3_600_000;
      if (fresh && who === id && t in TAB_ICON && (t !== 'admin' || game.isAdmin) && !untrack(() => game.me?.battle || game.wantTab)) tab = t as Tab;
    }
    visit.set('tv-tab', `${id}:${tab}`);
    visit.set('tv-tab-at', String(Date.now()));
  });
  onMount(() => {
    const leave = (e: Event) => { if (tabFor && (e.type === 'pagehide' || document.visibilityState === 'hidden')) visit.set('tv-tab-at', String(Date.now())); };
    window.addEventListener('pagehide', leave);
    document.addEventListener('visibilitychange', leave);
    return () => { window.removeEventListener('pagehide', leave); document.removeEventListener('visibilitychange', leave); };
  });
  $effect(() => { void tab; void tick().then(revealed); });
  let moreOpen = $state(false);
  let navH = $state(56);
  let headH = $state(0);
  // v0.43.1: phones: once a screen is scrolled the top block folds to what you are doing and your health and mana, so more of the
  // screen is the screen. v0.43.2: nothing moves under the finger when it does: the screen grows upward by what the block gives
  // up, and the same room (--tuck) is put above what the screen holds. So it folds only once about that much is scrolled past,
  // and opens again before the empty room would show.
  let tucked = $state(false), gave = 0;
  let headEl = $state<HTMLElement>();
  function onScreenScroll() {
    const el = mainEl, head = headEl;
    if (!narrow || !el || !head) return;
    // (the bar of health and mana never folds away: what the block gives up is always over 32px less than all of it)
    const on = tucked ? el.scrollTop > gave : el.scrollTop > head.offsetHeight - 32;
    if (on === tucked) return;
    el.style.overflowAnchor = 'none';   // the browser must not keep the place by itself here
    if (on) {
      const full = head.offsetHeight;
      el.style.setProperty('--tuck', `${full}px`);   // room to spare while the block is measured, or the page is pulled back
      flushSync(() => (tucked = true));
      gave = full - head.offsetHeight;
      el.style.setProperty('--tuck', `${gave}px`);
    } else {
      flushSync(() => (tucked = false));   // first the block, then its room: the other way the page would be pulled back
      el.style.removeProperty('--tuck');
    }
    requestAnimationFrame(() => requestAnimationFrame(() => (el.style.overflowAnchor = '')));
  }
  $effect(() => { void tab; void narrow; tucked = false; mainEl?.style.removeProperty('--tuck'); });
  $effect(() => document.documentElement.style.setProperty('--head', `${headH}px`));   // v0.42.0: for what hangs under the hero bar (Invitation)
  const tabDot = (id: Tab) =>
    (id === 'quests' && (questsReady || !!game.me?.embers?.waits)) || (id === 'boss' && kingWaits()) || (id === 'guild' && guildAsks) || (id === 'friends' && (friends.incoming.length > 0 || mail.unread > 0)) ||
    (id === 'admin' && support.waiting > 0) || (id === 'hero' && (game.me?.character.stat_points ?? 0) > 0) || (id === 'perks' && skillsDot);
  function openTab(id: Tab) { tab = id; moreOpen = false; }
  /** v0.42.0: the menu on the left is as wide as its longest word; the chat that floats over the map stands beside it. */
  let railW = $state(0);
  $effect(() => { if (!narrow) moreOpen = false; });
  $effect(kingsHour);

  const tabs = $derived<{ id: Tab; label: string; mobileOnly?: boolean; desktopOnly?: boolean }[]>((i18n.turn, [
    { id: 'adventure', label: 'Adventure' },
    { id: 'quests', label: 'Quests' },
    { id: 'hero', label: 'Hero' },
    { id: 'perks', label: 'Skills' },
    { id: 'guild', label: 'Guild' },
    { id: 'friends', label: 'Social' },
    { id: 'boss', label: 'Boss' },
    { id: 'chat', label: 'Chat', mobileOnly: true },
    // v0.5.5: on phones the Admin tab is not in the row of tabs (v0.22.17: it is a tile of the "More" sheet).
    ...(game.isAdmin ? [{ id: 'admin' as Tab, label: 'Admin', desktopOnly: true }] : []),
  ]));
  /** The screens in the order of the menu on a PC: the keys 1 to 7 (admins: 8). */
  const railTabs = $derived(tabs.filter((t) => !t.mobileOnly));
  let asideEl = $state<HTMLElement>(), mainEl = $state<HTMLElement>();
  /** Opens the chat if it is folded and puts the cursor into its line. */
  async function toChat() {
    if (narrow) tab = 'chat';
    else if (chatFolded) setChatHidden(false);
    await tick();
    asideEl?.querySelector<HTMLInputElement>('form input')?.focus();
  }
  // v0.42.3: until here the page showed the frame as it stood last time (index.html).
  $effect(() => { if (!configured || game.ready) dropHull(); });
  // A piece was put beside the message box ("Show in the chat"): there the hero adds a word and sends it. The end of a fight, a report or a bench would lie over it.
  $effect(() => { if (show.asked) untrack(() => void closeWindows().then(toChat)); });
  /** The first link of the page: past the menu to the panel of the place, or to the screen that is open. */
  function skip(e: MouseEvent) {
    e.preventDefault();
    const to = (tab === 'adventure' && mainEl?.querySelector<HTMLElement>('aside')) || mainEl;
    if (!to) return;
    to.tabIndex = -1;
    to.focus({ preventScroll: true });
  }
  const mainTabs = $derived(tabs.filter((t) => MAIN_TABS.includes(t.id)));
  const moreTabs = $derived(tabs.filter((t) => !MAIN_TABS.includes(t.id)));
  const moreDot = $derived(moreTabs.some((t) => tabDot(t.id)));
  const inMore = $derived(!MAIN_TABS.includes(tab));

  // v0.8.4: P opens or closes the consumables pouch from anywhere (not while typing).
  // v0.8.6: Escape closes the open window even when nothing inside it has focus.
  function onKey(e: KeyboardEvent) {
    const t = e.target as HTMLElement | null;
    if (e.ctrlKey || e.metaKey || e.altKey || !game.me) return;
    if (e.key === 'Escape') {
      if (t?.closest?.('[role="dialog"]')) return; // the window handles its own Escape
      if (moreOpen) moreOpen = false;
      else if (support.open) support.open = false;
      else if (settingsOpen) settingsOpen = false;
      else if (game.guideOpen) game.guideOpen = false;
      else if (game.pouchOpen) game.pouchOpen = false;
      else if (game.cookOpen) game.cookOpen = false;
      else if (typing(t) && t?.closest('aside')) t.blur();   // out of the chat, and the keys are shortcuts again
      else return;
      e.preventDefault();   // one press closes one window: the card of a fight below it hears it too
      return;
    }
    if (!shortcut(e)) return;
    // v0.42.3: 1 to 7 are the screens of the menu, Enter goes to the line where you write. Not over a window or a fight, which have keys of their own.
    if (!topWindow() && !inFight) {
      const to = railTabs[Number(e.key) - 1];
      if (to && !narrow) { e.preventDefault(); openTab(to.id); return; }
      if (e.key === 'Enter' && !narrow && adrift()) { e.preventDefault(); void toChat(); return; }
    }
    if (e.key.toLowerCase() === 'p') { e.preventDefault(); game.pouchOpen = !game.pouchOpen; }
    if (e.key.toLowerCase() === 'k') { e.preventDefault(); game.cookOpen = !game.cookOpen; }  // v0.33.9 Cooking & camp
  }
  // v0.19.7: friends: load once a hero is in, refresh every 3 minutes, and say when a friend comes online.
  // v0.31.1: friends and the unread-mail dot are fetched when their stamp in the heartbeat changes (and once at
  // the start), instead of every 3 and 2 minutes whether anything happened or not.
  $effect(() => {
    if (!heroId) return;
    const f = onPulse('friends', () => (game.me ? loadFriends() : undefined));
    const m = onPulse('mail', () => (game.me ? countMail() : undefined));
    const w = onPulse('war', () => (game.me ? loadWars() : undefined));   // v0.33.3: the war badge
    const h = onPulse('help', () => (game.me ? loadHelp() : undefined));   // v0.40.0: somebody of mine calls for help
    const g = onPulse('guild', () => (game.me ? loadGuild() : undefined));   // v0.40.6: an invite came, or my place in the guild changed
    const s = onPulse('support', () => (game.me ? loadSupport() : undefined));   // v0.41.1: the administration answered
    return () => { f(); m(); w(); h(); g(); s(); };
  });
  // v0.37.2: a ship somebody else commands sets sail or comes into port while you are aboard.
  $effect(() => {
    if (!heroId) return;
    const stop = startShips();
    return () => { stop(); resetShips(); resetSea(); };
  });
  $effect(() => { noticeOnline([...game.online]); });
  // v0.40.0: what happened while you were away waits until the patch notes are read. v0.40.4: and until a fight is over.
  const seaOn = $derived(seaFight.open || myShip()?.state === 'battle' || (game.me?.character.action === 'sail' && !game.me.character.action_ends_at));
  const inFight = $derived(fighting({ battle: game.me?.battle, last: game.lastBattle, duel: pvp.fight, sea: seaOn }));
  $effect(() => { autoS.hold = mustWait(notesOpen, autoS.showing, inFight); });
  /** The patch notes after an update wait too (first for the hero, to know of a fight); whoever asks for them gets them. */
  const notesNow = $derived(notesOpen && !story.night && (allNotes || (game.ready && !inFight)));
</script>

<svelte:window onkeydown={onKey} />
<!-- v0.34.0: story text (class "story") shows two lines; a tap opens or folds it. Explanations are under an Info. -->
<svelte:document onclick={(e) => {
  const t = e.target as HTMLElement | null;
  if (!t?.closest || t.closest('button, a, input, select, label')) return;
  t.closest('.story')?.toggleAttribute('data-open');
}} />

{#snippet cards(line: boolean)}
  <SaveCard {line} onsave={() => openSettings('account')}><InstallHint onsteps={() => openSettings('app')} guest={unsaved} onsave={() => openSettings('account')} /></SaveCard>
{/snippet}

{#if !configured}
  <SetupNeeded />
{:else if !game.ready}
  <p class="lanterns muted">Lighting the lanterns…{#if game.world.of && game.world.have < game.world.of}<br /><span class="small">{game.world.have} / {game.world.of}</span>{/if}</p>
{:else if game.loadFailed && !game.me}
  <!-- v0.39.8: before the log-in form: a hero that is only out of reach must never look like a hero that is gone. -->
  <div class="panel stack banned">
    <h2>The road is blocked</h2>
    {#if line.off}<p>There is no connection to the server, so your hero could not be loaded. Your progress is safe. The game goes on by itself when the connection is back.</p>
    {:else}<p>The server is busy and could not load your hero. Your progress is safe.</p>{/if}
    <div class="row"><button class="primary" disabled={game.busy} onclick={() => void retryLogin()}>Try again</button><button onclick={() => void leave()}>Log out</button></div>
  </div>
{:else if !game.session}
  <Login />
{:else if game.passwordRecovery}
  <NewPassword />
{:else if game.banned}
  <div class="panel stack banned">
    <h2>⛔ Banned</h2>
    <p>{game.banned}</p>
    <p class="small muted">If you think this is a mistake, write to the administration here or on <a href={DISCORD} target="_blank" rel="noopener noreferrer">Discord</a>.</p>
    <div class="line"><Support /></div>
    <div class="row"><button onclick={() => void refresh()}>Check again</button><button onclick={() => void leave()}>Log out</button></div>
    <AccountData />
  </div>
{:else if !game.me}
  <CreateHero />
{:else}
  {#key i18n.turn}<!-- (words that came after the game: everything here says itself anew) -->
  <div class="layout" style:--rail={railW ? `${railW}px` : undefined} class:wide={prefs.chatHidden} class:mapmode={tab === 'adventure' || treeView} {@attach keepFrame(() => narrow, () => i18n.lang, () => kept()?.id === game.session?.user.id)}>
    <a class="skip" href="#game" onclick={skip}>{tab === 'adventure' ? 'Skip to the place' : 'Skip to the screen'}</a>
    <header bind:this={headEl} bind:offsetHeight={headH}>
      <Safe what="Hero bar"><HeroBar phone={narrow} tucked={narrow && tucked} {unsaved} onsettings={() => openSettings()} onnav={(t) => openTab(t)}>{#snippet extra()}{#if !notesOpen}{@render cards(true)}{/if}{/snippet}</HeroBar></Safe>
      <!-- v0.42.5: on a phone under the hero bar, where they cover no button (not in the chat, and not while you type). v0.42.3: on a PC they are a line in it. -->
      {#if narrow && !notesOpen && tab !== 'chat' && !tucked}<div class="cards">{@render cards(false)}</div>{/if}
    </header>
    {#if narrow}
      <nav class="tabbar" bind:clientHeight={navH}>
        {#each mainTabs as t (t.id)}
          <button class:active={tab === t.id && !moreOpen} aria-current={tab === t.id ? 'page' : undefined} onclick={() => openTab(t.id)}>
            <span class="ic"><NavIcon name={TAB_ICON[t.id]} />{#if tabDot(t.id)}<span class="dot"></span>{/if}</span>
            <span class="tl">{t.label}</span>
          </button>
        {/each}
        <button class:active={inMore || moreOpen} aria-haspopup="dialog" aria-expanded={moreOpen} onclick={() => (moreOpen = !moreOpen)}>
          <span class="ic"><NavIcon name="grid" />
            {#if chat.unreadTotal > 0 && tab !== 'chat'}<span class="cnt">{chat.unreadTotal > 99 ? '99+' : chat.unreadTotal}</span>{:else if moreDot || support.new || unsaved}<span class="dot" class:alert={!moreDot && !support.new}></span>{/if}</span>
          <span class="tl">More</span>
        </button>
      </nav>
    {:else}
    <!-- v0.34.0: the menu is a column on the left with the same names and icons as on phones. Screens on top; the
         windows that open over any screen (Pouch, Cooking, Guide, Settings) below the line. It never moves. -->
    <nav class="rail" bind:offsetWidth={railW}>
      <div class="rg">
        {#each railTabs as t, i (t.id)}
          <button class:active={tab === t.id} aria-current={tab === t.id ? 'page' : undefined} aria-keyshortcuts={prefs.keys ? String(i + 1) : undefined} title={prefs.keys ? `${t.label} (key ${i + 1})` : t.label} onclick={() => openTab(t.id)}>
            <span class="ic"><NavIcon name={TAB_ICON[t.id]} size={22} />{#if tabDot(t.id)}<span class="dot"></span>{/if}</span>
            <span class="tl">{t.label}</span>
          </button>
        {/each}
      </div>
      <div class="rg low">
        <button title="Consumables you carry (key P)" onclick={() => (game.pouchOpen = true)}><span class="ic"><NavIcon name="pouch" size={20} /></span><span class="tl">Pouch</span></button>
        <button title="Cooking and camp: the pot, the Larder, your camp and its upgrades (key K)" onclick={() => { game.cookTab = 'cook'; game.cookOpen = true; }}><span class="ic"><NavIcon name="cook" size={20} /></span><span class="tl">Cooking</span></button>
        <button onclick={() => (game.guideOpen = true)}><span class="ic"><NavIcon name="guide" size={20} /></span><span class="tl">Guide</span></button>
        <button title="Support: write to the administration" onclick={() => (support.open = true)}><span class="ic"><NavIcon name="support" size={20} />{#if support.new}<span class="dot"></span>{/if}</span><span class="tl">Support</span></button>
        <button title="Settings: account, password, display" onclick={() => openSettings()}><span class="ic"><NavIcon name="settings" size={20} />{#if unsaved}<span class="dot alert"></span>{/if}</span><span class="tl">Settings</span></button>
        <button class="news" title="What's new" onclick={() => { allNotes = true; notesOpen = true; }}>v{__APP_VERSION__}</button>
      </div>
    </nav>
    {/if}
    <main id="game" bind:this={mainEl} onscroll={onScreenScroll} class:hide-on-mobile={tab === 'chat'} class:mapmain={tab === 'adventure'} class:treemain={treeView}>
      <h1 class="sr">{tabs.find((t) => t.id === tab)?.label}</h1>
      <Safe what="The {tab} screen">
      <!-- v0.26.4: the map is built once and kept: other tabs only hide it, so coming back to Adventure is instant
           instead of rebuilding the whole map (it took 1-2 s). -->
      {#if advSeen}<div class="advhost" class:off={tab !== 'adventure' && tab !== 'chat'}><Adventure /></div>{/if}
      {#if tab === 'quests'}<QuestLog />{/if}
      {#if tab === 'hero'}<Hero />{/if}
      {#if tab === 'perks'}
        <div class="subnav"><Tabs label="Skills" value={skillsView} onpick={(v) => (game.perksView = v as typeof game.perksView)}
          tabs={[{ id: 'skills', label: 'Skills' }, { id: 'perks', label: 'Skill tree', dot: skillsDot }, ...(mimic ? [{ id: 'echoes', label: 'Echo book' }] : []), { id: 'combos', label: 'Combo book' }]} />{#if treeView && chatFolded && !narrow}{@render chatButton()}{/if}</div>
        {#if skillsView === 'skills' || skillsView === 'echoes'}<Skills echoes={skillsView === 'echoes'} />{:else if skillsView === 'combos'}<ComboBook />{:else}<SkillTree />{/if}
      {/if}
      {#if tab === 'guild'}<Guild />{/if}
      {#if tab === 'friends'}<Social />{/if}
      <!-- v0.34.2: the next step of a new hero's story, on the tabs it may send you to.
           v0.43.5: under the screen and stuck to its bottom edge. On top, it pushed the screen's own buttons down under the finger. -->
      {#if tab === 'hero' || tab === 'friends' || (tab === 'perks' && !treeView)}<div class="step-dock"><NextStep strip foot {tab} brief /></div>{/if}
      {#if tab === 'boss'}<Boss />{/if}
      {#if tab === 'admin' && game.isAdmin}<Admin />{/if}
      </Safe>
    </main>
    <aside bind:this={asideEl} class:show-on-mobile={tab === 'chat'} class:folded={chatFolded}>
      <Safe what="Chat"><Chat visible={chatVisible} onhide={narrow ? undefined : () => setChatHidden(true)} /></Safe>
    </aside>
    {#if moreOpen && narrow}
      <!-- v0.22.17: everything that is not one of the four main screens, as big tiles above the tab bar. -->
      <div class="more-back" style="bottom:{navH}px" role="presentation" onclick={() => (moreOpen = false)}>
        <div class="more" role="dialog" aria-label="More" tabindex="-1" {@attach holdFocus} onclick={(e) => e.stopPropagation()} onkeydown={(e) => e.key === 'Escape' && (moreOpen = false)}>
          <div class="tiles">
            {#each moreTabs as t (t.id)}
              <button class="tile" class:active={tab === t.id} onclick={() => openTab(t.id)}>
                <span class="ic"><NavIcon name={TAB_ICON[t.id]} size={28} />
                  {#if t.id === 'chat' && chat.unreadTotal > 0}<span class="cnt">{chat.unreadTotal > 99 ? '99+' : chat.unreadTotal}</span>{:else if tabDot(t.id)}<span class="dot"></span>{/if}</span>
                <span class="tl">{t.label}</span>
              </button>
            {/each}
            <button class="tile" onclick={() => { moreOpen = false; game.pouchOpen = true; }}><span class="ic"><NavIcon name="pouch" size={28} /></span><span class="tl">Pouch</span></button>
            <button class="tile" onclick={() => { moreOpen = false; game.cookOpen = true; }}><span class="ic"><NavIcon name="cook" size={28} /></span><span class="tl">Cooking &amp; camp</span></button>
            <button class="tile" onclick={() => { moreOpen = false; game.guideOpen = true; }}><span class="ic"><NavIcon name="guide" size={28} /></span><span class="tl">Guide</span></button>
            <button class="tile" onclick={() => { moreOpen = false; support.open = true; }}><span class="ic"><NavIcon name="support" size={28} />{#if support.new}<span class="dot"></span>{/if}</span><span class="tl">Support</span></button>
            <button class="tile" onclick={() => { moreOpen = false; openSettings(); }}><span class="ic"><NavIcon name="settings" size={28} />{#if unsaved}<span class="dot alert"></span>{/if}</span><span class="tl">Settings</span></button>
            <button class="tile" onclick={() => { moreOpen = false; allNotes = true; notesOpen = true; }}><span class="ic"><NavIcon name="news" size={28} /></span><span class="tl">What's new</span></button>
            {#if installable()}
              <!-- v0.25.9: install the game as an app (the iPhone steps are in Settings). -->
              <button class="tile" onclick={() => { moreOpen = false; if (app.canInstall) void installApp(); else openSettings('app'); }}><span class="ic"><NavIcon name="install" size={28} /></span><span class="tl">Install app</span></button>
            {/if}
          </div>
          <p class="ver small muted">Thornvale v{__APP_VERSION__}</p>
        </div>
      </div>
    {/if}
    {#if chatFolded && !narrow && !treeView}{@render chatButton()}{/if}
  </div>
  {/key}
{/if}

<!-- The chat is folded away: this brings it back. Beside the tree it stands in the row of the tabs, where it covers nothing. -->
{#snippet chatButton()}
  <button class="chat-open" class:inrow={treeView} title="Show the chat" onclick={() => setChatHidden(false)}>
    💬 Chat{#if chat.unreadTotal > 0}<span class="cn">{chat.unreadTotal > 99 ? '99+' : chat.unreadTotal}</span>{/if}
  </button>
{/snippet}

{#if game.me && !game.me.character.race}
  <RacePicker />
{:else if game.me && !game.me.character.side && story.board}
  <!-- v0.21.5: on Hearthmoor Isle the banner is chosen at the harbour, from the Harbourmaster. -->
  <SidePicker onclose={() => (story.board = false)} />
{:else if game.me && !game.me.character.side && game.me.character.level >= 6 && game.zones.length > 0 && !onIsle() && !story.night}
  <SidePicker />
{/if}

{#if game.me && story.classes}<ClassChooser onclose={() => (story.classes = false)} />{/if}

{#if game.me}
  <!-- v0.39.8: each window crashes for itself, says so and can be closed. -->
  <!-- v0.40.1: and its file is fetched when there is something to show, so what it watches for must be asked here. -->
  {#if story.scene}<StoryScene onclose={() => (story.scene = null)} />{/if}
  {#if story.night}<RiversNight onclose={() => (story.night = false)} />{/if}
  {#if dialogue.with}<DialogueWindow onclose={() => (dialogue.with = null)} />{/if}
  {#if (autoS.showing || autoS.away) && !autoS.hold}<AutoSummary />{/if}
  {#if trade.current || trade.offers.length}<TradeWindow />{/if}
  {#if ladders.open}<Ladders onclose={() => (ladders.open = null)} />{/if}
  {#if seen.hero}{#key seen.hero.id}<HeroLook onclose={() => (seen.hero = null)} />{/key}{/if}
  {#if show.card}<ShownPiece onclose={() => (show.card = null)} />{/if}
  {#if pvp.fight || pvp.challenges.length}<PvpArena />{/if}
  {#if atSea}<SeaBattle />{/if}
  <Safe what="Secret found" window><SecretFound /></Safe>
  <Safe what="Calls for help"><HelpCards /></Safe>
  <NewVersion />
{/if}

<AskWindow />

{#if notesNow}
  <WhatsNew all={allNotes} onclose={() => (notesOpen = false)} />
{/if}

{#if settingsOpen && game.me}
  <Settings start={settingsAt} onclose={() => (settingsOpen = false)} onnews={() => { allNotes = true; notesOpen = true; }} />
{/if}

{#if support.open && game.me}
  <Support onclose={() => (support.open = false)} />
{/if}

{#if climeData.open && game.me}
  <SkyWindow onclose={() => (climeData.open = false)} />
{/if}

{#if game.pouchOpen && game.me}
  <Pouch onclose={() => (game.pouchOpen = false)} />
{/if}

{#if game.cookOpen && game.me}
  <CookCamp onclose={() => (game.cookOpen = false)} />
{/if}

{#if game.guideOpen}
  <!-- v0.14.8: the Russian guide stopped at v0.8.6, so Russian players get the full English one, with a way to the old text. -->
  {#if i18n.lang === 'ru' && guideOldRu}
    <GuideRu onclose={() => { game.guideOpen = false; guideOldRu = false; }} />
  {:else}
    <Guide onclose={() => (game.guideOpen = false)} ruNote={i18n.lang === 'ru'} onru={() => (guideOldRu = true)} />
  {/if}
{/if}

{#if salv.open && game.me}<AutoDismantleSheet onclose={() => (salv.open = false)} />{/if}

{#if notices.list.length && game.me}
  <!-- v0.16.1: what ended on its own, at the top of the screen; tap to dismiss. -->
  <div class="notices" role="status" aria-live="polite">
    {#each notices.list as n (n.id)}
      <button class="notice {n.kind}" onclick={() => dismiss(n.id)} title="Dismiss"><span class="ni">{n.icon}</span><span>{n.text}</span></button>
    {/each}
  </div>
{/if}

<Toasts top={headH} />

<style>
  /* v0.34.0: menu | screen | chat, the same frame on every screen, so nothing jumps when you change tabs. */
  .layout {
    display: grid;
    grid-template-columns: auto minmax(0, 1fr) 350px;
    grid-template-rows: auto minmax(0, 1fr);
    grid-template-areas: 'header header header' 'nav main aside';
    height: 100dvh;
    padding-inline: var(--notch-l) var(--notch-r);
  }
  .layout.wide, .layout.mapmode { grid-template-columns: auto minmax(0, 1fr); grid-template-areas: 'header header' 'nav main'; }
  aside.folded { display: none; }
  /* The first stop of the Tab key: seen only while it has the focus. */
  .skip { position: fixed; top: 0; left: 50%; z-index: var(--z-toast); transform: translate(-50%, -110%); padding: var(--s-2) var(--s-4); border-radius: 0 0 var(--r-2) var(--r-2); background: var(--accent); color: #1a1408; font-weight: 600; }
  .skip:focus { transform: translate(-50%, 0); }
  main:focus { outline: none; }
  .chat-open { position: fixed; right: 1rem; bottom: 1rem; z-index: 20; border-radius: 999px; padding: 0.5rem 1rem;
    background: var(--panel-2); border-color: var(--accent); box-shadow: 0 4px 14px rgba(0, 0, 0, 0.45); }
  .chat-open .cn { margin-left: 0.4rem; background: var(--accent); color: #1a1408; border-radius: 8px; padding: 0 0.4rem; font-size: max(0.75rem, var(--fs-min)); font-weight: 700; }
  .chat-open.inrow { position: static; flex: none; padding: 0.3rem 0.9rem; box-shadow: none; }
  /* v0.43.5: the story card stands at the bottom now, so the chat's button keeps clear of it: on the map it is on the left,
     where the chat itself opens, and on the other screens it floats above the card. */
  .layout.mapmode .chat-open:not(.inrow) { right: auto; left: calc(var(--rail, 5.4rem) + 0.6rem); }
  .layout:has(.step-dock > :global(*)) .chat-open:not(.inrow) { bottom: 4.6rem; }
  /* Never more than a part of the screen: stuck to the bottom, a taller card would hide the screen at every scroll position. */
  .step-dock { position: sticky; bottom: -1rem; z-index: 3; margin-top: 0.75rem; margin-bottom: -1rem; padding: 0.45rem 0 1rem; background: var(--bg); max-height: 45vh; overflow-y: auto; }
  .step-dock:empty { display: none; }
  /* v0.12.6: on the Adventure tab the map takes the whole width and height; the chat floats over it. */
  .layout.mapmode aside:not(.folded) { position: fixed; left: calc(var(--rail, 5.4rem) + 0.6rem); bottom: 1rem; width: 340px; height: clamp(16rem, 34vh, 20rem); z-index: 15; padding: 0; }
  main.mapmain { overflow: hidden; padding: 0.6rem; display: flex; flex-direction: column; }
  main.mapmain > :global(*) { flex: 1; min-height: 0; }
  main > .sr { position: absolute; width: 1px; height: 1px; margin: 0; overflow: hidden; clip-path: inset(50%); white-space: nowrap; }
  main::before { content: ''; display: block; flex: none; height: var(--tuck, 0px); }   /* v0.43.2: the room of the folded top block */
  .advhost { display: flex; flex-direction: column; min-height: 0; }
  .advhost > :global(*) { flex: 1; min-height: 0; }
  .advhost.off { display: none; }
  main.treemain { display: flex; flex-direction: column; }
  main.treemain > :global(.tree-root) { flex: 1 0 auto; min-height: 0; }
  header { grid-area: header; }
  nav { grid-area: nav; }
  nav.rail { display: flex; flex-direction: column; justify-content: space-between; gap: 0.5rem; width: max-content; min-width: 5.4rem; max-width: 7.4rem; padding: 0.5rem 0.35rem; overflow-y: auto; scrollbar-width: none;
    background: var(--panel); border-right: 1px solid var(--line); }
  .rg { display: flex; flex-direction: column; gap: 0.15rem; }
  .rg.low { padding-top: 0.5rem; border-top: 1px solid var(--line); }
  nav.rail button { display: flex; flex-direction: column; align-items: center; gap: 0.1rem; min-height: 0; padding: 0.4rem 0.1rem 0.3rem; background: none; border: 0; border-radius: 10px; color: var(--muted); }
  nav.rail button:hover { color: var(--text); background: var(--panel-2); }
  nav.rail button.active { color: var(--accent); background: color-mix(in srgb, var(--accent) 14%, transparent); }
  nav.rail .ic { position: relative; display: grid; place-items: center; }
  nav.rail .tl { font-size: 0.8rem; line-height: 1.2; max-width: 100%; overflow: hidden; text-overflow: ellipsis; }
  nav.rail .dot { top: -2px; right: -6px; }
  nav.rail .news { font-size: 0.75rem; padding: 0.2rem; }
  @media (max-height: 780px) { nav.rail button { padding: 0.25rem 0.1rem 0.15rem; } nav.rail .rg { gap: 0; } }
  @media (max-height: 640px) { nav.rail .tl { font-size: 0.72rem; } nav.rail .low .ic { display: none; } }
  main { grid-area: main; overflow-y: auto; padding: 0.75rem 1rem 1rem; }
  /* Reading width: on a very wide screen the screen stays a column in the middle, not a line of 200 letters. */
  main:not(.mapmain):not(.treemain) > :global(*) { max-width: 1080px; margin-left: auto; margin-right: auto; }
  aside { grid-area: aside; padding: 0.75rem 1rem 1rem 0; min-height: 0; }
  .subnav { display: flex; align-items: center; gap: var(--s-3); margin-bottom: 0.75rem; }
  .subnav > :global(:first-child) { flex: 1; min-width: 0; }
  .dot { position: absolute; top: 4px; right: 4px; width: 8px; height: 8px; border-radius: 50%; background: var(--good); }
  .dot.alert { background: var(--bad); }

  @media (max-width: 860px) {
    .layout {
      grid-template-columns: minmax(0, 1fr);
      grid-template-rows: auto minmax(0, 1fr) auto;
      grid-template-areas: 'header' 'main' 'nav';
    }
    .layout.mapmode { grid-template-columns: minmax(0, 1fr); grid-template-rows: auto minmax(0, 1fr) auto; grid-template-areas: 'header' 'main' 'nav'; }
    main.mapmain { padding: 0; }
    /* v0.22.17: one row of five icon tabs; the rest of the screens open from "More". */
    nav.tabbar {
      display: grid; grid-template-columns: repeat(5, minmax(0, 1fr)); gap: 0;
      border-top: 1px solid var(--line);
      background: var(--panel);
      padding: 0.2rem 0.25rem calc(0.2rem + env(safe-area-inset-bottom));
      position: relative; z-index: 22;
    }
    nav.tabbar button { display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 0.1rem; min-width: 0; min-height: 3.1rem;
      padding: 0.25rem 0.1rem 0.15rem; background: none; border: none; border-radius: 10px; color: var(--muted); }
    nav.tabbar button.active { color: var(--accent); }
    nav.tabbar button.active .ic { background: color-mix(in srgb, var(--accent) 16%, transparent); }
    nav.tabbar .ic { position: relative; display: grid; place-items: center; padding: 0.1rem 0.9rem; border-radius: 999px; }
    nav.tabbar .tl { font-size: calc(0.74rem / var(--fs-scale)); line-height: 1.15; max-width: 100%; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    nav.tabbar .dot, .tile .dot { top: 0; right: 0.55rem; width: 9px; height: 9px; border: 2px solid var(--panel); box-sizing: content-box; }
    .cnt { position: absolute; top: -0.2rem; right: 0.25rem; min-width: 1.1rem; padding: 0 0.25rem; border-radius: 999px; background: var(--accent); color: #1a1408;
      font-size: 0.68rem; font-weight: 700; line-height: 1.1rem; text-align: center; }
    .more-back { position: fixed; left: 0; right: 0; top: 0; z-index: 21; background: rgba(0, 0, 0, 0.55); display: flex; align-items: flex-end; animation: more-fade 0.15s ease-out; }
    .more { width: 100%; background: var(--panel); border-top: 1px solid var(--line); border-radius: 16px 16px 0 0; padding: 0.9rem calc(0.7rem + var(--notch-r)) 0.5rem calc(0.7rem + var(--notch-l)); box-shadow: 0 -8px 28px rgba(0, 0, 0, 0.6);
      max-height: 80%; overflow-y: auto; animation: more-up 0.18s ease-out; }
    .tiles { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 0.5rem; }
    .tile { display: flex; flex-direction: column; align-items: center; justify-content: flex-start; gap: 0.3rem; min-width: 0; min-height: 4.6rem; padding: 0.6rem 0.15rem 0.45rem;
      border-radius: 12px; background: var(--panel-2); }
    .tile.active { border-color: var(--accent); color: var(--accent); }
    .tile .ic { position: relative; display: grid; place-items: center; color: var(--accent); }
    .tile .tl { font-size: calc(0.85rem / var(--fs-scale) * min(var(--fs-scale), 1.08)); line-height: 1.15; text-align: center; max-width: 100%; overflow-wrap: anywhere; hyphens: auto; }
    .tile .dot { top: -2px; right: -4px; border-color: var(--panel-2); }
    .tile .cnt { top: -0.35rem; right: -0.6rem; }
    .ver { text-align: center; margin: 0.6rem 0 0; }
    @keyframes more-up { from { transform: translateY(1.5rem); opacity: 0; } to { transform: none; opacity: 1; } }
    @keyframes more-fade { from { opacity: 0; } to { opacity: 1; } }
    main.hide-on-mobile { display: none; }
    aside { display: none; grid-area: main; padding: 0.75rem; }
    aside.show-on-mobile { display: block; }
    .layout.wide { grid-template-columns: minmax(0, 1fr); grid-template-areas: 'header' 'main' 'nav'; grid-template-rows: auto minmax(0, 1fr) auto; }
  }

  .notices { position: fixed; top: 0.5rem; left: 50%; transform: translateX(-50%); z-index: 200; display: flex; flex-direction: column; gap: 0.35rem; width: min(34rem, 94vw); pointer-events: none; }
  .notice { pointer-events: auto; display: flex; gap: 0.5rem; align-items: flex-start; text-align: left; padding: 0.5rem 0.8rem; border-radius: 10px; background: var(--panel-2); border: 1px solid var(--good); box-shadow: 0 6px 18px rgba(0, 0, 0, 0.45); font-size: 0.88rem; min-height: 0; animation: notice-in 0.25s ease-out; }
  .notice.warn { border-color: var(--accent); }
  .notice.bad { border-color: var(--bad); }
  .notice .ni { flex: none; }
  @keyframes notice-in { from { opacity: 0; transform: translateY(-8px); } to { opacity: 1; transform: none; } }
  @media (max-width: 860px) {
    :global(body:has(input:focus:not([type='checkbox']):not([type='radio']):not([type='range']), textarea:focus)) .cards { display: none; }
  }
  .banned { max-width: 32rem; margin: 20vh auto 0; text-align: center; }
  .banned .row { justify-content: center; }
  .banned:has(.line) { margin-top: 6vh; }
  .banned .line { display: flex; flex-direction: column; height: min(24rem, 55vh); text-align: left; border: 1px solid var(--line); border-radius: 10px; overflow: hidden; }
</style>
