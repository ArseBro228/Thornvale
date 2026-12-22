// v0.34.2: the next step of a new hero's story, and the way there.
//
// The beginner's story used to say what to do in words ("walk up to Hearthmoor and find the Watch house"), and the
// player had to find every place on the map alone. This reads the hero's quests, works out the one thing to do
// now, and leads the hero there: road, path and street, one after another, with one button. NextStep.svelte shows it.
import { allocate, craft, equip, game, gather, liveHp, planRoute, planWalk, startFight, ISLE_REGIONS, toast } from './game.svelte';
import { acceptQuest, city, claimQuest, dialogue, myQuests, questGiver, questGoal, story, upgradeItem, walkSeconds, walkTo, type Quest } from './city.svelte';
import { shortestPath } from './areas';
import { STORY } from './storyline';
import { TOWNSFOLK, type Townsperson } from './townsfolk.svelte';
import { CLASSES, STAT_NAMES, missingReqs, mountMul, mountRoadMul, type ClassId, type InventoryEntry, type Monster } from './types';
import { sideOf } from './sides.svelte';
import { mail } from './mail.svelte';
import { trData, __t } from './i18n/index.svelte';

/** A place to stand: a zone, and inside a city one of its buildings. */
export interface Target {
  zone: string;
  spot?: string;
  /** What happens on arrival. */
  talk?: { who: string; quest?: string };
}
export interface StepAct { label: string; run: () => void; disabled?: boolean; /** It starts a fight: the card looks after wounds first. */ fight?: boolean; /** It only opens this tab: there, the card says what to do instead. */ tab?: string }
export interface Step {
  key: string;
  icon: string;
  title: string;
  text: string;
  target?: Target;
  /** What to press once you are there (or anywhere, when there is no target). */
  act?: StepAct;
  /** Another way to do the same. */
  alts?: StepAct[];
  progress?: { n: number; of: number };
}

const zoneOf = (id: string | null | undefined) => game.zones.find((z) => z.id === id);
const spotOf = (id: string | undefined) => (id ? city.spots.find((s) => s.id === id) : undefined);
/** The hero's own row first: it changes together with the action, while the town's copy may come a moment later. */
const mySpot = () => game.me?.character.city_spot ?? city.town?.spot ?? null;

export function placeName(t: Target): string {
  const s = spotOf(t.spot);
  return s ? trData(s.name) : trData(zoneOf(t.zone)?.name ?? '');
}

/** Standing there and not on the move. */
export function atTarget(t: Target): boolean {
  const c = game.me?.character;
  if (!c || c.location !== t.zone || c.action === 'travel' || c.action === 'walk') return false;
  return !t.spot || mySpot() === t.spot;
}

/** The lands between here and there, by road time. The isle's ships are the Harbourmaster's, never a road. */
function roadsTo(from: string, to: string): { lands: string[]; total: number } | null {
  const roads = game.roads.filter((r) => !(r.kind === 'ship' && (ISLE_REGIONS.has(r.a) || ISLE_REGIONS.has(r.b))));
  const p = shortestPath(from, to, roads, (id) => !!game.regions.find((r) => r.id === id && r.open && r.entry));
  return p && { lands: p.zones, total: p.total };
}
const inLand = (land: string | undefined) => (id: string) => zoneOf(id)?.region === land;

/** Seconds from here to there, about; null when no way is known. */
export function secondsTo(t: Target): number | null {
  const me = game.me;
  const from = zoneOf(me?.character.location), to = zoneOf(t.zone);
  if (!me || !from || !to) return null;
  const quick = 1 - (me.perk_effects?.hunt_speed ?? 0);
  let secs = 0, at: string = from.id;
  if (from.region !== to.region) {
    const way = roadsTo(from.region ?? '', to.region ?? '');
    if (!way) return null;
    secs += way.total * quick * mountRoadMul(me.mount);
    at = game.regions.find((r) => r.id === to.region)?.entry ?? to.id;
  }
  if (at !== to.id) {
    const p = shortestPath(at, to.id, game.paths, inLand(to.region ?? undefined));
    if (!p) return null;
    secs += p.total * quick * mountMul(me.mount);
  }
  const goal = spotOf(t.spot);
  if (goal) secs += from.id === to.id ? walkSeconds(spotOf(mySpot() ?? undefined), goal) : 5;
  return Math.round(secs);
}

