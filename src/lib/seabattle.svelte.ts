// "Battles at Sea": the battle the hero's ship is in (or was in last): asked for when the ship says it is in one, again when somebody else has given an order, and when the clock of a turn runs out.
import { store } from './store';
import { supabase } from './supabase';
import { act, game, refresh, serverNow } from './game.svelte';
import { onPulse } from './pulse';
import { __t, trObj } from './i18n/index.svelte';
import { loadShips, myShip, type Leviathan } from './ships.svelte';
import type { End, Orders, Plan, Post, SeaStand, Skills } from './seabattle';
import type { Parts } from './ships';

export interface SeaBattle {
  id: number; status: 'active' | 'boarding' | 'over'; ship: number; ship_name: string; captain: string; water: number; level: number; /** we attacked */ mine: boolean; /** the mates did it alone */ away: boolean;
  foe: { id: string; sort: 'corsair' | 'beast' | 'ship'; title: string; name: string; limb: string; blurb: string;
    /** only of a ship of players */ captain?: string; captain_id?: string; level?: number; guild?: string | null; hull?: string; build?: string; parts?: Parts; guns?: string | null; /** how many aboard are awake */ awake?: number; /** all of them have spoken */ ready?: boolean };
  /** a battle between two ships of players */ duel?: boolean; crime?: boolean; gank?: boolean;
  st: SeaStand; skill: Skills | null; /** what the mates would do */ mates: Orders | null; armed: boolean; guns: string | null;
  posts: Partial<Record<Post, { id: string; name: string; ready: boolean; awake: boolean }>>; orders: Partial<Orders>; ready: boolean;
  /** the beast that all ships fight at the same time */ leviathan?: Leviathan | null;
  turn_ends_at: string | null; fight: number | null; /** the hero is in the fight on their deck */ fighting: boolean;
  loot: { res?: Record<string, number>; gold?: number; gone?: number; men?: number; xp?: number; sailing?: number; on?: boolean; port?: string | null }; started_at: string; ended_at: string | null;
}

let raw = $state.raw<SeaBattle | null>(null);
const SEEN = 'tv-sea-seen';
let seen = $state(Number(store.get(SEEN) ?? 0));
export const seaFight = {
  get now(): SeaBattle | null { return raw; },
  /** The window has something to show: a battle, or the end of one that nobody has looked at yet. */
  get open(): boolean { return !!raw && (raw.status !== 'over' || raw.id > seen); },
};
export const seaWin = $state({ hidden: false });
/** The end has been looked at. */
export function closeSea() {
  if (!raw) return;
  seen = raw.id;
  store.set(SEEN, String(raw.id));
}
export function resetSea() { raw = null; }

function take(b: SeaBattle | null, fresh = false) {
  const was = raw;
  if (b && was && b.id === was.id && b.status !== 'over' && b.st.turn < was.st.turn) return;   // an older answer that came late
  if (b && b.status !== 'over' && b.id !== was?.id) seaWin.hidden = false;
  // v0.40.5: the end opens by itself, also when the window was put away.
  if (b && b.status === 'over' && was?.id === b.id && was.status !== 'over') seaWin.hidden = false;
  raw = b;
  // The end of a battle from hours ago is only told once, when the hero comes back; what the hero saw end needs no second look at the ship.
  if (b && (was?.id !== b.id || was.status !== b.status) && (was || fresh)) { void loadShips(); void refresh(); }
}
let asking: Promise<void> | null = null;
export function loadSea(): Promise<void> {
  asking ??= (async () => {
    const { data, error } = await supabase.rpc('sea_battle');
    if (!error) take((data ?? null) as SeaBattle | null);
  })().finally(() => (asking = null));
  return asking;
}
export function startSea(): () => void {
  return onPulse('ship', () => { if (game.me && (raw?.status === 'active' || raw?.status === 'boarding' || myShip())) void loadSea(); });
}

export async function attackSea() { take(await act<SeaBattle>('sea_attack'), true); }
export async function robShip(id: number) { take(await act<SeaBattle>('sea_rob', { p_ship: id }), true); }
export async function giveOrders(b: SeaBattle, orders: Partial<Orders>) { take(await act<SeaBattle>('sea_order', { p_turn: b.st.turn, p_orders: orders }) ?? raw); }
export async function takePost(post: Post) { take(await act<SeaBattle>('sea_post', { p_post: post }) ?? raw); }

