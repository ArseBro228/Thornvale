import { untrack } from 'svelte';
import { isBusy, setBusy } from './busy.svelte';
import { share, show } from './share';
import { joinParty, joinPartyFight, logLength, withFullLog } from './logjoin';
import { errText } from './logtext.svelte';
import type { RealtimeChannel, Session } from '@supabase/supabase-js';
import { saveStep } from './authlink';
import { emailLink, forgetLogin, kept, otherLink, reachable, supabase } from './supabase';
import { confirm } from './ask.svelte';
import { report, reportAs } from './report';
import { contentRevs, keptRows } from './contentcache';
import { allRows, WORLD, type WorldName } from './worldtables';
import { askToStay, prune } from './localstore';
import { listen, unlisten } from './realtime';
import { errorCode, lineTrouble, noFunction } from './textcodes';
import { CHAIN_HEADER, chainHeader, keepRules, net, type Rules } from './net';
import { askPulse, onBeat, onPulse, pokePulse, setHot, startPulse } from './pulse';
import { __t, trData } from './i18n/index.svelte';
import { noticeChanges } from './notify.svelte';
import { setMagic, type Grand, type RuneWord } from './magic';
import type { Oath } from './oath';
import { applySigils, ISLE_REGIONS } from './types';
import { shaped, shapeIn } from './shapes';
import { tuneSkill } from './skilltune';
import { knowSpecs } from './skillfacts';
import { HIDDEN_CLASSES } from './classinfo';
import type {
  Dungeon,
  ItemTemplate,
  Mastery,
  Sigil,
  Answer,
  Hide,
  KinSpoil,
  AutoStyle,
  Proficiency,
  Recipe,
  Resource,
  Ingredient,
  Battle,
  BossDamage,
  FightAction,
  ChatMessage,
  ChatStatus,
  ClassRole,
  Monster,
  MonsterMove,
  MonsterTrait,
  Training,
  MyState,
  Skill,
  ZonePath,
  Region,
  RegionRoad,
  PartyState,
  Perk,
  SkillPoints,
  Subclass,
  StatId,
  WeaponType,
  WorldBoss,
  Zone,
  PlaceSpot,
} from './types';

// v0.21.0: the game's content (places, monsters, roads, skills...) is large and is only ever replaced as a whole,
// never changed in place. Deep $state wrapped every one of those thousands of rows in a reactive proxy, and the map
// read through them thousands of times per update. They are kept raw: replacing a list is what updates the UI.
let raw_zones = $state.raw<Zone[]>([]);
let raw_monsters = $state.raw<Monster[]>([]);
let raw_paths = $state.raw<ZonePath[]>([]);
let raw_regions = $state.raw<Region[]>([]);
let raw_roads = $state.raw<RegionRoad[]>([]);
let raw_skills = $state.raw<Skill[]>([]);
let raw_perks = $state.raw<Perk[]>([]);
let raw_masteries = $state.raw<Mastery[]>([]);
let raw_sigils = $state.raw<Sigil[]>([]);
let raw_answers = $state.raw<Answer[]>([]);
let raw_hides = $state.raw<Hide[]>([]);
let raw_kinSpoils = $state.raw<KinSpoil[]>([]);
let raw_oaths = $state.raw<Oath[]>([]);
let raw_grands = $state.raw<Grand[]>([]);
let raw_words = $state.raw<RuneWord[]>([]);
let raw_recipes = $state.raw<Recipe[]>([]);
let raw_dungeons = $state.raw<Dungeon[]>([]);
let raw_spots = $state.raw<PlaceSpot[]>([]);
let raw_lootNames = $state.raw<Record<string, string>>({});
let raw_itemBrief = $state.raw<Record<string, ItemTemplate>>({});

// One shared reactive store for the whole client.
export const game = $state({
  ready: false,
  /** v0.40.7: how many of the world's tables are in (loadContent). */
  world: { have: 0, of: 0 },
  session: null as Session | null,
  me: null as MyState | null,
  get zones(): Zone[] { return raw_zones; },
  set zones(v: Zone[]) { raw_zones = v; },
  /** v0.22.10: dungeons (none on an older server). */
  get dungeons(): Dungeon[] { return raw_dungeons; },
  set dungeons(v: Dungeon[]) { raw_dungeons = v; },
  /** v0.29.9: the saved spot of every place inside its land (none on an older server). */
  get spots(): PlaceSpot[] { return raw_spots; },
  set spots(v: PlaceSpot[]) { raw_spots = v; },
  get monsters(): Monster[] { return raw_monsters; },
  set monsters(v: Monster[]) { raw_monsters = v; },
  get paths(): ZonePath[] { return raw_paths; },
  set paths(v: ZonePath[]) { raw_paths = v; },
  get regions(): Region[] { return raw_regions; },
  set regions(v: Region[]) { raw_regions = v; },
  get roads(): RegionRoad[] { return raw_roads; },
  set roads(v: RegionRoad[]) { raw_roads = v; },
  get skills(): Skill[] { return skills_now; },
  set skills(v: Skill[]) { raw_skills = v; },
  subclasses: [] as Subclass[],
  roles: [] as ClassRole[],
  get perks(): Perk[] { return raw_perks; },
  set perks(v: Perk[]) { raw_perks = v; },
  get masteries(): Mastery[] { return raw_masteries; },
  set masteries(v: Mastery[]) { raw_masteries = v; },
  get sigils(): Sigil[] { return raw_sigils; },
  set sigils(v: Sigil[]) { raw_sigils = v; },
  get answers(): Answer[] { return raw_answers; },
  set answers(v: Answer[]) { raw_answers = v; },
  /** v0.35.0: hides (none on an older server). */
  get hides(): Hide[] { return raw_hides; },
  set hides(v: Hide[]) { raw_hides = v; },
  /** v0.37.4: what each kind of monster leaves (none on an older server). */
  get kinSpoils(): KinSpoil[] { return raw_kinSpoils; },
  set kinSpoils(v: KinSpoil[]) { raw_kinSpoils = v; },
  /** v0.35.2: the oaths of an Oathsworn (none on an older server). */
  get oaths(): Oath[] { return raw_oaths; },
  set oaths(v: Oath[]) { raw_oaths = v; },
  /** v0.34.8: grand enchantments and rune words (none on an older server). */
  get grands(): Grand[] { return raw_grands; },
  set grands(v: Grand[]) { raw_grands = v; },
  get runeWords(): RuneWord[] { return raw_words; },
  set runeWords(v: RuneWord[]) { raw_words = v; },
  skillPoints: null as SkillPoints | null,
  chat: [] as ChatMessage[],
  boss: null as WorldBoss | null,
  board: [] as BossDamage[],
  online: [] as string[],
  // difference between server clock and ours, so timers line up
  clockSkewMs: 0,
  // when `me` was fetched (the server's clock, ms), for HP regen display
  fetchedAt: 0,
  /** v0.14.9: offline auto-combat still being replayed: how far behind the hero was at most and is now (ms). */
  catchup: null as { total: number; behind: number } | null,
  toast: null as { text: string; kind: 'error' | 'ok' } | null,
  /** An action is on its way: buttons wait. v0.39.8: counted, so the first of two to finish does not free them for both. */
  get busy(): boolean { return isBusy(); },
  set busy(on: boolean) { setBusy(on); },
  guideOpen: false,
  /** v0.14.7: open the guide on a tab, with a search already typed (the item database). */
  guideAsk: null as { tab: string; q: string } | null,
  /** v0.8.4: the consumables pouch window. */
  pouchOpen: false,
  /** v0.33.9: the Cooking & camp window and its tab */
  cookOpen: false,
  cookTab: 'cook' as 'cook' | 'eat' | 'camp',
  // the fight that just ended, shown until the player moves on
  lastBattle: null as Battle | null,
  get lootNames(): Record<string, string> { return raw_lootNames; },
  set lootNames(v: Record<string, string>) { raw_lootNames = v; },
  /** v0.10.7: a few fields of every item template (recipe grouping). */
  get itemBrief(): Record<string, ItemTemplate> { return raw_itemBrief; },
  set itemBrief(v: Record<string, ItemTemplate>) { raw_itemBrief = v; },
  /** v0.5.7 weapon categories by id (empty on older servers). */
  weaponTypes: {} as Record<string, WeaponType>,
  monsterTraits: {} as Record<string, MonsterTrait>,
  trainings: [] as Training[],
  monsterMoves: {} as Record<string, MonsterMove>,
  /** v0.9.8: arrow kinds for the quiver. */
  arrowTypes: {} as Record<string, ItemTemplate>,
  /** v0.6.2: materials and Workshop patterns. */
  resources: {} as Record<string, Resource>,
  /** v0.21.7: cooking ingredients by resource id (empty on an older server). */
  ingredients: {} as Record<string, Ingredient>,
  get recipes(): Recipe[] { return raw_recipes; },
  set recipes(v: Recipe[]) { raw_recipes = v; },
  proficiencies: [] as Proficiency[],
  isAdmin: false,
  /** v0.20.1: why this hero may not play (ban text from the server), or null. */
  banned: null as string | null,
  /** v0.26.5: the hero could not be loaded at login (server busy); the app shows a Try again screen instead of hero creation. */
  loadFailed: false,
  /** v0.39.8: the oldest version of the game the server still works with (null: any). An older page has to reload. */
  minClient: null as string | null,
  /** v0.20.1: your chat mute and moderation notices you have not seen. */
  chatStatus: null as ChatStatus | null,
  /** True after opening a password reset link: the app asks for a new password. */
  passwordRecovery: false,
  /** v0.30.8: an email that still has to be confirmed (after signing up or a refused login). */
  unconfirmedEmail: null as string | null,
  /** v0.40.3: why the login page's form was not accepted; it stands in the form until it is sent again or another one is opened. */
  authError: null as string | null,
  /** Party, invites and the shared party fight (null on databases older than v0.2.5). */
  party: null as PartyState | null,
  /** Set to switch the main tab (e.g. 'city' from the Adventure tab); App clears it. */
  wantTab: null as string | null,
  /** The Adventure tab shows the world map instead of the place you are in (v0.4.1). */
  mapOpen: false,
  /** v0.18.2: the window for what the hero is doing now (opened from the status line). */
  activityOpen: false,
  /** v0.18.2: bumped to bring a hidden fight window back. */
  fightShow: 0,
  /** v0.18.2: set (to 1) to have the map open the land and area you stand in, with its panel; the map clears it. */
  mapHere: 0,
  /** v0.40.6: set to a land to have the map show it with its panel; the map clears it. */
  mapLand: null as string | null,
  /** v0.18.2: set to open the Hero tab on a view ('gear', 'materials'...); Hero clears it. */
  heroView: null as string | null,
  /** Which part of the Skills page is open: the loadout, the tree or the Combo book. */
  perksView: 'skills' as 'skills' | 'perks' | 'combos' | 'echoes',
});
// v0.35.9: the pages of an Unwritten are empty rows in the content; what this hero has written on them comes with the state. Everybody who asks for a skill gets the written one.
const written_rows = $derived(game.me?.written?.rows?.length ? JSON.stringify(game.me.written.rows) : '');
const skills_now = $derived.by(() => {
  if (!written_rows) return raw_skills;
  const mine = new Map((JSON.parse(written_rows) as Skill[]).map((s) => [s.id, s]));
  return raw_skills.map((s) => mine.get(s.id) ?? s);
});