// ---- the way there ------------------------------------------------------------------------------
export const trail = $state<{ to: Target | null }>({ to: null });
/** What the hero was doing when the trail last sent them on, so one leg is never asked for twice. */
let asked = '';

export function goTo(t: Target) {
  asked = '';
  game.lastBattle = null;
  trail.to = { ...t };
}
export function leaveTrail() {
  trail.to = null;
}

function arrive(t: Target) {
  trail.to = null;
  if (t.talk) { dialogue.quest = t.talk.quest ?? null; dialogue.with = t.talk.who; }
  else game.wantTab = 'adventure';
}

/**
 * Takes the next leg when the hero stands still. Called from an effect in App.svelte whenever the hero's place
 * or action changes; a fight on the way (an ambush) simply holds the trail until it is over.
 */
export async function followTrail() {
  const t = trail.to, me = game.me;
  if (!t || !me || game.busy) return;
  const c = me.character;
  if (atTarget(t)) { arrive(t); return; }
  if (c.auto_monster) { trail.to = null; toast(__t('Stop Auto-Battle first'), 'error'); return; }
  if (c.action || me.battle || game.lastBattle) return;
  if (liveHp() < 1) { trail.to = null; return; }
  const from = zoneOf(c.location), to = zoneOf(t.zone);
  if (!from || !to) { trail.to = null; return; }
  const here = `${c.location}|${mySpot() ?? ''}|${c.action_started_at ?? ''}`;
  if (asked === here) { trail.to = null; return; } // the server refused that leg: the toast says why
  asked = here;
  if (from.region !== to.region) {
    const way = roadsTo(from.region ?? '', to.region ?? '');
    if (!way?.lands.length) { trail.to = null; return; }
    await planRoute(way.lands);
  } else if (from.id !== to.id) {
    const p = shortestPath(from.id, to.id, game.paths, inLand(to.region ?? undefined));
    if (!p?.zones.length) { trail.to = null; return; }
    await planWalk(p.zones);
  } else {
    const s = spotOf(t.spot);
    if (!s) { trail.to = null; return; }
    await walkTo(s);
  }
  if (trail.to && !game.me?.character.action && !game.me?.battle && !atTarget(t)) trail.to = null;
}

// ---- what to do next ----------------------------------------------------------------------------
/** Townsfolk this hero has talked to while "Faces of Hearthmoor" runs, so the card can name somebody new. */
const metKey = () => `tv-met-${game.me?.character.id ?? ''}`;
export const met = $state<{ ids: string[] }>({ ids: [] });
export function loadMet() {
  try { met.ids = JSON.parse(localStorage.getItem(metKey()) ?? '[]'); } catch { met.ids = []; }
}
export function noteMet(id: string) {
  if (met.ids.includes(id) || !myQuests().some((q) => q.kind === 'do' && q.target === 'talk' && q.status === 'active')) return;
  met.ids = [...met.ids, id];
  try { localStorage.setItem(metKey(), JSON.stringify(met.ids)); } catch { /* private mode */ }
}

const folk = (npc: string): Townsperson | undefined => TOWNSFOLK.find((p) => (p.gives ?? []).includes(npc));
const cityWith = (spot: string) => city.spots.find((s) => s.id === spot)?.city ?? 'hearthmoor';

/** Where the giver of a quest stands. */
export function giverTarget(q: { id: string; npc: string }): Target | undefined {
  const p = folk(q.npc);
  if (p?.zone) return { zone: p.zone, talk: { who: p.id, quest: q.id } };
  if (p?.spot) return { zone: cityWith(p.spot), spot: p.spot, talk: { who: p.id, quest: q.id } };
  // Class trainers and the stewards: they have a building with their quests in it, not a conversation.
  const home = q.npc === 'steward' ? sideOf(game.me?.character.side)?.capital?.toLowerCase() : 'hearthmoor';
  const s = city.spots.find((x) => x.npc === q.npc && x.city === home);
  return s && { zone: s.city, spot: s.id };
}

