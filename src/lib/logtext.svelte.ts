// v0.17.8: log lines and server errors in the player's language (see textcodes.ts).
// v0.19.3: text without a code (and the values inside coded lines) goes through trServer, which knows the
// game's names and the server's own sentences (serverphrases.json).
import { __t, i18n, trServer } from './i18n/index.svelte';
import { ABOUT, ABOUT_BLOW } from './partylines';
import { othersDeed } from './ringtext';
import { CODES, errorText, lineText, lineTrouble } from './textcodes';
import type { BattleLine } from './types';

const tr = (s: string, args: unknown[]) => __t(s, args);
const td = (s: string) => trServer(s);

/** A fight log line as text. */
export const logLine = (l: BattleLine) => an(l.k ? lineText(l, tr, td) : trServer(l.x));
/** The server puts "A " before every monster: "A Ash Rider" reads "An Ash Rider". */
const an = (s: string) => (i18n.lang === 'en' ? s.replace(/^(Ambush! )?A (?=[AEIO])/, '$1An ') : s);

const fill = (s: string, vals: unknown[]) => s.replace(/\{(\d+)\}/g, (_, i) => String(vals[Number(i)] ?? ''));

/** A value of a line about another hero: their shield and their companion, not yours. */
function theirs(v: unknown, name: string): unknown {
  if (typeof v !== 'string') return v ?? '';
  const soak = /^, your shield absorbs (\d+)$/.exec(v);
  if (soak) return __t(', the shield absorbs {0}', [soak[1]]);
  if (v === ', you resist much of it') return __t(', much of it is resisted');
  if (i18n.lang === 'en') return v.replace(/^[Yy]our /, `${name}'s `);
  return trServer(v.replace(/^[Yy]our (?=[A-Z])/, ''));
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
    return fill(about, [...Array.from({ length: n }, (_, i) => theirs(own[i], name)), name]);
  }
  if (l.k === 'l_hit' && typeof own[0] === 'string' && ABOUT_BLOW[own[0]]) {
    return lineText({ ...l, p: [fill(ABOUT_BLOW[own[0]], [name]), ...own.slice(1)] }, tr, td);
  }
  // English: the server has put the name in already.
  if (i18n.lang === 'en') return l.x;
  return lineText({ ...l, p: own.map((v) => (typeof v === 'string' ? v.replace(/^[Yy]our (?=[A-Z])/, '') : v)) }, tr, td);
}

/** A server error as text (use for every failed RPC). */
export const errText = (e: unknown) => {
  switch (lineTrouble(e)) {     // v0.39.8: not "TypeError: Failed to fetch"
    case 'off': return __t('No connection to the server. Try again in a moment.');
    case 'login': return __t('Your login could not be checked. Try again in a moment, or reload the game.');
    case 'many': return __t('Too many requests. Wait a little and try again.');
    case 'busy': return __t('The server is busy. Try again in a moment.');
    default: return trServer(errorText(e, tr, td));
  }
};
