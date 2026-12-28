// v0342: feats (tables deed_defs and hero_titles): 24 of them in six groups with three steps each, worked out by the server from what it counts anyway, and
// only when somebody opens the page (Deeds.svelte). A step that is reached waits for its seal; what is sealed stays. A feat brings a title to wear under
// the name: no power, no gold. To players they are "feats", because "deeds" are the daily tasks of the Day's Embers (src/lib/deeds.ts).
import { act, game } from './game.svelte';
import { __t, plural, trObj } from './i18n/index.svelte';
import { loadInto } from './loading.svelte';

export type FeatGroup = 'hunt' | 'fight' | 'hearth' | 'people' | 'road' | 'days';
export interface Feat {
  id: string; grp: FeatGroup; name: string;
  /** What stands under the name of whoever wears it, and the step that brings it. */
  title: string; at: number;
  steps: [number, number, number]; n: number;
  /** Steps that are reached, and how many of them are sealed. */
  got: number; sealed: number;
}
interface Page { title: string | null; deeds: Feat[] }
export const GROUP_LABEL: Record<FeatGroup, string> = trObj({ hunt: 'The hunt', fight: 'In a fight', hearth: 'Hearth and craft', people: 'Among people', road: 'Roads and seas', days: 'Days and nights' });

export const feats = $state<{ list: Feat[]; /** sealed a moment ago: "id:step" */ fresh: string[] }>({ list: [], fresh: [] });
let whose = '';
/** Asked every time the page opens: what the hero did in between is in it. */
export async function loadFeats(): Promise<void> {
  const me = game.me?.character.id ?? '';
  if (whose !== me) { whose = me; feats.list = []; }
  feats.fresh = [];
  await loadInto<Page>('deeds_state', (d) => { if (whose === me) feats.list = d.deeds; });
}
/** Steps that wait for their seal. */
export const waiting = (list: Feat[]): number => list.reduce((a, d) => a + Math.max(0, d.got - d.sealed), 0);
export const sealed = (list: Feat[]): number => list.reduce((a, d) => a + d.sealed, 0);
export const hasTitle = (d: Feat): boolean => d.sealed >= d.at;
/** How far the way to the next step is, 0 to 1; 1 when all three are reached. */
export function wayTo(d: Feat): number {
  if (d.got >= 3) return 1;
  const from = d.got ? d.steps[d.got - 1] : 0, to = d.steps[d.got];
  return Math.max(0, Math.min(1, (d.n - from) / (to - from)));
}
export async function sealFeats(): Promise<void> {
  const old = new Map(feats.list.map((d) => [d.id, d.sealed]));
  const r = await act<{ new: { id: string; title: string; step: number; first: boolean }[]; page: Page }>('deeds_seal', {}, false);
  if (!r) return;
  feats.list = r.page.deeds;
  feats.fresh = r.new.flatMap((x) => Array.from({ length: x.step - (old.get(x.id) ?? 0) }, (_, i) => `${x.id}:${x.step - i}`));
}
/** Wears the title of a feat, or none. */
export async function wearTitle(d: Feat | null): Promise<void> {
  const r = await act<Page>('title_wear', { p_deed: d?.id ?? null }, true, { ok: () => (d ? __t('The others now read under your name: {0}', [d.title]) : __t('You wear no title now.')) });
  if (r?.deeds) feats.list = r.deeds;
}
export const sealWords = (n: number): string => plural(n, 'new seal is ready', 'new seals are ready');