const huntable = (m: Monster) => {
  const z = zoneOf(m.zone_id);
  return m.kind === 'normal' && !!z && !z.dungeon && !z.gather && !z.settlement;
};
/** How long a monster takes to bring down, about: a shell eats most of the first blow, a phasing one slips away, a coward flees. */
const effort = (m: Monster) => m.hp * m.atk * (m.traits?.includes('shell') ? 2 : 1) * (m.traits?.includes('phasing') ? 1.4 : 1) * (m.traits?.includes('coward') ? 3 : 1);
/** The best monster for a hero of this level out of a list: of the highest level that is not above them, the easiest. */
function fair(list: Monster[]): Monster | undefined {
  const lvl = game.me?.character.level ?? 1;
  const by = [...list].sort((a, b) => a.level - b.level || effort(b) - effort(a));
  const top = by.filter((m) => m.level <= lvl).at(-1);
  return top ?? by.filter((m) => m.level === by[0].level).at(-1);
}

function fightAct(m: Monster | undefined): StepAct | undefined {
  if (!m) return undefined;
  const me = game.me!;
  return {
    label: m.kind === 'boss' ? __t('⚔ Challenge {0}', [m.name]) : __t('⚔ Fight: {0}', [m.name]),
    disabled: game.busy || !!me.character.action || !!me.character.auto_monster || liveHp() < 1,
    run: () => { game.wantTab = 'adventure'; void startFight(m.id); },
    fight: true,
  };
}

/** A good place to grow: where a fair fight is, nearest first. */
function growStep(key: string, title: string, text: string): Step {
  const c = game.me!.character;
  const mine = zoneOf(c.location);
  const isle = !!mine?.region && ISLE_REGIONS.has(mine.region);
  const near = game.monsters.filter((m) => {
    if (!huntable(m)) return false;
    const r = zoneOf(m.zone_id)?.region;
    return isle ? ISLE_REGIONS.has(r ?? '') : r === mine?.region;
  });
  const best = fair(near);
  // A fair fight right here beats a walk to one that is a level better.
  const here = fair(near.filter((m) => m.zone_id === c.location));
  const pick = here && best && here.level >= best.level - 1 && here.level <= c.level + 1 ? here : best;
  return { key, icon: '⭐', title, text, target: pick && { zone: pick.zone_id }, act: fightAct(pick) };
}

const openTab = (tab: string): (() => void) => () => { game.wantTab = tab; };

const GLADE = 'g_herbs_hearthmoor_vale';
const standing = () => { const me = game.me!; return game.busy || !!me.character.action || !!me.character.auto_monster || !!me.battle; };
const gatherAct = (): StepAct => ({ label: __t('🌿 Gather'), disabled: standing() || liveHp() < 1, run: () => { void gather(); } });

/** Herbs, with the sickle the story gives: bare hands find something on one try in ten, the sickle on every second. */
function gatherStep(base: Omit<Step, 'text'>): Step {
  const sickles = game.me!.inventory.filter((e) => e.item.tool_kind === 'sickle');
  if (sickles.length && !sickles.some((e) => e.equipped))
    return { ...base, text: __t('You have a sickle in your bag. With it you find herbs five times as often as with bare hands.'),
      act: { label: __t('🛠 Equip: {0}', [sickles[0].name]), disabled: game.busy, run: () => { void equip(sickles[0].id); } } };
  return { ...base, target: { zone: GLADE }, act: gatherAct(),
    text: sickles.length ? __t('The herb glade is safe ground. Each try takes about half a minute; found or not, it counts.')
      : __t('The herb glade is safe ground. Each try takes about half a minute; found or not, it counts. With a Copper Sickle from the Toolmaker you find far more.') };
}