let toastTimer: ReturnType<typeof setTimeout> | undefined;
export function toast(text: string, kind: 'error' | 'ok' = 'ok') {
  game.toast = { text, kind };
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => (game.toast = null), kind === 'error' ? 6000 : 3500); // errors stay longer (v0.18.0)
}


/** Moves once a minute: a text such as "12 min ago" that has no clock of its own is written again then. */
let minute = $state(0);
/** Called every second while somebody looks at the game (ticker.svelte.ts). */
export function minuteTick(t = Math.floor(Date.now() / 60_000)) {
  if (t !== minute) minute = t;
}
export function serverNow(): number {
  void minute;
  return Date.now() + game.clockSkewMs;
}

/** HP including regeneration since we last fetched (full regen in 120s, like the server). */
export function liveHp(now = serverNow()): number {
  return heroHp(now).hp;
}

/**
 * v0.8.7: the one HP value every bar shows. In a fight it is that fight's HP (wounds do not
 * close while you fight); outside it is the stored HP plus regeneration since we fetched,
 * like the server's current_hp().
 */
export function heroHp(now = serverNow()): { hp: number; max: number } {
  if (!game.me) return { hp: 0, max: 0 };
  const b = game.me.battle;
  if (b && b.status === 'active') {
    const pf = game.party?.fight && b.group_id && game.party.fight.id === b.group_id ? game.party.fight : null;
    const mine = pf?.heroes?.find((h) => h.character_id === game.me!.character.id);
    if (mine) return { hp: Math.max(0, mine.hp), max: mine.max_hp };
    return { hp: Math.max(0, b.hero_hp), max: b.hero_max_hp };
  }
  const max = game.me.stats.max_hp;
  const secs = (now - game.fetchedAt) / 1000;
  // v0.27.1: beyond a hearth barrier healing is slower (none at night) and the gloom bites every 5 seconds,
  // like the server's hp_at().
  const cl = game.me.clime;
  if (cl?.on && (cl.gloom ?? 0) > 0) {
    const t = Math.max(0, Math.floor(secs / 5) * 5);
    // v0.27.7: a ward keeps the dark off until it runs out
    const ward = cl.ward_until ? Math.max(0, (Date.parse(cl.ward_until) - game.fetchedAt) / 1000) : 0;
    const hp = game.me.hp + ((cl.regen ?? 1) / 120) * max * t - ((cl.tick ?? 0) / 5) * max * Math.max(0, t - ward);
    return { hp: Math.max(0, Math.min(max, Math.floor(hp))), max };
  }
  const regen = Math.floor(secs * (max / 120));
  return { hp: Math.min(max, game.me.hp + regen), max };
}

/** Mana outside fights, including slow regeneration since we last fetched (like the server). */
export function liveMana(now = serverNow()): number {
  if (!game.me) return 0;
  const max = game.me.max_mana ?? 0;
  if (game.me.mana == null) return max;
  const secs = game.me.mana_regen_secs ?? 300;
  const regen = Math.floor(((now - game.fetchedAt) / 1000) * (max / secs));
  return Math.min(max, game.me.mana + regen);
}

// ---------------------------------------------------------------------------
// Auth
// ---------------------------------------------------------------------------

/** v0.39.8: true while the page is being left on purpose (logging out), so that nothing else reloads it. */
let leaving = false;

/**
 * v0.39.8: the login on this device. Null with a kept account (supabase.ts: kept) means: it could not be renewed now,
 * no connection or a busy server. The hero is still there, so the start screen must not offer to begin anew.
 */
async function askSession(): Promise<Session | null> {
  const k = kept();
  const got = supabase.auth.getSession().then((r) => r.data.session);
  if (!k || k.until > Date.now() + 90_000) return got;
  // Without a connection the renewal is tried for 25 s before it says so. When it succeeds later, we are told (initAuth).
  if (navigator.onLine === false) return null;
  return Promise.race([got, new Promise<null>((r) => setTimeout(() => r(null), 8000))]);
}

export async function initAuth() {
  try {
    let link = emailLink.type;
    if (otherLink) {
      history.replaceState(null, '', location.pathname);
      const yes = await confirm(kept()?.guest
        ? 'This link belongs to another account. On this device you play a guest hero that is not saved: after switching you cannot get back to it. Switch anyway?'
        : 'This link belongs to another account than the one you play on this device. Switch to it?', { yes: 'Switch', danger: !!kept()?.guest });
      if (!yes) link = null;
      else {
        const { error } = await supabase.auth.setSession(otherLink);
        if (error) { link = null; toast(errText(error), 'error'); }
      }
    }
    game.session = await askSession();
    reportAs(game.session?.access_token ?? null);
    // v0.30.8: the reset link's PASSWORD_RECOVERY event fires before we listen, so read the link itself.
    if (link === 'recovery' && game.session) game.passwordRecovery = true;
    if (emailLink.errorCode) {
      toast('That email link has expired or was already used. Ask for a new one.', 'error');
      history.replaceState(null, '', location.pathname);
    } else if (emailLink.half) {
      // v0.40.2: a new address is confirmed from both mailboxes; this was the first of the two letters.
      toast('One letter is done. Now open the link in the other one, in your other mailbox.');
      history.replaceState(null, '', location.pathname);
    } else if ((link === 'signup' || link === 'email_change') && game.session) {
      toast('Email confirmed. Welcome to Thornvale!');
    }
  } catch (e) {
    report('login', e);
  }
  supabase.auth.onAuthStateChange((event, session) => {
    if (event === 'PASSWORD_RECOVERY') game.passwordRecovery = true;
    const was = game.session?.user.id;
    reportAs(session?.access_token ?? null);
    // v0.39.8: logged out, or another account (also from another tab): begin with a clean page. Dozens of stores
    // hold what the last hero saw, and one that is forgotten shows it to the next.
    if (was && was !== session?.user.id) {
      if (!leaving) location.reload();
      return;
    }
    game.session = session;
    if (session && !was) void enter();
  });
  // Not reached at the start: try again by itself when the connection or the player is back. v0.40.3: listening before the
  // first try, which can take a while without a connection.
  let back = false;
  const again = () => {
    if (entering) back = true;
    else if (game.loadFailed && !game.me && !document.hidden) void retryLogin();
  };
  addEventListener('online', again);
  document.addEventListener('visibilitychange', again);
  await enter();
  if (back) again();
  // A stored login that was not renewed: cheap to ask for. The whole world once more: only now and then, a server that
  // could not answer has enough to do.
  let n = 0;
  setInterval(() => { if (!game.session || ++n % 3 === 0) again(); }, 20_000);
}

let entering: Promise<void> | null = null;
/** Loads the hero of this login, once at a time. Whatever goes wrong ends on a screen with a way on, never on the lanterns. */
function enter(): Promise<void> {
  return (entering ??= (async () => {
    game.ready = false;
    try {
      if (!game.session && kept()) game.loadFailed = true;
      else await afterLogin();
    } catch (e) {
      report('login', e);
      game.loadFailed = !game.me;
    } finally {
      game.ready = true;
    }
  })().finally(() => (entering = null)));
}