export const secsLeft = (b: SeaBattle, now = serverNow()) => (b.turn_ends_at ? Math.max(0, Math.ceil((new Date(b.turn_ends_at).getTime() - now) / 1000)) : 0);

export const DIST: string[] = trObj(['Side by side', 'One step away', 'Two steps away', 'Three steps away']);
/** The same in a button. */
export const DIST_S: string[] = trObj(['Side by side', 'One step', 'Two steps', 'Three steps']);
export const PLAN: Record<Exclude<Plan, 'idle'>, { icon: string; says: string; help: string }> = trObj({
  chase: { icon: '⛵', says: 'They set every sail to catch you, and fire from the bow.', help: 'They come one step nearer. Pull away, or be glad about it.' },
  round: { icon: '💣', says: 'They aim their whole side at your hull.', help: 'This hurts. Weave, or brace, or both.' },
  chain: { icon: '⛓', says: 'They load chain shot for your sails.', help: 'Without sails the ship stops answering the helm. Weaving helps.' },
  grape: { icon: '✷', says: 'They load grapeshot for your crew.', help: 'It is only bad from near. Weave, or keep your distance.' },
  boardme: { icon: '⚔', says: 'They get ready to swing over to your deck!', help: 'Let the boarders repel them, or leave: only side by side it works.' },
  patch: { icon: '🪵', says: 'They patch their hull.', help: 'Nothing comes your way. A broadside is what they need now.' },
  flee: { icon: '💨', says: 'They have had enough and turn to run.', help: 'Close in, or throw hooks. If they get far enough, their cargo goes with them.' },
  rise: { icon: '🌊', says: 'It swims closer.', help: 'Nothing comes your way yet. A good moment for the guns.' },
  grab: { icon: '🐙', says: 'It reaches for the ship.', help: 'Two steps away it closes on empty water. If it holds you, chain shot makes it let go.' },
  crush: { icon: '💥', says: 'It squeezes the hull.', help: 'Weaving does not help in its grip. Brace, and shoot chain at what holds you.' },
  wave: { icon: '🌊', says: 'It beats the water into a wall.', help: 'A little of everything. Weaving takes most of it.' },
  ink: { icon: '🖤', says: 'It clouds the sea with ink.', help: 'Your next volley will go wide, so shoot well now.' },
  ram: { icon: '🐚', says: 'It is about to ram you.', help: 'Be two steps away, or weave and brace.' },
  shell: { icon: '🛡', says: 'It pulls everything into its shell.', help: 'The next volley will do half. Patch what you can then.' },
  snap: { icon: '🦷', says: 'It snaps at the people on your deck.', help: 'Let the boarders repel it.' },
  spit: { icon: '💧', says: 'It spits something that eats canvas.', help: 'Weaving helps, and so does a needle afterwards.' },
  bite: { icon: '🦷', says: 'It opens its mouth beside your rail.', help: 'Weaving does not help this close. Brace.' },
  dive: { icon: '⤵', says: 'It dives, and comes up beside you.', help: 'The next volley will hit mostly water. Patch what you can then.' },
  breach: { icon: '🐋', says: 'It is about to leap out of the water.', help: 'Hull and sails both. Weave.' },
  sing: { icon: '🎵', says: 'It begins to sing.', help: 'Next turn half of the deck will stand and listen. Patch now, not then.' },
  maw: { icon: '🌀', says: 'The Maw opens, and the sea begins to run into it.', help: 'Be two steps away when it does. Whoever is nearer goes in and comes out between two teeth, and everybody is drawn one step closer.' },
});
export const END: Record<Exclude<End, 'apart'>, { title: string; text: string; good: boolean | null }> = trObj({
  taken: { title: 'The ship is yours', text: 'Your boarders took the deck. The whole cargo goes into your hold, and a prize crew sails her home to be sold.', good: true },
  struck: { title: 'They strike the flag', text: 'Nobody is left who wants to go on. The whole cargo goes into your hold, and a prize crew sails her home to be sold.', good: true },
  sunk: { title: 'She goes down', text: 'Half of her cargo floats, and your sailors fish it out.', good: true },
  dead: { title: 'The beast is dead', text: 'What it has swallowed over the years floats up around you.', good: true },
  calmed: { title: 'It has had enough', text: 'It sinks into the deep and leaves half of what it carried.', good: true },
  fled: { title: 'You got away', text: 'No loot, and nothing worse either.', good: null },
  gone: { title: 'They got away', text: 'And their cargo with them.', good: null },
  lost: { title: 'You are beaten', text: 'Fishermen tow what is left of the ship to the nearest port. It is never lost, but part of the cargo is.', good: false },
});
/** The same with the Leviathan, which has one body for all the ships that come. */
export const MAW_END: Partial<Record<End, { title: string; text: string; good: boolean | null }>> = trObj({
  dead: { title: 'The Leviathan is dead', text: 'It takes a while until the sea believes it. Then two islands come up, and a lighthouse.', good: true },
  fled: { title: 'You got away from it', text: 'The wounds it has stay. If the ships finish it before it dives, you get a share of it too.', good: null },
  gone: { title: 'It dives', text: 'It closes its mouth and sinks. In six hours it will be hungry again, and whole.', good: null },
  lost: { title: 'You are beaten', text: 'Fishermen tow what is left of the ship to the nearest port. The wounds the Leviathan has stay: if the others finish it, you get a share of it too.', good: false },
});
/** The same between two ships of players: what is in their guns, and how it ended. */
export const DUEL_PLAN: Record<'round' | 'chain' | 'grape' | 'idle', { icon: string; says: string; help: string }> = trObj({
  round: { icon: '💣', says: 'They have round shot in their guns.', help: 'It goes for your hull. Weaving helps, bracing too.' },
  chain: { icon: '⛓', says: 'They have chain shot in their guns.', help: 'It goes for your sails. A ship with torn sails is slower and can neither flee nor follow.' },
  grape: { icon: '✷', says: 'They have grapeshot in their guns.', help: 'It goes for your crew, but only from near.' },
  idle: { icon: '⛵', says: 'They have no guns.', help: 'Only their boarders can hurt you.' },
});
export const DUEL_END: Record<'taken' | 'struck' | 'sunk' | 'fled' | 'gone' | 'apart' | 'lost', { title: string; text: string; good: boolean | null }> = trObj({
  taken: { title: 'Their deck is yours', text: 'Your people take what they find. Fishermen tow the beaten ship away.', good: true },
  struck: { title: 'They strike the flag', text: 'Nobody is left over there who wants to go on. Your people take what they find, and fishermen tow the ship away.', good: true },
  sunk: { title: 'She lies on her side', text: 'Half of what falls overboard is yours. Fishermen tow the beaten ship away.', good: true },
  fled: { title: 'You got away', text: 'No loot, and nothing worse either.', good: null },
  gone: { title: 'They got away', text: 'And their cargo with them.', good: null },
  apart: { title: 'You have lost each other', text: 'It is over, and nobody has won.', good: null },
  lost: { title: 'You are beaten', text: 'Fishermen tow what is left of the ship to the nearest port. For two hours nobody may attack her.', good: false },
});