/** Something this hero can pay for right now: bandages first, then the simplest work. */
function craftStep(base: Omit<Step, 'text'>): Step {
  const me = game.me!, have = me.resources ?? {};
  // A full pouch takes no more of a brew.
  const fits = (r: { out_kind: string; out_id: string; out_qty: number }) => r.out_kind !== 'consumable' || (city.state?.pouch?.[r.out_id] ?? 0) + r.out_qty <= (city.state?.pouch_max ?? 0);
  const can = game.recipes
    .filter((r) => fits(r) && r.tier <= 1 && (r.prof_level ?? 0) === 0 && r.gold <= me.character.gold && r.kind !== 'gear' && Object.entries(r.inputs).every(([k, n]) => (have[k] ?? 0) >= n))
    .sort((a, b) => Number(b.out_id === 'bandage') - Number(a.out_id === 'bandage') || Number(b.kind === 'medicine') - Number(a.kind === 'medicine') || a.gold - b.gold)[0];
  const spot = can && city.spots.find((s) => s.city === 'hearthmoor' && s.station === (can.station ?? 'general'));
  if (!can || !spot) return { ...base, target: { zone: GLADE }, act: gatherAct(), text: __t('Two herbs make five bandages. Gather in the herb glade until you have them.') };
  return { ...base, target: { zone: 'hearthmoor', spot: spot.id }, text: __t('You have what it takes to make this: {0}. The bench does the work; you may walk away once it is done.', [trData(can.name)]),
    act: { label: __t('🔨 Make: {0}', [trData(can.name)]), disabled: standing(), run: () => { void craft(can.id); } } };
}

/** How to do an active quest. */
const writeLetter = () => { mail.social = 'mail'; mail.write = true; game.wantTab = 'friends'; };

