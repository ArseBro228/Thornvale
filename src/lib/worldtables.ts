// v0.41.6: which tables make up the world, and how the game reads them. In one place, because two read them the same way: the
// game (loadContent in game.svelte.ts) and the build of the site, which lays the same rows on the shelf (scripts/lib/shelf.mjs).
// Free of Svelte and of the game's own client, so the build and the tests can import it.

export interface WorldTable {
  table: string;
  columns?: string;
  /** Default: sort, id. */
  order?: string[];
  eq?: [column: string, value: string];
  /** Only a part of the table (a table that is kept has none: its count of changes speaks for all of it). */
  where?: (q: Query) => Query;
}

/** By the name of the kept copy (contentcache.ts). Another name whenever the columns change. */
export const WORLD = {
  zones: { table: 'zones' },
  monsters: { table: 'monsters', order: ['level', 'id'] },
  subclasses: { table: 'subclasses', order: ['sort'] },
  perks: { table: 'perks' },
  // v0.18.3: more than 1,000 items now, and the server sends at most 1,000 rows at a time.
  item_briefs_3: { table: 'item_templates', order: ['id'], columns: 'id, name, slot, wtype, armor_type, atk_type, tool_kind, camp_kind, tool_tier, spikes, min_level, rarity, made_value, ammo_kind, holds, perk' },
  zone_paths: { table: 'zone_paths', order: ['a', 'b'] },
  skills: { table: 'skills' },
  // World map (v0.4.1).
  regions: { table: 'regions' },
  region_roads: { table: 'region_roads', order: ['a', 'b'] },
  weapon_types: { table: 'weapon_types', order: ['sort'] },
  // v0.13.5: monster traits and special attacks.
  monster_traits: { table: 'monster_traits', order: ['sort'] },
  monster_moves: { table: 'monster_moves', order: ['sort'] },
  // v0.15.9: what the Masters teach.
  trainings: { table: 'trainings', order: ['sort'] },
  resources: { table: 'resources', order: ['sort'] },
  recipes: { table: 'recipes' },
  arrow_types: { table: 'item_templates', order: ['min_level'], eq: ['slot', 'arrows'] },
  proficiencies: { table: 'proficiencies', order: ['sort'] },
  // v0.13.8: subclasses.
  class_roles: { table: 'class_roles', order: ['sort'] },
  // v0.8.8: masteries.
  masteries: { table: 'masteries', order: ['sort'] },
  // v0.18.7: Sigils.
  sigils: { table: 'sigils', order: ['sort'] },
  // v0.21.7: cooking ingredients.
  ingredients: { table: 'ingredients', order: ['id'] },
  // v0.22.10: dungeons.
  dungeons: { table: 'dungeons' },
  // v0.29.9: where each place stands inside its land.
  place_spots: { table: 'place_spots', order: ['key'] },
  // v0.34.6: answers.
  answers: { table: 'answers', order: ['class', 'sort'] },
  // v0.34.8: grand enchantments and rune words.
  grand_enchants: { table: 'grand_enchants' },
  rune_words: { table: 'rune_words' },
  // v0.35.0: hides.
  hides: { table: 'hides', order: ['sort'] },
  // v0.35.2: oaths.
  oaths: { table: 'oaths', order: ['class', 'sort'] },
  // v0.37.4: what each kind of monster leaves.
  kin_spoils: { table: 'kin_spoils', order: ['kin', 'ord'] },
  // The places of the cities (city.svelte.ts).
  city_spots: { table: 'city_spots' },
} satisfies Record<string, WorldTable>;
export type WorldName = keyof typeof WORLD;

export type Revs = Record<string, number | boolean>;
/** Tables whose rows depend on the hero (the hidden Wanderer's Path; v0.35.7: the classes that are on no list). */
const PERSONAL = new Set(['perks', 'skills', 'masteries', 'answers']);
/** The revision of a table as this hero sees it, from content_revs(). Null: the server does not count its changes, so no copy can be trusted. */
export const revOf = (revs: Revs | null, table: string): string | null =>
  typeof revs?.[table] !== 'number' ? null : `${revs[table]}|${PERSONAL.has(table) ? `${revs._w}|${revs._h ?? 0}` : ''}`;

type Answer = PromiseLike<{ data: unknown; error: unknown }>;
/** As much of the Supabase client's query as is used here. */
export interface Query extends Answer {
  select(columns: string): Query; not(column: string, op: string, value: string | null): Query; eq(column: string, value: string): Query; or(filters: string): Query;
  order(column: string): Query; range(from: number, to: number): Query; setHeader(name: string, value: string): Query;
}
export interface Db { from(table: string): unknown }

/** Every row of a table, 1,000 at a time. Null if any page failed: never a part. */
export async function allRows<T>(db: Db, w: WorldTable, each: (q: Query) => Query = (q) => q): Promise<T[] | null> {
  const out: T[] = [];
  for (let from = 0; ; from += 1000) {
    let q = (db.from(w.table) as Query).select(w.columns ?? '*');
    if (w.table === 'item_templates') q = q.not('id', 'like', '%~%'); // v0.37.8: a reforged piece ('sun_diadem~28') always comes with its own data
    if (w.eq) q = q.eq(w.eq[0], w.eq[1]);
    if (w.where) q = w.where(q);
    for (const o of w.order ?? ['sort', 'id']) q = q.order(o);
    const { data, error } = await each(q.range(from, from + 999));
    if (error || !Array.isArray(data)) return null;
    out.push(...(data as T[]));
    if (data.length < 1000) return out;
  }
}