export const POST: Record<Post, { name: string; icon: string; what: string }> = trObj({
  helm: { name: 'Helm', icon: '☸', what: 'Decides how far apart you are, and how much of what they throw hits the ship. Agility helps here.' },
  guns: { name: 'Guns', icon: '💣', what: 'Three kinds of shot for three things that can break. Dexterity helps here.' },
  deck: { name: 'Deck', icon: '🔨', what: 'Keeps the ship together. Spirit helps here.' },
  board: { name: 'Boarders', icon: '⚔', what: 'Muskets, hooks and the way over to their deck. Strength helps here.' },
});
type Say = { name: string; what: string };
export const ORDER: { helm: Record<string, Say>; guns: Record<string, Say>; deck: Record<string, Say>; board: Record<string, Say> } = trObj({
  helm: {
    side: { name: 'Broadside', what: 'Turns the side to them, so that all guns bear: your volley does almost half as much again. But they hit you a fifth harder too.' },
    dodge: { name: 'Weave', what: 'Guns, waves and rams do only half to you. It does not help when something already holds the ship.' },
    close: { name: 'Close in', what: 'One step nearer.' },
    away: { name: 'Pull away', what: 'One step further. From three steps away you escape, if your sails are better than theirs.' },
  },
  guns: {
    round: { name: 'Round shot', what: 'Breaks the hull. A sunken ship leaves half of its cargo, a dead beast leaves everything.' },
    chain: { name: 'Chain shot', what: 'Tears sails, or the arms of a beast. Without them nobody catches you, runs from you or holds you.' },
    grape: { name: 'Grapeshot', what: 'Takes sailors, or the rage of a beast. A ship without a crew strikes its flag and leaves you all of its cargo. Only from one step away or nearer.' },
  },
  deck: {
    fix: { name: 'Patch the hull', what: 'Planks and tar.' },
    mend: { name: 'Mend the sails', what: 'Needles and canvas. With sails in rags the ship often does not answer the helm.' },
    brace: { name: 'Brace', what: 'Everybody holds on to something: everything they do to you is a third weaker.' },
  },
  board: {
    shoot: { name: 'Muskets', what: 'A few sailors, or a little of the rage of a beast, from one step away or nearer.' },
    repel: { name: 'Repel', what: 'When they swing over, most of them do not come back. Also good against beaks.' },
    hook: { name: 'Hooks', what: 'Pulls the ships together, from one step away or nearer, and holds them there.' },
    board: { name: 'Storm', what: 'Side by side only. All heroes at their posts fight the captain on the enemy deck. The fewer sailors are left, the weaker the captain is. Win, and the ship and the whole cargo are yours.' },
  },
});
/** What an order means when the others are people too. What is not here is the same as against corsairs. */
export const DUEL_ORDER: { helm: Record<string, Say>; guns: Record<string, Say>; deck: Record<string, Say>; board: Record<string, Say> } = trObj({
  helm: {
    side: { name: 'Broadside', what: 'Turns the side to them, so that all guns bear: your volley does almost half as much again. But they hit you a fifth harder too.' },
    dodge: { name: 'Weave', what: 'Their guns do much less to you, and yours do less to them.' },
    close: { name: 'Close in', what: 'One step nearer, and side by side you stay with them. If they pull away at the same time, the faster ship gets its way. Only the guns at the bow fire.' },
    away: { name: 'Pull away', what: 'One step further, and from three steps away you escape. If they come after you, the faster ship gets its way. Only the guns at the stern fire.' },
  },
  guns: {
    round: { name: 'Round shot', what: 'For the hull. What you load now is fired in the next turn, and they can see it.' },
    chain: { name: 'Chain shot', what: 'For the sails. A ship with torn sails is slower and can neither flee nor follow.' },
    grape: { name: 'Grapeshot', what: 'For the crew, from one step away or nearer. A ship without a crew strikes its flag, and you take as much as from a stormed one.' },
  },
  deck: {
    fix: { name: 'Patch the hull', what: 'Planks and tar.' },
    mend: { name: 'Mend the sails', what: 'Needles and canvas. With sails in rags the ship often does not answer the helm.' },
    brace: { name: 'Brace', what: 'Everybody holds on to something: everything they do to you is a third weaker.' },
  },
  board: {
    shoot: { name: 'Muskets', what: 'A few of their sailors, from one step away or nearer.' },
    repel: { name: 'Repel', what: 'Stops everybody who swings over, most of the hooks that fly, and cuts the ropes that hold you.' },
    hook: { name: 'Hooks', what: 'Ties the ships together, from one step away or nearer. Nobody leaves until somebody cuts the ropes.' },
    board: { name: 'Storm', what: 'Side by side only. The heroes of both ships fight on the deck, turn by turn. Win, and the ship is beaten. If nobody over there is awake, the crews settle it among themselves.' },
  },
});
export const WHY_NOT: Record<'near' | 'tied' | 'held' | 'unarmed' | 'far' | 'beast' | 'side', string> = trObj({ near: 'Side by side', tied: 'Tied together', held: 'It holds you', unarmed: 'No guns', far: 'Too far away', beast: 'Not a ship', side: 'Too far away' });

/** How this ship stands against somebody, in words. */
export function chance(worth: number | null | undefined): { text: string; tone: 'good' | 'warn' | 'bad' } | null {
  if (worth == null) return null;
  return worth >= 1.4 ? { text: __t('You are much stronger'), tone: 'good' } : worth >= 1.12 ? { text: __t('You are stronger'), tone: 'good' } : worth >= 0.88 ? { text: __t('About your equal'), tone: 'warn' }
    : worth >= 0.65 ? { text: __t('Stronger than you'), tone: 'bad' } : { text: __t('Much stronger than you'), tone: 'bad' };
}