async function afterLogin() {
  if (!game.session) {
    return;     // nobody is logged in: the start screen (a log-out begins with a clean page, see initAuth)
  }
  // v0.31.1: which calls may share a request. Known from the last visit already; asked again without waiting.
  if (net.on) void loadPlayRules();
  else await loadPlayRules();
  const world = loadContent(), admin = checkAdmin();
  let ok = await refresh(true);
  // v0.40.7: nobody waits for the whole world to be asked for a name: the form needs none of it. The rest comes in behind it (createHero waits).
  if (ok && !game.me && !game.banned) game.ready = true;
  const [came] = await Promise.all([world, admin]);
  // v0.26.5: a busy server once left players on the loading screen for good. Ask again a few times before giving up.
  for (let i = 1; !ok && !game.banned && i <= 3; i++) {
    await new Promise((r) => setTimeout(r, 1500 * i));
    ok = await refresh(i < 3);
  }
  if (!came && !game.banned) { showMe(null); ok = false; }
  game.loadFailed = !ok && !game.banned;
  if (game.banned || !ok) return;
  await Promise.all([loadChat(), loadBoss(), loadChatStatus()]);
  startRealtime();
  startPartyPoll();
  startPulse(() => myChannel?.state === 'joined');
  offOnline?.();
  offOnline = onBeat(() => void loadOnline());
  void loadOnline();
}
let offOnline: (() => void) | null = null;

/** v0.31.1: asks the server which calls may travel together in one request (none on an older database). */
export async function loadPlayRules() {
  const { data, error } = await supabase.rpc('play_info');
  if (error) {
    // No play() on this database: every call goes out on its own, as it always did.
    if (noFunction(error)) keepRules(null);
    return;
  }
  keepRules(data as Rules);
  game.minClient = (data as { min_client?: string }).min_client ?? null;
}

// v0.31.1: answers can arrive out of order (a slow sync behind a quick action). Each question for the hero's
// state gets a number; an answer older than what is already on screen is dropped instead of overwriting it.
// Answers that came through play() also carry the server's own revision (_rev), which only grows.
let asked = 0;
let applied = 0;
let appliedRev = 0;
/** The hero's stamp (hero_stamp) that came with the state we show. */
let stateStamp: string | null = null;
function isFresh(tag: number, s: MyState | null): boolean {
  const rev = s?._rev ?? 0;
  if (tag < applied || (rev > 0 && rev < appliedRev)) return false;
  applied = tag;
  if (rev > 0) appliedRev = rev;
  return true;
}
/** Says "what is on screen now is newer than any state asked for before this moment". */
function stateTouched() {
  applied = ++asked;
}
net.onBatch((b) => {
  if (b.hadState) {
    stateStamp = b.hs;
    return;
  }
  // Any answer (also the small heartbeat) carries the hero's stamp. If it is not the one we show, something
  // changed behind our back (a party leader's fight, an admin's gift, another tab): fetch the hero.
  if (!b.hs || !stateStamp || b.hs === stateStamp || !game.me) return;
  if (game.me.battle?.status === 'active' || game.busy || replaying) return;
  // v0.39.8: taken as seen only when the hero is really fetched; before, a change that came during a fight was forgotten.
  stateStamp = b.hs;
  void catchUp().then((ok) => { if (ok === false) stateStamp = '?'; });
});

let chainN = 0;
type Marked<B> = B & { setHeader(name: string, value: string): Marked<B> };
/** Puts a call into chain `g` at position `pos` (no chain: the call is left as it is). */
function inChain<B>(b: B, g: string | undefined, pos: number): B {
  return g ? ((b as Marked<B>).setHeader(CHAIN_HEADER, chainHeader(g, pos)) as B) : b;
}

export async function playAsGuest() {
  // v0.39.8: never a new guest over a hero that is only out of reach.
  if (kept()) return retryLogin();
  const { error } = await supabase.auth.signInAnonymously();
  if (error) toast(errText(error), 'error');
}

/** Passwords: 8 to 72 characters (72 is the most bcrypt uses). */
export function passwordProblem(pw: string): string | null {
  if (pw.length < 8) return 'Use at least 8 characters for your password.';
  if (pw.length > 72) return 'Use at most 72 characters for your password.';
  return null;
}

export function authErrText(e: unknown): string {
  // The login service says this with status 500, which errText takes for a busy server.
  if (/error sending|not authorized/i.test(String((e as { message?: unknown } | null)?.message ?? ''))) return 'The letter could not be sent, so nothing was changed. Try again later, or ask us on Discord.';
  const msg = errText(e);
  if (/invalid login credentials/i.test(msg)) return 'Wrong name or password.';
  if (/already (been )?registered|already exists/i.test(msg)) return 'That email already has an account. Log in instead.';
  if (/email not confirmed/i.test(msg)) return 'Confirm your email first: open the link we sent you.';
  if (/rate limit|too many|for security purposes/i.test(msg)) return 'Too many tries. Wait a few minutes and try again.';
  return msg;
}

/** v0.39.8: asks before another login takes the place of a guest hero that is still on this device. */
const mayReplace = async () => !kept()?.guest || await confirm('A guest hero that is not saved is still on this device. If you log in to another account you cannot get back to it. Go on?', { yes: 'Log in', danger: true });

/** Logs in with a hero name or an email, plus a password. Returns true on success. */
export async function logIn(login: string, password: string): Promise<boolean> {
  login = login.trim();
  let email = login;
  if (!(await mayReplace())) return false;
  game.authError = null;
  game.busy = true;
  try {
    if (!login.includes('@')) {
      const { data, error } = await supabase.rpc('login_email', { p_name: login, p_password: password });
      if (error) throw error;
      const r = data as { email?: string; error?: string };
      if (!r.email) {
        game.authError = r.error ?? __t('Wrong name or password.');
        return false;
      }
      email = r.email;
    }
    const { error } = await supabase.auth.signInWithPassword({ email, password });
    if (error) {
      if (/email not confirmed/i.test(errText(error))) game.unconfirmedEmail = email;
      throw error;
    }
    game.unconfirmedEmail = null;
    return true;
  } catch (e) {
    game.authError = authErrText(e);
    return false;
  } finally {
    game.busy = false;
  }
}

/** Makes a new account with an email and password. Your hero name is chosen next. */
export async function signUp(email: string, password: string): Promise<boolean> {
  const bad = passwordProblem(password);
  if (bad) {
    game.authError = bad;
    return false;
  }
  if (!(await mayReplace())) return false;
  game.authError = null;
  game.busy = true;
  try {
    const { data, error } = await supabase.auth.signUp({
      email: email.trim(),
      password,
      options: { emailRedirectTo: window.location.origin },
    });
    if (error) throw error;
    if (!data.session) {
      game.unconfirmedEmail = email.trim();
      return false;
    }
    return true;
  } catch (e) {
    game.authError = authErrText(e);
    return false;
  } finally {
    game.busy = false;
  }
}

/** v0.30.8: sends the confirm-your-email letter again. */
export async function resendConfirmation(email: string) {
  game.busy = true;
  const { error } = await supabase.auth.resend({ type: 'signup', email: email.trim(), options: { emailRedirectTo: window.location.origin } });
  game.busy = false;
  if (error) toast(authErrText(error), 'error');
  else toast('Sent. Check your inbox and your spam folder.');
}

/** Emails a link to set a new password. */
export async function sendPasswordReset(email: string) {
  game.authError = null;
  game.busy = true;
  const { error } = await supabase.auth.resetPasswordForEmail(email.trim(), { redirectTo: window.location.origin });
  game.busy = false;
  if (error) game.authError = authErrText(error);
  else toast('If that email has an account, a link to set a new password is on its way. Check your spam folder too.');
}

/** Sets a new password for the signed-in account (also used after a reset link). */
export async function changePassword(password: string): Promise<boolean> {
  const bad = passwordProblem(password);
  if (bad) {
    toast(bad, 'error');
    return false;
  }
  game.busy = true;
  const first = saveStep(game.session?.user) === 'password';
  const { error } = await supabase.auth.updateUser(first ? { password, data: { no_password: null } } : { password });
  game.busy = false;
  if (error) {
    toast(authErrText(error), 'error');
    return false;
  }
  game.passwordRecovery = false;
  toast(first ? 'Hero saved. You can now log in with your hero name or email and this password.' : 'Password saved.');
  return true;
}

/**
 * Turns a guest into a full account: first the e-mail (here), then the password (changePassword). The account (and
 * hero, items and admin rights) stays the same; only a way to log back in is added. v0.39.8: until the password is
 * set the account remembers that it has none (no_password), however long the letter takes and wherever it is opened.
 */
export async function saveGuest(email: string): Promise<boolean> {
  game.busy = true;
  try {
    const { data, error } = await supabase.auth.updateUser({ email: email.trim(), data: { no_password: true } }, { emailRedirectTo: window.location.origin });
    if (error) throw error;
    if (saveStep(data.user) === 'letter') toast('We sent you a letter. Open the link in it, then set your password.');
    else await supabase.auth.refreshSession();
    return true;
  } catch (e) {
    toast(authErrText(e), 'error');
    return false;
  } finally {
    game.busy = false;
  }
}

/** Asks the server whether the letter was opened: it may have been on another device, which this one does not hear of. */
export async function checkLetter() {
  game.busy = true;
  const { data, error } = await supabase.auth.refreshSession();
  game.busy = false;
  if (error) toast(authErrText(error), 'error');
  else if (saveStep(data.user) === 'letter') toast('The link was not opened yet. The letter can take a few minutes.');
}

/** "Log out", which asks first when there is no way back in. */
export async function leave() {
  const k = kept();
  if (k?.guest && !(await confirm('Log out of a guest hero? You will not be able to get back in. Save it with an email and password first.', { yes: 'Log out', danger: true }))) return;
  if (k?.step === 'password' && !(await confirm('This hero has no password yet. Without one you can only get back in with a letter to your email (Forgot your password?). Log out anyway?', { yes: 'Log out', danger: true }))) return;
  await signOut();
}

