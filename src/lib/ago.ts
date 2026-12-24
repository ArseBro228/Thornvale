import { serverNow } from './game.svelte';
import { __t, fmtDur } from './i18n/index.svelte';

/** "5 min ago", by the server's clock. */
export const ago = (iso: string): string => __t('{0} ago', [fmtDur(Math.max(1, Math.round((serverNow() - new Date(iso).getTime()) / 1000)))]);