function doing(q: Quest): Step {
  const base = { key: `do:${q.id}`, icon: STORY[q.id]?.icon ?? '🎯', title: questGoal(q), progress: q.need > 1 ? { n: q.progress, of: q.need } : undefined };
  if (q.kind !== 'do') {
    const list =
      q.kind === 'kill' ? game.monsters.filter((m) => m.id === q.target)
      : q.kind === 'zone' ? game.monsters.filter((m) => m.zone_id === q.target && m.kind === 'normal')
      : game.monsters.filter((m) => huntable(m) && zoneOf(m.zone_id)?.region === q.target);
    const m = fair(list);
    const lvl = game.me!.character.level;
    const text = m && m.level > lvl + 1
      ? __t('It is level {0} and you are level {1}: put on your best gear, take bandages, and call for help in the fight if it goes badly.', [m.level, lvl])
      : __t('Attack each turn. When the monster gathers itself for a heavy blow, press Defend.');
    return { ...base, text, target: m && { zone: m.zone_id }, act: fightAct(m) };
  }
  const at = (spot: string, text: string, act?: StepAct, alts?: StepAct[]): Step => ({ ...base, text, target: { zone: cityWith(spot), spot }, act, alts });
  switch (q.target) {
    case 'equip':
      return { ...base, text: __t('On the Hero page, tap the empty Chest slot (or a piece in your bag, below) and press Equip.'), act: { tab: 'hero', label: __t('Open the Hero page'), run: () => { game.heroView = 'gear'; game.wantTab = 'hero'; } } };
    case 'talk': {
      const c = game.me!.character;
      const list = TOWNSFOLK.filter((p) => p.spot && cityWith(p.spot) === 'hearthmoor' && !met.ids.includes(p.id));
      const p = list.find((x) => x.spot === mySpot() && c.location === 'hearthmoor') ?? list[0];
      if (!p) return { ...base, text: __t('Open the People tab of any place in town.'), target: { zone: 'hearthmoor' } };
      return { ...base, text: __t('{0} is one of them. The People tab of every place lists who stands there.', [p.name]), target: { zone: 'hearthmoor', spot: p.spot, talk: { who: p.id } },
        act: { label: __t('💬 Talk to {0}', [p.name]), run: () => { dialogue.quest = null; dialogue.with = p.id; } } };
    }
    case 'sell': return at('hm_junk', __t('Something you no longer need: your old weapon, for example. Press its price in the list below.'));
    case 'buy': return at('hm_apothecary', __t('Bandages heal you in a fight, so they are a good first buy: press Buy in the list below. Any other shop counts too.'));
    case 'gather': case 'gather_herbs': return gatherStep(base);
    case 'craft': return craftStep(base);
    case 'level': return growStep(base.key, base.title, __t('Every win gives experience. So does every quest: people with a ❗ have work for you.'));
    case 'class': {
      const init = city.town?.initiations ?? [];
      const ready = init.find((i) => i.status === 'ready');
      const active = init.find((i) => i.status === 'active');
      if (ready) {
        const cls = CLASSES[ready.npc as ClassId]?.name ?? '';
        return { ...base, icon: '🏛', title: __t('Join your class: {0}', [cls]), text: __t('You have proved yourself. Your trainer hands you the weapon and the first skill of the class.'),
          target: { zone: 'hearthmoor', spot: `hm_${ready.npc}` }, act: { label: __t('🏛 Join: {0}', [cls]), disabled: game.busy, run: () => { void claimQuest(ready.id); } } };
      }
      if (active) return { ...doing({ ...active, repeatable: false } as unknown as Quest), key: `init:${active.id}`, icon: '🏛', progress: { n: active.progress, of: active.need } };
      // Standing before a trainer: take that one's initiation, or look at the others again.
      const here = game.me!.character.location === 'hearthmoor' ? init.find((i) => i.npc === spotOf(mySpot() ?? undefined)?.npc) : undefined;
      const compare: StepAct = { label: __t('🎭 Compare the eight classes'), run: () => { story.classes = true; } };
      if (here) return { ...base, text: __t('Take this initiation (a few easy fights in Mossy Hollow) and you join the class. Or look at the others first.'),
        act: { label: __t('🏛 Take: {0}', [here.title]), disabled: game.busy, run: () => { void acceptQuest(here.id); } }, alts: [compare] };
      return { ...base, text: __t('This decides how you fight. Look at all eight, pick one, and its trainer gives you a few easy fights to prove yourself.'), act: compare };
    }
    case 'envoy': {
      // The Smith can be asked twice, so a hero who knows nobody yet can do both errands here.
      const costs = city.state?.upgrades ?? {}, gold = game.me!.character.gold;
      const own = game.me!.inventory.filter((e) => e.equipped && costs[String(e.id)] && costs[String(e.id)].cost <= gold);
      const pick = own.sort((a, b) => Number(b.item.slot === 'weapon') - Number(a.item.slot === 'weapon') || costs[String(a.id)].cost - costs[String(b.id)].cost)[0];
      return { ...at('hm_smithy', pick
          ? __t('The Smith makes a piece stronger for gold, and each time counts as an errand. A letter, a companion from the tavern or a friendly duel count too.')
          : __t('Any two of four: upgrade an item here, send a letter, hire a companion at the tavern, or fight a friendly duel.')),
        act: pick && { label: __t('⬆ Upgrade: {0} ({1} gold)', [pick.name, costs[String(pick.id)].cost]), disabled: game.busy, run: () => { void upgradeItem(pick.id); } },
        alts: [
          { label: __t('✉ Write a letter'), run: writeLetter },
          { label: __t('🍺 To the tavern'), run: () => goTo({ zone: 'hearthmoor', spot: 'hm_tavern' }) },
        ] };
    }
    case 'mail': return { ...base, text: __t('A letter to any hero counts, also one to a friend from the isle.'), act: { tab: 'friends', label: __t('✉ Write a letter'), run: writeLetter } };
    case 'side': return { ...at('hm_harbour', __t('Compare the six kingdoms and the free city, then board. The ship sails at once and there is no way back.'), { label: __t('⚓ Choose a banner'), run: () => { story.board = true; } }) };
    default: {
      const tip = STORY[q.id]?.tip;
      return { ...base, text: tip ?? '', act: { tab: 'quests', label: __t('Open the quest log'), run: openTab('quests') } };
    }
  }
}

/** The way of any quest in the log: a place where it can be done, when there is one. */
export const stepFor = (q: Quest): Step | null => (game.me && q.status === 'active' ? doing(q) : null);