/** v0.39.8: ends the login of this device, also without a connection. Other devices stay logged in. */
export async function signOut() {
  leaving = true;
  // The device forgets the login first; telling the server may take until the connection is back, so it is not waited for long.
  if (game.session) await Promise.race([supabase.auth.signOut({ scope: 'local' }), new Promise((r) => setTimeout(r, 4000))]).catch(() => {});
  forgetLogin();
  location.reload();
}

// ---------------------------------------------------------------------------
// Data
// ---------------------------------------------------------------------------

/** v0.6.1: places come and go with guild buildings: only theirs and the paths to them are fetched (all of them are 2 MB). False when they did not come. */
export async function reloadPlaces(): Promise<boolean> {
  const [z, paths] = await Promise.all([
    allRows<Zone>(supabase, { ...WORLD.zones, where: (q) => q.not('settlement', 'is', null) }),
    allRows<ZonePath>(supabase, { ...WORLD.zone_paths, where: (q) => q.or('a.like.stl_*,b.like.stl_*') }),
  ]);
  if (!z || !paths) return false;
  const guilds = (id: string) => id.startsWith('stl_');
  game.zones = [...game.zones.filter((x) => x.settlement == null), ...z].sort((a, b) => a.sort - b.sort);
  game.paths = [...game.paths.filter((p) => !guilds(p.a) && !guilds(p.b)), ...paths];
  return true;
}

/** v0.22.4: every row of a table (or the chosen columns), page by page. Null if any page failed: never a part. */
export const fetchRows = <T>(table: string, order?: string[], columns?: string): Promise<T[] | null> => allRows<T>(supabase, { table, order, columns });
/** v0.41.6: a table of the world (worldtables.ts), from the device, from the website's shelf or from the server. */
export const worldRows = <T>(name: WorldName): Promise<T[] | null> =>
  keptRows<T>(name, WORLD[name].table, (en) => allRows<T>(supabase, WORLD[name], en));
/** v0.39.8: without these there is no world to play in: the start says so instead of opening an empty one. */
const NEEDED = new Set(['zones', 'monsters', 'skills', 'regions', 'item_briefs_2']);

/** Loads the world's data. False when something the game cannot do without did not come. */
async function loadContent(): Promise<boolean> {
  // v0.21.0: every table in one parallel batch (they were fetched in ~10 rounds one after another).
  // v0.22.4: and each one only if it changed since this device last saw it (see contentcache.ts).
  void contentRevs(true);
  let ok = true;
  game.world = { have: 0, of: 0 };
  // v0.39.8: a table that did not come is asked for twice more; what is there already stays. It used to become an empty
  // list, and the map, the skills or the item names were gone until the next visit.
  async function get<T>(name: WorldName, set: (rows: T[]) => void) {
    game.world.of++;
    for (let i = 0; i < 3; i++) {
      if (i) await new Promise((r) => setTimeout(r, 1200 * i));
      const rows = await worldRows<T>(name);
      if (rows) { game.world.have++; return set(rows); }
    }
    if (NEEDED.has(name)) ok = false;
  }
  const byId = <T extends { id: string }>(rows: T[]) => Object.fromEntries(rows.map((r) => [r.id, r])) as Record<string, T>;
  await Promise.all([
    get<Zone>('zones', (r) => { game.zones = r; }),
    get<Monster>('monsters', (r) => { game.monsters = r; }),
    get<Subclass>('subclasses', (r) => { game.subclasses = r; knowSpecs(r); }),
    get<Perk>('perks', (r) => { game.perks = r; }),
    get<ItemTemplate>('item_briefs_2', (r) => { game.lootNames = Object.fromEntries(r.map((i) => [i.id, i.name])); game.itemBrief = byId(r); }),
    get<ZonePath>('zone_paths', (r) => { game.paths = r; }),
    get<Skill>('skills', (r) => { game.skills = r; }),
    get<Region>('regions', (rows) => { game.regions = rows.map((r) => ({ ...r, x: Number(r.x), y: Number(r.y) })); }),
    get<RegionRoad>('region_roads', (r) => { game.roads = r; }),
    get<WeaponType>('weapon_types', (r) => { game.weaponTypes = byId(r); }),
    get<MonsterTrait>('monster_traits', (r) => { game.monsterTraits = byId(r); }),
    get<MonsterMove>('monster_moves', (r) => { game.monsterMoves = byId(r); }),
    get<Training>('trainings', (r) => { game.trainings = r; }),
    get<Resource>('resources', (r) => { game.resources = byId(r); }),
    get<Recipe>('recipes', (r) => { game.recipes = r; }),
    get<ItemTemplate>('arrow_types', (r) => { game.arrowTypes = byId(r); }),
    get<Proficiency>('proficiencies', (r) => { game.proficiencies = r; }),
    get<ClassRole>('class_roles', (r) => { game.roles = r; }),
    get<Mastery>('masteries', (r) => { game.masteries = r; }),
    get<Sigil>('sigils', (r) => { game.sigils = r; }),
    get<Ingredient>('ingredients', (r) => { game.ingredients = byId(r); }),
    get<Dungeon>('dungeons', (r) => { game.dungeons = r; }),
    get<PlaceSpot>('place_spots', (r) => { game.spots = r.map((x) => ({ ...x, dx: Number(x.dx), dy: Number(x.dy) })); }),
    get<Answer>('answers', (r) => { game.answers = r; }),
    get<Grand>('grand_enchants', (r) => { game.grands = r; }),
    get<RuneWord>('rune_words', (r) => { game.runeWords = r; }),
    get<Hide>('hides', (r) => { game.hides = r; }),
    get<Oath>('oaths', (r) => { game.oaths = r; }),
    get<KinSpoil>('kin_spoils', (r) => { game.kinSpoils = r; }),
  ]);
  setMagic(game.grands, game.runeWords);
  // The device's copies (world data, map pictures) are asked to stay; ones unused for a month go (an older world).
  askToStay();
  setTimeout(() => void prune('pics', 30).then(() => prune('data', 30)), 20_000);
  return ok;
}

/** v0.29.9: fetch the saved place spots again (after an admin moves places). */
export async function reloadSpots() {
  const rows = await fetchRows<PlaceSpot>('place_spots', ['key']);
  if (rows) game.spots = rows.map((x) => ({ ...x, dx: Number(x.dx), dy: Number(x.dy) }));
}

/** v0.9.3: refetch skills, passives and masteries (the Wanderer's Path appears at level 25; v0.35.7: a class that is on no list appears when it is found). */
export async function reloadSkillContent() {
  const had = game.perks.some((x) => x.class === 'wanderer');
  const [p, sk, ms, an] = await Promise.all([
    fetchRows<Perk>('perks'),
    fetchRows<Skill>('skills'),
    fetchRows<Mastery>('masteries', ['sort']),
    fetchRows<Answer>('answers', ['class', 'sort']),
  ]);
  if (an) game.answers = an;
  if (p) game.perks = p;
  if (sk) game.skills = sk;
  if (ms) game.masteries = ms;
  if (!had && p?.some((x) => x.class === 'wanderer')) toast("A hidden path opens before you: the Wanderer's Path. Look in Skills.");
}

// v0.14.9: a long night of auto-combat is replayed by the server in short steps. The hero is on the
// screen after the first step; the rest runs in the background with a progress line in the top bar.
let replaying = false;
let replayStep: Promise<void> | null = null;
/** Actions waiting to go first: the replay pauses between steps while this is above zero. */
let hold = 0;
/** v0.17.9: after a failed catch-up batch, the replay waits until this time (ms) before going on. */
let replayBackoffUntil = 0;

/** The hero's state as the server last sent it: plain, never written to. `game.me` shows it. */
let held: MyState | null = null;
/**
 * Takes a new state over. Only the differences are written (share.ts), so only what shows them works again. What somebody holds of
 * `game.me` is therefore always the state of now: to compare with an earlier one, keep the values and not the object.
 */
function showMe(s: MyState | null) {
  const me = game.me, was = held;
  if (!s || !me || !was || was.character.id !== s.character.id) {
    held = s;
    game.me = s;
    return;
  }
  const next = held = share(was, s);
  untrack(() => show(me, was, next));
}
/** A piece of the state that came by another way: a turn of a fight, settings that were saved. */
export function patchMe(part: Partial<MyState>) {
  if (held && game.me) showMe({ ...held, ...part });
}

/** v0.35.7: the hidden classes the last look at the tree was for. */
let told = '';
function applyState(s: MyState | null) {
  const prevBattle = game.me?.battle?.id;
  const wasOpen = wandererOpen();
  const before = held;
  showMe(s);
  // v0.16.1: tell the player what ended on its own since the last look.
  if (!replaying) noticeChanges(before, s, {
    zone: (id) => game.zones.find((z) => z.id === id)?.name ?? '',
    resource: (id) => game.resources[id]?.name ?? id,
    skill: (id) => __t(game.skills.find((s) => s.id === id)?.name ?? id),
    hide: (id) => game.monsterTraits[id]?.name ?? id,
    oath: (id) => game.oaths.find((o) => o.id === id)?.name ?? id,
  }, hold > 0);
  // v0.9.3: Wanderer content is hidden by the server until level 25; fetch it once it opens.
  if (!wasOpen && wandererOpen() && !game.perks.some((p) => p.class === 'wanderer' || p.req_start === 'wanderer')) void reloadSkillContent();
  // v0.35.7: what the server knows this hero has found and the tree on this device does not show yet.
  else if (s && game.perks.length && [...(s.character.secrets ?? []), s.character.class].join() !== told) {
    told = [...(s.character.secrets ?? []), s.character.class].join();
    if (HIDDEN_CLASSES.some((h) => (s.character.class === h || s.character.secrets?.includes(h)) && !game.perks.some((p) => p.start_class === h))) void reloadSkillContent();
  }
  if (s?.battle?.ambush && s.battle.id !== prevBattle && !s.catching_up) toast(`Ambush! ${s.battle.monster_name} attacks you.`, 'error');
  if (s) {
    game.fetchedAt = new Date(s.server_time).getTime();
    // Everything that reads the server's clock works again when this moves: a few ms of the way are not worth it.
    const skew = game.fetchedAt - Date.now();
    if (Math.abs(skew - game.clockSkewMs) > 250) game.clockSkewMs = skew;
  }
  // How far behind the hero's story still is, for the progress line.
  const ends = s?.catching_up && s.character.action_ends_at ? new Date(s.character.action_ends_at).getTime() : 0;
  if (s && ends) {
    const behind = Math.max(0, new Date(s.server_time).getTime() - ends);
    game.catchup = { total: Math.max(game.catchup?.total ?? 0, behind), behind };
  } else {
    game.catchup = null;
  }
}

