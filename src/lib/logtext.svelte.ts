// v0.17.8: log lines and server errors in the player's language (see textcodes.ts).
// v0.19.3: text without a code (and the values inside coded lines) goes through trServer, which knows the
// game's names and the server's own sentences (serverphrases.json).
import { __t, trServer } from './i18n/index.svelte';
import { errorText, lineText } from './textcodes';
import type { BattleLine } from './types';

const tr = (s: string, args: unknown[]) => __t(s, args);
const td = (s: string) => trServer(s);

/** A fight log line as text. */
export const logLine = (l: BattleLine) => (l.k ? lineText(l, tr, td) : trServer(l.x));

/** A server error as text (use for every failed RPC). */
export const errText = (e: unknown) => trServer(errorText(e, tr, td));
