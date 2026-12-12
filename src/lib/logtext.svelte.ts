// v0.17.8: log lines and server errors in the player's language (see textcodes.ts).
import { __t, trData } from './i18n/index.svelte';
import { errorText, lineText } from './textcodes';
import type { BattleLine } from './types';

const tr = (s: string, args: unknown[]) => __t(s, args);
const td = (s: string) => trData(s) ?? s;

/** A fight log line as text. */
export const logLine = (l: BattleLine) => lineText(l, tr, td);

/** A server error as text (use for every failed RPC). */
export const errText = (e: unknown) => errorText(e, tr, td);