async function loadSkillPoints(chain?: string, pos = 0) {
  const sp = await inChain(supabase.rpc('get_skill_points'), chain, pos);
  if (!sp.error) game.skillPoints = (sp.data ?? null) as SkillPoints | null;
}

async function replay() {
  if (replaying) return;
  if (Date.now() < replayBackoffUntil) return;
  replaying = true;
  try {
    while (game.session && game.me?.catching_up) {
      if (hold > 0) {
        await new Promise((r) => setTimeout(r, 100));
        continue;
      }
      let failed = false;
      replayStep = (async () => {
        const tag = ++asked;
        const { data, error } = await supabase.rpc('sync');
        if (error) failed = true;
        else if (isFresh(tag, data as MyState | null)) applyState(data as MyState | null);
      })();
      await replayStep;
      replayStep = null;
      // A failed step is not shown: the ticker asks again shortly and the replay picks up where it stopped.
      if (failed) {
        // v0.17.9: give a struggling server room before anyone asks again.
        replayBackoffUntil = Date.now() + 10_000;
        break;
      }
      // v0.17.9: a short breather between batches so other players' requests get through.
      // v0.41.6: when many heroes came back at once they are caught up one at a time, and the server says when to ask again.
      await new Promise((r) => setTimeout(r, 400 + (game.me?.catch_wait ?? 0) * (700 + 600 * Math.random())));
    }
  } finally {
    replaying = false;
    replayStep = null;
    game.catchup = null;
  }
  if (game.session && game.me && !game.me.catching_up) void loadSkillPoints();
}

let asking = false;
export async function retryLogin() {
  if (entering || asking) return;
  if (!game.session && kept()) {
    // The Supabase client does not try a failed renewal again for a minute; a new page does. But only when there is a
    // server to talk to: without a connection a reload could end on the browser's own error page.
    asking = game.busy = true;
    const up = await reachable();
    asking = game.busy = false;
    if (up && !game.session) location.reload();
    return;
  }
  game.loadFailed = false;
  await enter();
}

/** Fetches the hero. The server first catches up on travel and auto fights that finished meanwhile.
 *  Returns false when the server call failed (quiet: no error toast, the caller retries). */
export async function refresh(quiet = false, chain?: string, pos = 1): Promise<boolean> {
  // The background replay is already asking the server; wait for its current step instead of asking twice.
  if (replaying && hold === 0) {
    if (replayStep) await replayStep;
    return true;
  }
  // v0.17.9: a catch-up batch just failed; wait out the pause instead of asking again at once.
  if (game.me?.catching_up && Date.now() < replayBackoffUntil) return true;
  // v0.31.1: the state, the skill points and the heartbeat's stamps leave as one request (see net.ts).
  const tag = ++asked;
  const [{ data, error }] = await Promise.all([
    inChain(supabase.rpc('sync'), chain, pos),
    loadSkillPoints(chain, pos + 1),
    askPulse(false, chain ? (b) => inChain(b, chain, pos + 2) : undefined),
  ]);
  if (error) {
    // Part of a chain whose action was refused: nothing changed, nothing to fetch.
    if (error.code === 'TV_SKIP') return false;
    // v0.20.1: a banned hero gets the reason on a screen of its own instead of the game.
    if (errorCode(error)?.startsWith('e_banned')) {
      game.banned = errText(error);
      showMe(null);
      stopRealtime();
      return true;
    }
    if (!quiet) toast(errText(error), 'error');
    return false;
  }
  game.banned = null;
  const s = data as MyState | null;
  // An answer that was overtaken by a newer one is dropped (the newer one is already on screen).
  if (!isFresh(tag, s)) return true;
  applyState(s);
  if (s?.catching_up) void replay();
  return true;
}

async function checkAdmin() {
  const { data, error } = await supabase.rpc('is_admin');
  if (!error) game.isAdmin = data === true;
}

async function loadChat() {
  const { data, error } = await supabase
    .from('chat_messages')
    .select('id, author, kind, body, created_at, character_id')
    .order('id', { ascending: false })
    .limit(80);
  if (!error) game.chat = ((data ?? []) as ChatMessage[]).reverse();
}

async function loadBoss() {
  const { data } = await supabase.from('world_boss').select('*').eq('id', 1).single();
  if (!data) return;
  game.boss = data as WorldBoss;
  await loadBoard(game.boss.generation);
}

async function loadBoard(generation: number) {
  const { data } = await supabase
    .from('boss_damage')
    .select('*')
    .eq('generation', generation)
    .order('damage', { ascending: false })
    .limit(20);
  if (data) game.board = data as BossDamage[];
}

// ---------------------------------------------------------------------------
// Realtime: chat, boss and who is online
// ---------------------------------------------------------------------------

let channels: RealtimeChannel[] = [];
/** The hero's own topic (tv:me:<id>): while it is joined, the server's nudges reach us. */
let myChannel: RealtimeChannel | null = null;

/** v0.20.1: your mute and unseen moderation notices. */
export async function loadChatStatus() {
  const { data, error } = await supabase.rpc('my_chat_status');
  if (!error) game.chatStatus = (data ?? null) as ChatStatus | null;
}

/** Applies a world boss row (from a load or a broadcast). */
function bossNews(next: WorldBoss) {
  const newGen = game.boss && next.generation !== game.boss.generation;
  game.boss = next;
  if (newGen) {
    game.board = [];
    void refresh(); // rewards may have landed in our log
  }
}

function startRealtime() {
  stopRealtime();
  // v0.20.1: Broadcast from the database instead of postgres changes (much lighter on the server).
  const live = listen(
    'tv:world',
    {
      chat: (m) => {
        const msg = m as unknown as ChatMessage;
        if (game.chat.some((x) => x.id === msg.id)) return;
        game.chat = [...game.chat.slice(-149), msg];
      },
      chat_del: (m) => {
        const ids = new Set((m.ids as number[]) ?? []);
        game.chat = game.chat.filter((x) => !ids.has(x.id));
      },
      boss: (m) => bossNews(m as unknown as WorldBoss),
      dmg: (m) => {
        const row = m as unknown as BossDamage;
        if (!game.boss || row.generation !== game.boss.generation) return;
        const others = game.board.filter((b) => b.character_id !== row.character_id);
        game.board = [...others, row].sort((a, b) => b.damage - a.damage).slice(0, 20);
      },
    },
    // Back after a drop: catch up on what was said and hit in between.
    () => void Promise.all([loadChat(), loadBoss()]),
  );
  const me = game.me?.character.id;
  const mine = me
    ? listen(`tv:me:${me}`, {
        // v0.31.1: the server says which part of the screen has news (party, trade, pvp, mail, friends).
        poke: (m) => pokePulse(String(m.k ?? '')),
        sanction: (m) => {
          if (m.kind === 'ban') {
            void refresh();
            return;
          }
          if (m.kind === 'mute') toast(__t('An admin muted you. See the chat for the reason.'), 'error');
          else if (m.kind === 'warn') toast(__t('An admin warned you. See the chat for the reason.'), 'error');
          void loadChatStatus();
        },
      })
    : null;

  channels = [live, ...(mine ? [mine] : [])];
  myChannel = mine;
}

// Who is online: asked with a heartbeat, once a minute at most. v0.39.9: the server knows it by itself (online_now); the open
// list that every browser wrote itself into is gone. Tabs from before still keep one among themselves.
let onlineAt = 0;
async function loadOnline() {
  if (!game.me || Date.now() - onlineAt < 55_000) return;
  onlineAt = Date.now();
  const { data, error } = await supabase.rpc('online_now');
  if (!error && Array.isArray(data)) game.online = data as string[];
}

function stopRealtime() {
  for (const c of channels) unlisten(c);
  channels = [];
  myChannel = null;
  onlineAt = 0;
}

// ---------------------------------------------------------------------------
// Actions. Each one is an RPC; the server checks every rule.
// ---------------------------------------------------------------------------

