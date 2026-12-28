// v0.36.0: the ring's log in the player's language. The server writes these lines as English sentences about the
// fighters by name ("Liss's Moths hits Orek for 210 frost (critical!)."), so the names are masked first, the blow
// lines are taken apart here, and everything else goes through trServer (templates in serverphrases.json).
import { __t, i18n, trServer } from './i18n/index.svelte';

export interface RingLine {
  /** Round, side ('a', 'b' or 'info') and the English sentence. */
  r: number; s: string; x: string;
  /** A line about the class of one fighter: its name, and the sentence as that fighter reads it ("You pour…"). */
  n?: string; y?: string;
}

const MASK = 0xe000; // private use area: one character per fighter, never part of a word
const T = '([\\ue000-\\ue0ff])';
/** A pattern for a whole line; § is a fighter. */
const re = (r: RegExp) => new RegExp('^' + r.source.replace(/§/g, T) + '$');
const HIT = re(/(.+) § for (\d+)( [a-z]+)?((?: \([^()]*\))*)\./);
const SOAK = re(/(.+) §, but the shield soaks all (\d+)\./);
const DODGE = re(/(.+), but § dodges\./);
const OWN = re(/§: (.+)/);
const SKILL = re(/§'s (.+)/);
const DOT = re(/§ takes (\d+)( [a-z]+)? from (.+)\./);
const DOT_ON = re(/§ takes (\d+)( [a-z]+)? every turn for (\d+) turns/);
const RISE = re(/(.+) rise to fight for § for (\d+) turns\./);
const NAME = '\ue0ff'; // stands for a skill's name while its sentence is looked up
const OF = re(/(?:Clash! )?([A-Z].*) of § (?:meets the last skill of|costs nothing|is ready again).+/);
const COMBO = re(/Combo: (.+)! § cashes in (.+?)(?: in a duet with §)? for \+(\d+)% damage\./);
const ITEM = re(/§ (uses|drinks|throws) a (.+?)(?: \((.+)\))?\./);
const DEEDS = re(/§ ((?:drains|recovers|heals|raises|shields|restores|gains|grants|defends)\b.+)\./);
const STEPS = re(/§ (closes in|charges) \((\d+) steps? apart\)\./);
const WINS = /^((?:[\ue000-\ue0ff](?:, )?)+) wins?!(?: (.+))?$/;

const word = (s: string | undefined) => (s ? trServer(s) : '');   // " shadow", with its space
const notes = (s: string | undefined) => (s ? s.replace(/ \([^()]*\)/g, (n) => trServer(n)) : '');

/** Nothing English is left in it (the fighters' names are masked). */
const clean = (s: string) => !/[A-Za-z]{3,}/.test(s);

/** Who strikes and with what: "Liss's Moths (2) hits". */
function lead(s: string): string {
  if (/^.'s Zeal bursts: Purge hits$/.test(s)) return __t("{0}'s Zeal bursts: Purge hits", [s[0]]);
  const whole = trServer(s);
  if (clean(whole)) return whole;
  // The verb is one to four small words at the end ("bites", "calls the hour at"); the rest is a skill or a companion.
  const m = SKILL.exec(s);
  if (m) {
    const w = m[2].split(' ');
    for (let k = 1; k <= 4 && k < w.length && /^[a-z]+$/.test(w[w.length - k]); k++) {
      const [, name, n] = /^(.+?)( \(\d+\))?$/.exec(w.slice(0, -k).join(' '))!;
      if (trServer(name) !== name) return __t("{0}'s {1}{2} hits", [m[1], trServer(name), n ?? '']);
    }
  }
  return whole;
}

/** What a used thing or a skill does to its owner: "recovers 80 HP", "+80 HP", "+10% attack for 3 turns". */
function deed(d: string): string {
  if (d === 'defends') return __t('defends');
  let m = /^\+(\d+) (HP|mana)$/.exec(d);
  if (m) return m[2] === 'HP' ? __t('+{0} HP', [m[1]]) : __t('+{0} mana', [m[1]]);
  if ((m = /^(\+\d+% .+) for (\d+) turns$/.exec(d))) return __t('{0} for {1} turns', [trServer(m[1]), m[2]]);
  return trServer(d);
}
const deeds = (s: string) => s.split(', ').map(deed).join(', ');

function sentence(s: string): string {
  let m = OWN.exec(s);
  if (m) {
    const whole = trServer(s);
    return clean(whole) ? whole : `${m[1]}: ${sentence(m[2])}`;
  }
  if ((m = DEEDS.exec(s))) return `${m[1]} ${deeds(m[2])}.`;
  if ((m = RISE.exec(s))) return __t('{0} rise to fight for {1} for {2} turns', [trServer(m[1]), m[2], m[3]]) + '.';
  // "Mouth of the Hill of Orek is ready again right away.": the skill's own "of" must not end its name.
  if ((m = OF.exec(s))) return trServer(s.replace(`${m[1]} of `, `${NAME} of `)).replace(NAME, trServer(m[1]));
  if ((m = HIT.exec(s))) return __t('{0} {1} for {2}{3}{4}.', [lead(m[1]), m[2], m[3], word(m[4]), notes(m[5])]);
  if ((m = SOAK.exec(s))) return __t('{0} {1}, but the shield soaks all {2}.', [lead(m[1]), m[2], m[3]]);
  if ((m = DODGE.exec(s))) return __t('{0}, but {1} dodges.', [lead(m[1]), m[2]]);
  if ((m = COMBO.exec(s))) {
    const by = m[4] ? ' ' + __t('in a duet with {0}', [m[4]]) : '';
    return __t('Combo: {0}! {1} cashes in {2}{3} for +{4}% damage.', [trServer(m[1]), m[2], trServer(m[3]), by, m[5]]);
  }
  if ((m = DOT.exec(s))) return __t('{0} takes {1}{2} from {3}.', [m[1], m[2], word(m[3]), trServer(m[4])]);
  if ((m = WINS.exec(s))) return __t('{0} win{1}!{2}', [m[1], m[1].length > 1 ? '' : 's', m[2] ? ' ' + sentence(m[2]) : '']);
  if ((m = STEPS.exec(s))) return __t('{0} {1} ({2} {3} apart).', [m[1], m[2] === 'charges' ? __t('charges') : __t('closes in'), m[3], __t.w(Number(m[3]), 'step', 'steps')]);
  if ((m = ITEM.exec(s)) && trServer(m[3]) !== m[3]) return __t('{0} uses {1}.', [m[1], trServer(m[3]) + (m[4] ? ` (${deeds(m[4])})` : '')]);
  const whole = trServer(s);
  if (clean(whole)) return whole;
  // "Orek is stunned and will lose a turn. Orek hits 10% weaker for 2 turns.": the pieces have no full stop of their own
  const bits = s.replace(/\.$/, '').split('. ').map((b) => ((m = DOT_ON.exec(b)) ? __t('{0} takes {1}{2} every turn for {3} turns', [m[1], m[2], word(m[3]), m[4]]) : trServer(b))).join('. ') + (s.endsWith('.') ? '.' : '');
  return bits === s ? whole : bits;
}

/** A line about a class as the others read it: they_say() in the database, theySay in scripts/serverphrases.mjs. */
export const theySay = (t: string) => t.replace(/\b(staggers|follows|past|to|for|at|on|with) you\b/g, '$1 them').replace(/\byourself\b/g, 'themselves')
  .replace(/\b[Yy]our\b/g, 'their').replace(/\b[Yy]ou\b/g, 'they');

/** What a hero did in a party fight, without the name: "You recover 34 HP, a shield of 90 rises around you." */
export function othersDeed(y: string): string {
  const item = /^You (?:use|drink|throw) an? (.+?)(?: \((.+)\))?\.$/.exec(y);
  if (item) return __t('uses {0}.', [trServer(item[1]) + (item[2] ? ` (${deeds(item[2])})` : '')]);
  const s = theySay(y.replace(/\b[Aa] shield of (\d+) rises around you\b/g, 'raises a shield of $1').replace(/\b[Yy]ou recover (\d+) (HP|mana)\b/g, 'recovers $1 $2').replace(/\b[Yy]ou drain (\d+) HP\b/g, 'drains $1 HP').replace(/\b[Yy]ou defend\b/g, 'defends'));
  const whole = trServer(s);
  if (clean(whole)) return whole;
  return s.replace(/\.$/, '').split(/(\. |, )/).map((b, i) => (i % 2 ? b : deed(b))).join('') + (s.endsWith('.') ? '.' : '');
}

/** One thing that was called up "rises"; a pack of them "rise", as the server writes it (names of many end in s, of one in us or ss). */
const oneRises = (t: string) => t.replace(/((?:[^s\W]|us|ss)) rise to fight for /, '$1 rises to fight for ');

/** One line of the ring's log. `names` are the fighters, `me` is the reader's own hero. */
export function ringText(l: RingLine, names: string[], me?: string): string {
  const mine = !!l.y && !!me && l.n === me;
  if (i18n.lang === 'en') return oneRises(mine ? l.y! : l.x);
  const all = [...new Set(names)].filter(Boolean).sort((a, b) => b.length - a.length).slice(0, 250);
  let s = mine ? l.y! : l.x;
  all.forEach((n, i) => { s = s.replace(new RegExp(`(?<![\\p{L}\\p{N}])${n.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}(?![\\p{L}\\p{N}])`, 'gu'), String.fromCharCode(MASK + i)); });
  return sentence(s).replace(/[\ue000-\ue0ff]/g, (c) => all[c.charCodeAt(0) - MASK] ?? c);
}
