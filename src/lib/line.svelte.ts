// v0.39.8: whether the server can be reached, for the small "Offline" mark in the hero bar.
import { net } from './net';

export const line = $state({ off: globalThis.navigator?.onLine === false });
net.onLine((up) => (line.off = !up));
globalThis.addEventListener?.('offline', () => (line.off = true));
globalThis.addEventListener?.('online', () => (line.off = false));