export async function act<T>(fn: string, args?: Record<string, unknown>, reload = true): Promise<T | null> {
  game.busy = true;
  // v0.14.9: what the player does goes before the background replay of offline fights.
  hold++;
  try {
    if (replayStep) await replayStep;
    if (reload && net.kindOf(fn) === 'act') {
      // v0.31.1: the action and the fresh state it needs afterwards leave together, as one request. The server
      // runs them in this order and skips the state when the action is refused.
      const g = `a${++chainN}`;
      const first = inChain(supabase.rpc(fn, args), g, 0).then((r) => r);
      const fresh = refresh(false, g);
      const { data, error } = await first;
      await fresh.catch(() => false);
      if (error) {
        toast(errText(error), 'error');
        return null;
      }
      return data as T;
    }
    const { data, error } = await supabase.rpc(fn, args);
    if (error) {
      toast(errText(error), 'error');
      return null;
    }
    if (reload) await refresh();
    return data as T;
  } finally {
    hold--;
    game.busy = false;
  }
}

/** Every hero starts classless (v0.3.5); trainers in the class hall hand out classes. */
export async function createHero(name: string) {
  game.authError = null;
  game.busy = true;
  try {
    const { error } = await supabase.rpc('create_character', { p_name: name, p_class: null });
    if (error) { game.authError = errText(error); return; }   // v0.40.3: a taken name is said under the field, not over the title
    if (entering) { await entering; if (game.loadFailed) return; }   // v0.40.7: the world is still on its way; when it does not come, that screen says so
    await refresh();
    // v0.39.8: everything the live connection brings, also the hero's own channel. Only the online list was joined here,
    // so a new hero heard of invites, trades and letters late until the next visit.
    startRealtime();   // v0.40.3: and no "Welcome" on top of the window that now asks for the race
  } finally {
    game.busy = false;
  }
}

function lootName(b: Battle) {
  return b.loot_item ? game.lootNames[b.loot_item] : null;
}

function endFight(b: Battle) {
  game.lastBattle = b;
  const loot = lootName(b);
  if (loot) toast(`Loot: ${loot}`);
}

export async function startFight(monster: string) {
  game.lastBattle = null;
  await act<Battle>('start_fight', { p_monster: monster });
}

/**
 * One action in the current fight. The server answers with the updated battle.
 * v0.22.24: 'tick' acts for nobody: it lets the server play a turn whose time ran out (on instinct).
 */
export async function fightAction(action: FightAction) {
  const prev = held?.battle;
  if (game.busy || !prev) return;
  game.busy = true;
  try {
    // v0.17.7: say how many log lines we have; the answer then carries only the new ones.
    const { data, error } = await supabase.rpc('fight_action', { p_action: action, p_since: logLength(prev), p_battle: prev.id });
    if (error) {
      // The turn is still being played out: nothing is wrong, and nothing changed.
      const early = errorCode(error) === 'e_turn_too_soon', line = lineTrouble(error);
      if (action !== 'tick' && (early || line)) toast(errText(error), 'error');
      if (early) return;
      // v0.39.8: the blow may have landed and only its answer been lost. Look at how things stand; a fight that is over
      // is shown as such (it used to stay on screen for good, with "You are not in a fight" at every blow).
      await refresh(true);
      if (game.me?.battle?.id === prev.id && game.me.battle.status === 'active') {
        if (action !== 'tick' && !line) toast(errText(error), 'error');
      } else if (game.me) {
        const last = (await loadBattles(1, true)).find((b) => b.id === prev.id);
        if (last) endFight(last);
      }
      return;
    }
    // Always glues on: the server cuts at exactly the length we sent, and only for this battle.
    const b = withFullLog(prev, data as Battle) ?? (data as Battle);
    if (b.group_id) void refreshParty();
    if (b.status === 'active') {
      // v0.31.1: a state asked for before this answer is older than the fight we now show.
      stateTouched();
      patchMe({ battle: b });
    } else {
      game.lastBattle = b;
      await refresh();
      endFight(b);
    }
  } finally {
    game.busy = false;
  }
}

/** Called when a timer (travel or auto search) runs out; the server resolves what is due. */
export async function catchUp() {
  if (game.busy || replaying) return;
  game.busy = true;
  try {
    return await refresh();
  } finally {
    game.busy = false;
  }
}

export const travel = (zone: string) => act('travel', { p_zone: zone });
export const journey = (region: string) => act('journey', { p_region: region });
export const cancelTravel = () => act('cancel_travel');
/** v0.6.0: travel a chain of neighbouring lands, one long road after another. */
export const planRoute = (regions: string[]) => act('plan_route', { p_regions: regions });
export const stopRoute = () => act('stop_route');
export const continueRoute = () => act('continue_route');
/** v0.21.5: use a story keepsake (once). */
export const useRelic = (id: string) => act<{ kind: string; amount: number }>('use_relic', { p_relic: id });
/** v0.20.7: the lands of Hearthmoor Isle (the server's on_isle). Only the Harbourmaster's ship leaves them. */
export { ISLE_REGIONS };
/** Whether the hero stands on Hearthmoor Isle. */
export function onIsle(): boolean {
  const loc = game.me?.character.location;
  const z = loc ? game.zones.find((x) => x.id === loc) : undefined;
  return !!z?.region && ISLE_REGIONS.has(z.region);
}
/** v0.21.5: the kingdom whose border writ a leg from one land to the next needs, or null when it is free. */
export function borderDue(from: string | null | undefined, to: string): string | null {
  const me = game.me;
  if (!me) return null;
  const t = game.regions.find((r) => r.id === to);
  const f = from ? game.regions.find((r) => r.id === from) : undefined;
  const side = t?.side;
  if (!side || side === 'ashcross' || side.startsWith('crown_') || side === me.character.side || side === f?.side) return null;   // v0.33.6: player kingdoms ask no writ
  const until = me.border_writs?.[side];
  if (until && new Date(until).getTime() > serverNow()) return null;
  return side;
}
/** v0.17.0: walk a list of places inside the land, one after another (shortest path or a chosen route). */
export const planWalk = (zones: string[]) => act('plan_walk', { p_zones: zones });
export const stopWalk = () => act('stop_walk');

export const setAutoStyle = (monster: string, style: AutoStyle) =>
  act('set_auto_style', { p_monster: monster, p_style: style });
export async function startAuto(monster: string) {
  game.lastBattle = null;
  await act('start_auto', { p_monster: monster });
}
export const stopAuto = () => act('stop_auto');

export async function loadBattles(limit = 15, quiet = false): Promise<Battle[]> {
  // v0.31.1: as a function it can share a request with the sync that precedes it.
  const { data, error } = await supabase.rpc('battles_recent', { p_limit: limit });
  if (error && !quiet) toast(errText(error), 'error');
  return (data ?? []) as Battle[];
}

export const allocate = (stat: StatId, amount = 1) =>
  act('allocate_stat', { p_stat: stat, p_amount: amount });
export const equip = (id: number, slot?: string) => act('equip_item', slot ? { p_inventory_id: id, p_slot: slot } : { p_inventory_id: id });
/** Can this hero use the skill at all (class, subclass)? */
export function skillOpen(sk: Skill): boolean {
  const c = game.me?.character;
  if (!c) return false;
  return sk.scope === 'universal' || ((sk.scope === 'class' || sk.scope === 'echo' || sk.scope === 'page') && sk.class === c.class) ||
    (sk.scope === 'kit' && sk.class === c.class && (!sk.role || sk.role === c.role)) ||
    (sk.scope === 'subclass' && !!sk.subclass && (sk.subclass === c.subclass || sk.subclass === c.subclass2)) ||
    (sk.scope === 'role' && !!c.class && !!sk.role && sk.role === c.role) ||
    (sk.scope === 'classless' && !c.class) ||
    (sk.scope === 'wanderer' && wandererOpen());
}

/** v0.9.3: the hidden Wanderer's Path opens for classless heroes at level 25. */
export const WANDERER_LEVEL = 25;
export function wandererOpen(): boolean {
  const c = game.me?.character;
  return !!c && !c.class && c.level >= WANDERER_LEVEL;
}

/** Skills the hero has equipped and can use, in the order the server uses. */
export function equippedSkills(level = game.me?.character.level ?? 1): Skill[] {
  const me = game.me;
  if (!me) return [];
  const mine = me.my_skills;
  const list = game.skills.filter((s) =>
    mine ? mine[s.id] === true && skillOpen(s) && s.min_level <= level
         : s.class === me.character.class && s.min_level <= level && (s.scope ?? 'class') === 'class');
  // v0.35.0: Echoes stand in front, a clash has to be found quickly.
  const rank = (s: Skill) => (s.scope === 'universal' ? 1 : s.scope === 'echo' ? -1 : 0);
  // v0.18.7: as fights see them, with their Sigils (mana, cooldown and damage type can change).
  return list.sort((a, b) => rank(a) - rank(b) || a.min_level - b.min_level || a.sort - b.sort).map(effSkill);
}

/** v0.35.1: skills in no slot that every hero of the class (or subclass) has: an Artificer's valve, the mixtures of a Flaskmaster. */
export const kitSkills = (level = game.me?.character.level ?? 1): Skill[] =>
  game.skills.filter((s) => s.scope === 'kit' && skillOpen(s) && s.min_level <= level).sort((a, b) => a.sort - b.sort).map(effSkill);

/** v0.27.7: outside a fight an equipped support skill that heals, restores mana or raises a shield can be used. */
export const fieldSkill = (s: Skill) => !(Number(s.mult) > 0) && !s.summon && (Number(s.heal_pct) > 0 || Number(s.mana_pct) > 0 || Number(s.shield_pct) > 0);
/** Seconds until a skill ('item' for the pouch) is ready again outside a fight. */
export function fieldWait(key: string, now = serverNow()): number {
  const at = game.me?.character.field_cd?.[key];
  return at ? Math.max(0, Math.ceil((Date.parse(at) - now) / 1000)) : 0;
}
export interface FieldResult { hp: number; healed: number; mana: number; mana_gain: number; ward_secs?: number; cooldown?: number; name: string }
export const fieldUse = (id: string) => act<FieldResult>('field_use', { p_id: id });
export const fieldCast = (id: string) => act<FieldResult>('field_cast', { p_skill: id });

