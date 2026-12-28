// v0.17.8: log lines and server errors in the player's language (see textcodes.ts).
// v0.19.3: text without a code (and the values inside coded lines) goes through trServer, which knows the
// game's names and the server's own sentences (serverphrases.json).
import { __t, i18n, trServer } from './i18n/index.svelte';
import { ABOUT, ABOUT_BLOW } from './partylines';
import { othersDeed } from './ringtext';
import { CODES, lineText, lineWord } from './textcodes';
import type { BattleLine } from './types';

const tr = (s: string, args: unknown[]) => __t(s, args);
/** What the server counts with a word of its own. */
const counted = (s: string, n: number) => (/^steps?$/.test(s) ? __t.w(n, 'step', 'steps') : /^other members?$/.test(s) ? __t.w(n, 'other member', 'other members') : '');
const td = (s: string, before?: unknown) => (typeof before === 'number' && counted(s, before)) || lineWord(s, i18n.lang, (x) => trServer(x));

/** A fight log line as text. */
export const logLine = (l: BattleLine) => an(l.k ? lineText(l, tr, td) : trServer(l.x));
/** The server puts "A " before every monster: "A Ash Rider" reads "An Ash Rider". */
const an = (s: string) => (i18n.lang === 'en' ? s.replace(/^(Ambush! )?A (?=[AEIO])/, '$1An ') : s);

const fill = (s: string, vals: unknown[]) => s.replace(/\{(\d+)\}/g, (_, i) => String(vals[Number(i)] ?? ''));

/** A value of a line about another hero: their shield and their companion, not yours. */
function theirs(v: unknown, name: string, before: unknown): unknown {
  if (typeof v !== 'string') return v ?? '';
  const soak = /^, your shield absorbs (\d+)$/.exec(v);
  if (soak) return __t(', the shield absorbs {0}', [soak[1]]);
  if (v === ', you resist much of it') return __t(', much of it is resisted');
  if (i18n.lang === 'en') return v.replace(/^[Yy]our /, `${name}'s `);
  return td(v.replace(/^[Yy]our (?=[A-Z])/, ''), before);
}

/** "You shift into a wolf." about another hero: "Orek shifts into a wolf." */
const shes = (x: string, name: string) => x.replace(/^You ([a-z]+)\b/, (_, v: string) => `${name} ${v}${/(s|sh|ch|x|o)$/.test(v) ? 'es' : 's'}`);

/** v0.36.0: a line of a party fight as `me` reads it: your own lines speak to you, the others' tell their hero's name. */
export function partyLine(l: BattleLine, names: Record<string, string>, me: string): string {
  const name = l.n && l.n !== me ? names[l.n] : '';
  if (!l.k && l.y) return !name ? trServer(l.y) : i18n.lang === 'en' ? shes(l.x, name) : `${name}: ${othersDeed(l.y)}`;
  if (!name || !l.k) return logLine(l);
  const own = l.p ?? [];
  const about = ABOUT[l.k];
  if (about) {
    const slots = [...(CODES[l.k]?.text ?? '').matchAll(/\{(\d+)\}/g)].map((m) => Number(m[1]) + 1);
    const n = Math.max(0, ...slots);
    return fill(about, [...Array.from({ length: n }, (_, i) => theirs(own[i], name, own[i - 1])), name]);
  }
  if (l.k === 'l_hit' && typeof own[0] === 'string' && ABOUT_BLOW[own[0]]) {
    return lineText({ ...l, p: [fill(ABOUT_BLOW[own[0]], [name]), ...own.slice(1)] }, tr, td);
  }
  // English: the server has put the name in already.
  if (i18n.lang === 'en') return l.x;
  return lineText({ ...l, p: own.map((v) => (typeof v === 'string' ? v.replace(/^[Yy]our (?=[A-Z])/, '') : v)) }, tr, td);
}

export { errText } from './errtext';