function handIn(q: Quest): Step {
  const p = folk(q.npc);
  const t = giverTarget(q);
  return {
    key: `in:${q.id}`, icon: '✔', title: __t('Hand in: {0}', [q.title]), text: __t('{0} is waiting for you at {1}.', [questGiver(q.npc), t ? placeName(t) : '']), target: t,
    act: p ? { label: __t('💬 Talk to {0}', [p.name]), run: () => { dialogue.quest = q.id; dialogue.with = p.id; } }
      : { label: __t('✔ Hand in'), disabled: game.busy, run: () => { void claimQuest(q.id); } },
  };
}
function take(q: Quest): Step {
  const s = handIn(q);
  return { ...s, ...(folk(q.npc) ? {} : { act: { label: __t('❗ Accept'), disabled: game.busy, run: () => { void acceptQuest(q.id); } } }), key: `new:${q.id}`, icon: '❗', title: __t('New quest: {0}', [q.title]), text: __t('{0} has the next part of the story, at {1}.', [questGiver(q.npc), s.target ? placeName(s.target) : '']) };
}

/** Errands worth a detour while the story waits for a level: one hero alone can do each of them. */
const DETOURS = ['story_points', 'story_auto', 'story_salvage', 'story_flotsam', 'story_fish', 'story_cook', 'story_wild'];

/** The level up to which the card also looks after the hero's points and clothes. */
const PREP_LEVEL = 10;
const WEAR = ['head', 'shoulders', 'chest', 'hands', 'legs', 'feet', 'necklace', 'ring', 'artifact', 'belt', 'backpack'];
/** "Later" on a card about points or gear: quiet until the next level. */
const later = $state({ at: '' });

/** Finds in the bag for places where the hero wears nothing: one piece for each, the best of them. */
function spareGear(): InventoryEntry[] {
  const me = game.me!, c = me.character;
  const worn = new Set(me.inventory.filter((e) => e.equipped).map((e) => e.item.slot));
  const best = new Map<string, InventoryEntry>();
  const worth = (e: InventoryEntry) => e.item.min_level * 100 + e.value;
  for (const e of me.inventory) {
    const s = e.item.slot;
    if (e.equipped || !WEAR.includes(s) || worn.has(s) || e.curse || e.item.min_level > c.level || missingReqs(e.item, me.stats, me.profs).length) continue;
    const b = best.get(s);
    if (!b || worth(e) > worth(b)) best.set(s, e);
  }
  return [...best.values()];
}

/**
 * Points not spent and finds not worn are the whole difference between a hopeless fight and a fair one: with neither,
 * no class beats the first story boss, and nothing in the story ever said so.
 */
function getReady(s: Step | null): Step | null {
  const c = game.me!.character;
  if (c.level > PREP_LEVEL || c.action || c.auto_monster || trail.to || later.at === `${c.id}:${c.level}`) return null;
  const alts: StepAct[] = [{ label: s ? __t('Later: {0}', [s.title]) : __t('Later'), run: () => { later.at = `${c.id}:${c.level}`; } }];
  if (c.class && c.stat_points >= 5) {
    const main = CLASSES[c.class].primary, a = Math.ceil(c.stat_points / 2), b = c.stat_points - a;
    return {
      key: 'points', icon: '⬆', title: __t('Spend your {0} attribute points', [c.stat_points]),
      text: __t('They make you far stronger, and every level brings five more. {0} is what your class strikes with; Vitality is your health. Half and half is a good start.', [STAT_NAMES[main]]),
      act: { label: __t('⬆ +{0} {1}, +{2} Vitality', [a, STAT_NAMES[main], b]), disabled: game.busy, run: () => { void (async () => { await allocate(main, a); await allocate('vit', b); })(); } },
      alts: [{ label: __t('Choose myself'), run: () => { game.heroView = 'stats'; game.wantTab = 'hero'; } }, ...alts],
    };
  }
  const gear = spareGear();
  if (gear.length)
    return {
      key: 'gear', icon: '🎽', title: __t('Put on what you found'),
      text: __t('In your bag, for places where you wear nothing yet: {0}.', [gear.map((e) => e.name).join(', ')]),
      act: { label: gear.length === 1 ? __t('🎽 Put it on') : __t('🎽 Put all {0} on', [gear.length]), disabled: game.busy, run: () => { void (async () => { for (const e of gear) await equip(e.id); })(); } },
      alts: [{ label: __t('Show my bag'), run: () => { game.heroView = 'gear'; game.wantTab = 'hero'; } }, ...alts],
    };
  return null;
}