export const learnSkill = (id: string) => act('learn_skill', { p_skill: id });
/** v0.35.9: the desk of an Unwritten. */
export const writeSkill = (slot: string, w: { a: string; b: string; ink: string | null; name: string }) => act('write_skill', { p_slot: slot, p_a: w.a, p_b: w.b, p_ink: w.ink, p_name: w.name });
export const crossOut = (slot: string) => act('cross_out', { p_slot: slot });
export const deskFill = () => act('desk_fill');
/** What would come of two pages and an ink; `no`: why it cannot be written. */
export async function deskPreview(slot: string, a: string, b: string, ink: string | null): Promise<{ no?: string; row?: Skill } | null> {
  const { data, error } = await supabase.rpc('desk_preview', { p_slot: slot, p_a: a, p_b: b, p_ink: ink });
  return error ? null : (data as { no?: string; row?: Skill } | null);
}
export const equipSkill = (id: string, on: boolean) => act('equip_skill', { p_skill: id, p_equip: on });
/** v0.18.7: the whole list of Sigils in a skill's sockets. */
export const setAnswer = (id: string) => act('set_answer', { p_answer: id });
/** v0.35.2: the oaths an Oathsworn brings into a fight, three at most, in the order in which they are sworn. */
export const setOaths = (ids: string[]) => act('set_oaths', { p_oaths: ids });
/** v0.35.0: put a hide on or take it off (Ravener). */
export const wearHide = (trait: string, on: boolean) => act('hide_wear', { p_trait: trait, p_worn: on });
export const setSkillSigils = (id: string, sigils: string[]) => act('set_skill_sigils', { p_skill: id, p_sigils: sigils });
/** v0.18.7: the skill as your fights see it, with the Sigils in its sockets (v0.34.9: and what the skill trees change on it). */
export function effSkill(s: Skill): Skill {
  const me = game.me;
  if (!me) return s;
  return tuneSkill(applySigils(s, me.skill_sigils?.[s.id] ?? [], me.sigils_owned ?? [], me.character.level), me.tune);
}
export const lockItem = (id: number, locked: boolean) => act('lock_item', { p_inventory_id: id, p_locked: locked });
export async function sellMany(ids: number[]) {
  const r = await act<{ count: number; gold: number }>('sell_items', { p_ids: ids });
  if (r) toast(`Sold ${r.count} item${r.count === 1 ? '' : 's'} for ${r.gold} gold.`);
  return r;
}
/** v0.9.8: which arrows to shoot (null = the strongest usable). */
export const setArrows = (id: string | null) => act('set_arrows', { p_item: id });
/** v0.10.0: burn a known curse out of an item at the Smith. */
export const liftCurse = (id: number) => act('lift_curse', { p_inv: id });
export const unequip = (id: number) => act('unequip_item', { p_inventory_id: id });
/** v0.5.7: buy from a market stall (walk there first). */
export const buyItem = (id: string, count = 1) => act('buy_item', { p_item: id, p_count: count });
// v0.6.2: gathering and crafting
export const gather = (times = 1) => act('gather', { p_times: times });
export const gatherStop = () => act('gather_stop');
/** v0.16.2: with an aim (a rarity above the pattern's own) the job goes through craft_start(). */
export const craft = (recipe: string, times = 1, aim: string | null = null, temper: string | null = null, heart: string | null = null, shape: string | null = null) =>
  shape ? act('craft_start', { p_recipe: recipe, p_times: times, p_aim: aim, p_temper: temper, p_heart: heart, p_shape: shape }) /* v0.38.0 */ : heart ? act('craft_start', { p_recipe: recipe, p_times: times, p_aim: aim, p_temper: temper, p_heart: heart }) /* v0.37.6 */ : temper ? act('craft_start', { p_recipe: recipe, p_times: times, p_aim: aim, p_temper: temper }) /* v0.36.4 */ : aim ? act('craft_start', { p_recipe: recipe, p_times: times, p_aim: aim }) : act('craft', { p_recipe: recipe, p_times: times });
/** v0.36.4: gives a piece you have its temper, or another one, at one of the three gear workshops. */
export const temperItem = (id: number, temper: string, station: string) => act<string>('temper_item', { p_inv: id, p_temper: temper, p_station: station });
/** v0.37.6: sets a heart into a piece you have, at the same workshops. */
export const heartItem = (id: number, heart: string, station: string) => act<string>('heart_item', { p_inv: id, p_heart: heart, p_station: station });
/** v0.37.8: takes a piece one tier up, at the gear workshops (jewelry at the Jewelry Workshop). keep = false leaves its +N behind. */
export const reforgeItem = (id: number, station: string, keep: boolean, from: string) => act<string>('reforge_item', { p_inv: id, p_station: station, p_keep: keep, p_from: from });
export const sellResource = (id: string, qty: number) => act('sell_resource', { p_res: id, p_qty: qty });
/** v0.17.4: one sale for everything picked at the Junk Dealer: bag items, any amount of each material and consumable. */
export async function sellBulk(items: number[], res: Record<string, number>, cons: Record<string, number>) {
  const r = await act<{ items: number; materials: number; consumables: number; gold: number }>('junk_sell_bulk', { p_items: items, p_res: res, p_cons: cons });
  if (r) {
    const parts = [
      r.items ? `${r.items} item${r.items === 1 ? '' : 's'}` : '',
      r.materials ? `${r.materials} material${r.materials === 1 ? '' : 's'}` : '',
      r.consumables ? `${r.consumables} consumable${r.consumables === 1 ? '' : 's'}` : '',
    ].filter(Boolean);
    toast(`Sold ${parts.join(', ')} for ${r.gold.toLocaleString()} gold.`);
  }
  return r;
}
export async function repair(id: number | null = null) {
  const cost = await act<number>('repair_items', id === null ? {} : { p_inventory_id: id });
  if (cost) toast(`Repaired for ${cost} gold.`);
}
/** v0.11.2: "2 × Iron Ingot, 1 × Faint Essence" from a {resource: qty} map. */
export function resText(y: Record<string, number> | undefined | null): string {
  const parts = Object.entries(y ?? {}).map(([k, n]) => `${n} × ${game.resources[k]?.name ?? k}`);
  return parts.length ? parts.join(', ') : 'nothing';
}
/** v0.11.2: take items apart anywhere; the materials go to the Resource Bag. */
export async function dismantle(ids: number[]) {
  const r = await act<{ items: number; got: Record<string, number> }>('dismantle_items', { p_ids: ids });
  if (r && r.items) toast(`Dismantled ${r.items} item${r.items === 1 ? '' : 's'}: ${resText(r.got)}.`);
  return r;
}
export async function sell(id: number) {
  const gold = await act<number>('sell_item', { p_inventory_id: id });
  if (gold) toast(`Sold for ${gold} gold.`);
}

export async function attackBoss(skill?: string) {
  const r = await act<{
    damage: number; crit: boolean; taken: number; killed: boolean;
    skill?: string | null; hits?: number; healed?: number; stunned?: boolean; shielded?: boolean;
  }>('attack_boss', skill ? { p_skill: skill } : undefined);
  if (r) {
    const dmg = r.damage.toLocaleString();
    const how = r.skill ? __t('{0} hits for {1}{2}', [trData(r.skill), dmg, (r.hits ?? 1) > 1 ? __t(' in {0} hits', [r.hits]) : '']) : `You hit for ${dmg}`;
    const back = r.stunned ? 'The king reels and cannot answer.' : r.taken > 0 ? `The king lashes you for ${r.taken}${r.shielded ? __t(' through your shield') : ''}.` : r.shielded ? 'Your shield takes the king\'s answer.' : 'You slip the king\'s answer.';
    toast(
      r.killed
        ? `Final blow! ${how}.`
        : `${how}${r.crit ? ' (critical!)' : ''}.${r.healed ? ` You recover ${r.healed} HP.` : ''} ${back}`,
    );
  }
  return r;
}

export async function sendChat(body: string) {
  const { error } = await supabase.rpc('send_chat', { p_body: body });
  if (error) {
    toast(errText(error), 'error');
    if (errorCode(error)?.startsWith('e_muted')) void loadChatStatus();
    return false;
  }
  return true;
}

// ---------------------------------------------------------------------------
// Parties. The server owns everything; the client polls party_state (faster during a party fight).
// ---------------------------------------------------------------------------

let partyTimer: ReturnType<typeof setTimeout> | undefined;

/** Fetches party, invites and the party fight, and keeps `me.battle` in step with it. */
export async function refreshParty() {
  if (!game.me) return;
  // v0.17.7: name the party fight we show and how many of its log lines we have, so the poll
  // carries only the new lines. If they cannot be glued on, ask once more in full.
  // v0.38.4: and the stamp of what we show: "same" comes back when nothing happened since.
  const old = game.party;
  const had = old?.fight ?? null;
  let { data, error } = await supabase.rpc('party_state', {
    ...(had ? { p_fight: had.id, p_since: logLength(had) } : {}),
    p_stamp: old?.stamp ?? '',
  });
  let p = data as PartyState | null;
  if (p?.same) return;
  const joined = !error && p?.fight ? joinPartyFight(had, p.fight, held?.battle) : undefined;
  const party = !error && p ? joinParty(old?.party, p) : undefined;
  if (p && joined !== null && !(party === null && p.party)) {
    if (joined) p.fight = joined;
    p.party = party ?? null;
  } else if (p) {
    ({ data, error } = await supabase.rpc('party_state'));
    p = data as PartyState | null;
  }
  if (error) return false;      // asked again with the next heartbeat or, in a party fight, in 2 s
  game.party = p;
  const f = p?.fight;
  const mine = game.me?.battle;
  if (!f || !game.me) return;
  if (f.mine && f.mine.status !== 'active') {
    // v0.40.8: I fell or got away. Said once, and it stays on the screen while the others fight on.
    if (mine?.id === f.mine.id && !game.busy) {
      game.lastBattle = f.mine;
      await refresh();
      const loot = lootName(f.mine);
      if (loot) toast(`Loot: ${loot}`);
    } else if (f.status !== 'active' && had?.id === f.id && had.status === 'active') {
      // It is over for them too: whoever lay there has been brought home.
      if (game.lastBattle?.id === f.mine.id) game.lastBattle = f.mine;
      await refresh();
    }
  } else if (f.status === 'active') {
    if (!mine || mine.id !== f.mine?.id) {
      // The leader just pulled us into a fight.
      game.lastBattle = null;
      if (!game.busy) await refresh();
    } else if (f.mine && !game.busy) {
      patchMe({ battle: f.mine });
    }
  } else if (mine && mine.group_id === f.id) {
    game.lastBattle = f.mine;
    await refresh();
  }
}

let offParty: (() => void) | null = null;
/**
 * v0.31.1: the party is fetched when its stamp in the heartbeat changes or the server nudges us (an invite, a
 * member, a fight). Only during a party fight it is still asked every 2 s, as before.
 */
function startPartyPoll() {
  stopPartyPoll();
  const look = async () => {
    clearTimeout(partyTimer);
    partyTimer = undefined;
    const ok = await refreshParty();
    const fighting = game.party?.fight?.status === 'active' || !!game.me?.battle?.group_id;
    const grouped = !!game.party?.party || (game.party?.invites.length ?? 0) > 0;
    // In a party the heartbeat comes every 10 s (a safety net for a lost nudge).
    setHot('party', grouped ? 10 : 0);
    // v0.38.4: a big party looks a little less often, every hero of it is looking.
    const pause = (game.party?.fight?.heroes.length ?? 0) > 8 ? 3000 : 2000;
    if (fighting && offParty && !partyTimer) partyTimer = setTimeout(() => void look(), pause);
    return ok;
  };
  offParty = onPulse('party', look);
}

function stopPartyPoll() {
  clearTimeout(partyTimer);
  partyTimer = undefined;
  offParty?.();
  offParty = null;
  setHot('party', 0);
}

async function partyAct(fn: string, args?: Record<string, unknown>, okText?: string): Promise<boolean> {
  game.busy = true;
  try {
    const { error } = await supabase.rpc(fn, args);
    if (error) {
      toast(errText(error), 'error');
      return false;
    }
    await refresh();
    if (okText) toast(okText);
    return true;
  } finally {
    game.busy = false;
    await refreshParty();
  }
}

export const partyInvite = (name: string) => partyAct('party_invite', { p_name: name }, `Invite sent to ${name}.`);
export const partyAccept = (id: number) => partyAct('party_accept', { p_party: id }, 'You joined the party.');
export const partyDecline = (id: number) => partyAct('party_decline', { p_party: id });
export const partyLeave = () => partyAct('party_leave', {}, 'You left the party.');
export const partyKick = (id: string) => partyAct('party_kick', { p_char: id });
/** v0.16.7 Group Auto-Battle (migration 0114). */
export const groupAutoStart = (monster: string, opts: { rest_at: number; keep_going: boolean }) =>
  partyAct('party_auto_start', { p_monster: monster, p_opts: opts }, 'Group Auto-Battle started.');
export const groupAutoStop = () => partyAct('party_auto_stop', {});
export async function setGroupStyle(style: Record<string, unknown>): Promise<boolean> {
  const { error } = await supabase.rpc('set_group_style', { p_style: style });
  if (error) { toast(errText(error), 'error'); return false; }
  await refreshParty();
  return true;
}
export async function partyFight(monster: string) {
  game.lastBattle = null;
  await partyAct('party_start_fight', { p_monster: monster });
}

export const chooseSubclass = (id: string) => act('choose_subclass', { p_subclass: id });
// v0.13.8: the subclass (level 10) and changing it at the trainer.
export const chooseRole = (id: string) => act('choose_role', { p_role: id });
export async function switchRole(id: string) {
  if ((await act<number>('trainer_switch_role', { p_role: id })) !== null) toast('Subclass changed. Choose a specialization again on the Skills tab.');
}
/** v0.35.8: one fish goes back into the water it came from. */
export async function throwBack(res: string) {
  await act('throw_back', { p_res: res });
}
/** v0.35.7: at the crest of a class that is on no list: the old class stays behind. */
export async function takeCrest(id: string, cls: string, name: string) {
  await act('take_crest', { p_perk: id });
  if (game.me?.character.class === cls) toast(__t('You are {0} now. Nobody has seen it.', [name]));
}
export const learnPerk = (id: string) => act('learn_perk', { p_perk: id });
/** v0.18.6: learn a whole route of nodes in order (the cheapest path to a far node). Stops at the first refusal. */
export async function learnRoute(ids: string[]) {
  game.busy = true;
  hold++;
  try {
    if (replayStep) await replayStep;
    if (net.kindOf('learn_perk') === 'act') {
      // v0.31.1: the whole route is one request (up to 20 nodes at a time); the server stops at the first refusal.
      for (let at = 0; at < ids.length; at += 20) {
        const part = ids.slice(at, at + 20);
        const g = `a${++chainN}`;
        const steps = part.map((id, i) => inChain(supabase.rpc('learn_perk', { p_perk: id }), g, i).then((r) => r));
        const fresh = refresh(false, g, part.length);
        const bad = (await Promise.all(steps)).find((r) => r.error && r.error.code !== 'TV_SKIP');
        await fresh.catch(() => false);
        if (bad?.error) {
          toast(errText(bad.error), 'error');
          await refresh();   // what was learned before the refusal
          break;
        }
      }
      return;
    }
    for (const id of ids) {
      const { error } = await supabase.rpc('learn_perk', { p_perk: id });
      if (error) {
        toast(errText(error), 'error');
        break;
      }
    }
    await refresh();
  } finally {
    hold--;
    game.busy = false;
  }
}
/** v0.18.6: give one node back at your class trainer. */
export const refundPerk = (id: string) => act<number>('refund_perk', { p_perk: id });
export const chooseSecondSpec = (id: string) => act('choose_second_spec', { p_subclass: id });
export async function switchSpec(which: 1 | 2, id: string) {
  if ((await act<number>('trainer_switch_spec', { p_which: which, p_subclass: id })) !== null) toast('Specialization switched. Skills you learned stay yours.');
}
// Resetting the tree (and stats) is done by your class trainer in a city: see city.svelte.ts.

// ---------------------------------------------------------------------------
// Admin tools. The server refuses all of these unless the caller is an admin.
// ---------------------------------------------------------------------------

export async function adminCall<T>(fn: string, args: Record<string, unknown> = {}, okText?: string): Promise<T | null> {
  game.busy = true;
  try {
    const { data, error } = await supabase.rpc(fn, args);
    if (error) {
      toast(errText(error), 'error');
      return null;
    }
    if (okText) toast(okText);
    // An admin acting on their own hero should see the change straight away.
    if (args.p_char && args.p_char === game.me?.character.id) await refresh();
    return (data ?? true) as T;
  } finally {
    game.busy = false;
  }
}

/** v0.9.2: standing (idle) at a Junk Dealer's stall, the only place that buys items and materials. */
export function atJunk(): boolean {
  const c = game.me?.character;
  if (!c || c.action) return false;
  return !!c.city_spot?.endsWith('_junk') && !!game.zones.find((z) => z.id === c.location)?.city;
}

/** v0.37.8: the short data of any piece by its id, also of a reforged one: 'sun_diadem~28' is the Sun-Eaten Diadem at item level 28. v0.38.0: 'shop_slash1_3~sabre' is a Silver Sabre. */
export function briefOf(id: string): ItemTemplate | undefined {
  const [base, level] = id.split('~'), t = game.itemBrief[base], s = shapeIn(id);
  if (t && s) return shaped(t, s);
  return t && level ? { ...t, id, min_level: Number(level) } : t;
}

/** v0.15.4: the whole template of one item (game.itemBrief holds only the columns lists need). Cached. */
const fullItems = new Map<string, Promise<ItemTemplate | null>>();
export function fullItem(id: string): Promise<ItemTemplate | null> {
  let p = fullItems.get(id);
  if (!p) {
    const s = shapeIn(id);
    // v0.38.0: a shape nobody has made yet is not in the table: its numbers come from the pattern
    p = s ? fullItem(id.split('~')[0]).then((b) => (b ? shaped(b, s) : null)) : (async () => {
      const { data, error } = await supabase.from('item_templates').select('*').eq('id', id).maybeSingle();
      if (error || !data) { fullItems.delete(id); return null; }
      return data as ItemTemplate;
    })();
    fullItems.set(id, p);
  }
  return p;
}

/** v0.14.7: open the guide's item database, optionally with a search. */
export function openItemDb(q = '') {
  game.guideAsk = { tab: 'db', q };
  game.guideOpen = true;
}