/** What to do now: first the hero's own points and gear, then the story. */
export function nextStep(): Step | null {
  const s = storyStep();
  return game.me && !game.me.battle && (s || !game.me.character.side) ? getReady(s) ?? s : s;
}

function storyStep(): Step | null {
  const me = game.me, st = city.state;
  if (!me || !st || !me.character.race || !city.spots.length) return null;
  const c = me.character;
  const line = (id: string) => (c.side ? id.startsWith(`first_${c.side}_`) : !!STORY[id]?.main);
  const qs = st.quests.filter((q) => line(q.id));
  const of = (s: string | null) => qs.filter((q) => q.status === s).sort((a, b) => order(a.id) - order(b.id))[0];
  const ready = of('ready');
  if (ready) return handIn(ready);
  const active = of('active');
  if (active) return doing(active);
  const offer = of(null);
  if (!offer) {
    // In a kingdom with nothing left to take yet: the steward has more work later, and the lands further out are for level 10.
    if (!c.side || c.level >= PREP_LEVEL) return null;
    const g = growStep('grow:10', __t('Reach level {0}', [PREP_LEVEL]), __t('The lands further out begin around level {0}. Hunt close to home until then: the steward has more work for you as you grow.', [PREP_LEVEL]));
    return g.target ? g : null;
  }
  if (offer.min_level <= c.level) {
    if (myQuests().length >= (st.quest_max_active ?? 6))
      return { key: 'full', icon: '📜', title: __t('Your quest log is full'), text: __t('Hand in or abandon a quest to go on with the story.'), act: { tab: 'quests', label: __t('Open the quest log'), run: openTab('quests') } };
    return take(offer);
  }
  const grow = growStep(`grow:${offer.min_level}`, __t('Reach level {0}', [offer.min_level]), __t('The story goes on at level {0}. Win fights, or help somebody with an errand.', [offer.min_level]));
  const errand = DETOURS.map((id) => st.quests.find((q) => q.id === id && q.status !== 'claimed' && (q.status || q.min_level <= c.level))).find(Boolean);
  if (errand && !c.side) {
    const t = giverTarget(errand);
    const tip = STORY[errand.id];
    if (t) grow.alts = [...(grow.alts ?? []), { label: errand.status === 'active' ? __t('📜 Errand: {0}', [tip.learn]) : __t('❗ Errand: {0}', [tip.learn]), run: () => (errand.status === 'active' ? openTab('quests')() : goTo(t)) }];
  }
  return grow;
}
const ORDER = Object.keys(STORY);
const order = (id: string) => { const i = ORDER.indexOf(id); return i < 0 ? 999 : i; };

/** The step worth showing on the result of a fight: not "fight the same thing again", which has its own button. */
export function stepAfterFight(): Step | null {
  const s = nextStep();
  if (s && trail.to) return s;
  if (!s || (!s.target && !s.act)) return null;
  return s.target && atTarget(s.target) && !s.target.talk ? null : s;
}

/** Points a new hero has not spent yet: easy to miss, and the difference between a hard fight and an easy one. */
export function unspent(): StepAct[] {
  const me = game.me;
  if (!me) return [];
  const c = me.character, list: StepAct[] = [];
  if (c.stat_points > 0) list.push({ label: __t('⬆ Attribute points: {0}', [c.stat_points]), run: () => { game.heroView = 'stats'; game.wantTab = 'hero'; } });
  if (c.class && me.perk_points > 0) list.push({ label: __t('✦ Skill tree points: {0}', [me.perk_points]), run: openTab('perks') });
  return list;
}
