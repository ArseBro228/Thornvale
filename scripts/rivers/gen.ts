#!/usr/bin/env -S npx tsx
// v0.45.4 "The Night the Rivers Came Back": writes supabase/migrations/0390_rivers.sql and the word pairs of its content (scripts/rivers/ua.json).
//
//   1. npx tsx scripts/rivers/gen.ts                 on a database with every migration up to 0389 (TEST_DB_URL)
//   2. run the file; npx tsx scripts/seagen.ts --write  cuts the wider ocean into waters (waters.txt), then npx tsx scripts/placegen.ts --rows > scripts/rivers/spots.txt
//   3. step 1 again on a database without 0390, then npm run l10n -- 0390
//
// layout.json is the layout Arsen approved on 2026-12-30: where every old land moves (P), the new lands, the roads with their seconds and what crosses the rivers.
// The names are in lands.mjs, the rules in body.sql. The same input gives the same file.
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import pg from 'pg';
import { cellsNear, circleOutline, type Pt } from '../../src/lib/mapgeo';
import { hash, LAND, THEMES } from '../lib/lootthemes.mjs';
import { FAMILIES } from '../lib/kingdomfauna.mjs';
import { assign } from './assign.mjs';
import { BRIDGES, ISLE, LANDS, OLD, PLACES, RIVER } from './lands.mjs';
import { NOUN, OF } from './nouns.mjs';

const dir = new URL('./', import.meta.url), text = (f: string) => (existsSync(new URL(f, dir)) ? readFileSync(new URL(f, dir), 'utf8').trim() : '');
type News = { id: string; kind: string; level: number; side: string | null; p: Pt };
const layout = JSON.parse(text('layout.json')) as { P: Record<string, Pt>; news: News[]; roads: { a: string; b: string; seconds: number; swim?: boolean }[]; crossings: { pair: string; kind: string; a: string; b: string }[] };
const db = new pg.Client({ connectionString: process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres' });
await db.connect();
const q1 = async (s: string) => (await db.query(s)).rows;
if ((await q1("select 1 from public.regions where id = 'gull_meadows'")).length) throw new Error('run on a database without 0390');
const isleNow = (await q1('select id from public.regions where public.on_isle(id)')).map((r) => r.id as string);
const usedItem = new Set((await q1('select lower(name) n from public.item_templates')).map((r) => r.n));
const usedName = new Set((await q1('select lower(name) n from public.regions union select lower(name) from public.zones union select lower(name) from public.monsters')).map((r) => r.n));
const usedId = new Set((await q1('select id from public.regions union select id from public.zones union select id from public.monsters')).map((r) => r.id));
const sigs = (await q1("select m.name, i.id, i.min_level l from public.item_templates i join public.monster_loot ml on ml.item_id = i.id join public.monsters m on m.id = ml.monster_id where i.id like 'sig\\_%' and m.kind = 'normal'")) as { name: string; id: string; l: number }[];
await db.end();

const slug = (s: string) => s.toLowerCase().replace(/'/g, '').replace(/[^a-z0-9]+/g, '_').replace(/^_|_$/g, '');
const strip = (s: string) => s.replace(/^The /, '');
const freeId = (base: string) => { let id = base, n = 2; while (usedId.has(id)) id = `${base}_${n++}`; usedId.add(id); return id; };
const taken: string[] = [];
const freeName = (n: string) => { if (usedName.has(n.toLowerCase())) taken.push(n); usedName.add(n.toLowerCase()); return n; };
const ua = new Map<string, string>(Object.entries(OLD));
const word = (en: string, uk: string) => { if (ua.has(en) && ua.get(en) !== uk) throw new Error(`two translations: ${en}`); ua.set(en, uk); return en; };

const RES: Record<string, object> = { poison: { poison: 0.4, fire: -0.25 }, shadow: { shadow: 0.4, arcane: -0.25 }, fire: { fire: 0.4, frost: -0.3 }, frost: { frost: 0.45, fire: -0.3 },
  lightning: { lightning: 0.45, poison: -0.2 }, arcane: { arcane: 0.4, physical: -0.15 }, physical: { physical: 0.15, lightning: -0.2 } };
const RAGE: Record<string, string> = { physical: 'It stops holding back. Every blow lands twice as hard.', fire: 'It catches fire from within and burns brighter with every wound.',
  frost: 'The cold deepens around it. Its wounds freeze shut.', poison: 'Its blood turns to venom. Every cut it takes smokes.', shadow: 'The light dims around it. It feeds on the dark.',
  lightning: 'The air crackles. It moves faster than the eye can follow.', arcane: 'Its eyes go white. Something older is moving it now.' };
const BOUNTY: Record<string, [string, string]> = {
  meadow: ['The Watch pays for every beast culled in %. Fifteen will do.', "Варта платить за кожну вбиту тварюку. Край: «%». П'ятнадцяти вистачить."],
  fen: ['Things crawl out of the water in %. Send fifteen of them back.', "З води вилазить усяка погань. Край: «%». Відправ п'ятнадцятьох назад."],
  highland: ['The thorns climb higher every night in %. Cut down fifteen of what lives in them.', "Щоночі терни деруться вище. Край: «%». Зітни п'ятнадцятьох із тих, хто в них живе."],
  wither: ['Something grows in % where nothing should. Fifteen kills, paid on return.', "Тут росте те, чому рости не слід. Край: «%». П'ятнадцять перемог, оплата після повернення."],
  fungal: ['The spores of % are on the road again. Thin out fifteen of what sheds them.', "На дорозі знову спори. Край: «%». Прорідь п'ятнадцятьох із тих, хто їх розсіює."],
  coast: ['Wreckers and worse along %. The harbourmasters pay for fifteen.', "На узбережжі грабіжники розбитих кораблів і дещо гірше. Край: «%». Начальники гаваней платять за п'ятнадцятьох."],
  volcano: ['The ground in % spits things out. Fifteen of them, before they wander.', "Земля випльовує тварюк. Край: «%». Здолай п'ятнадцятьох, доки не розбрелися."],
  desert: ['Caravans will not cross % until it is safer. Fifteen kills is a start.', "Каравани не підуть, доки тут небезпечно. Край: «%». П'ятнадцять перемог для початку."],
  ice: ['The cold in % has teeth. Bring down fifteen of them.', "Тутешній холод має зуби. Край: «%». Вибий п'ятнадцять."],
  cavern: ['The miners will not go back into %. Clear fifteen of what waits in the dark.', "Гірники не повертаються вниз. Край: «%». Прибери п'ятнадцятьох із тих, хто чекає в темряві."],
  storm: ['Something rides the thunder over %. Ground fifteen of them.', "Хтось літає верхи на громі. Край: «%». Приземли п'ятнадцятьох."],
  crystal: ['The singing in % gets louder. Silence fifteen of the singers.', "Спів стає гучнішим. Край: «%». Змусь замовкнути п'ятнадцятьох співаків."],
};
type Mon = { id: string; zone: string; name: string; level: number; kind: string; arch: string; dmg: string; flavor: string; pack: string | null; of: string };
type LandRow = { id: string; name: string; uk: string; of: string; desc: string; level: number; p: Pt; side: string | null; isle: boolean; terrain: string; place: string; placeName: string; placeOf: string; placeDesc: string; boss: string; bounty: string; gather: string; both: boolean; river: boolean };
const lands: LandRow[] = [], mons: Mon[] = [], at = new Map<string, string>();
const wet = new Set<string>([...layout.crossings.flatMap((c) => [c.a, c.b]), ...layout.roads.filter((r) => r.swim).flatMap((r) => [r.a, r.b])]);
const ownOf: Record<string, string> = { ...OF };

type Fam = { terrain: string; dmg: string; pack: string | null; desc: string; placeDesc: string; bossFlavor: string; mons: [string, string, string, string, (string | null)?][] };
const fams = new Map<string, Fam>();
for (const f of Object.values(FAMILIES).flat() as (Fam & { id: string })[]) fams.set(f.id, f);
for (const [side, f] of Object.entries(RIVER)) {
  word(...(f.desc as [string, string])); word(...(f.place as [string, string])); word(...(f.boss as [string, string]));
  fams.set(`r_${side}`, { terrain: f.terrain, dmg: f.dmg, pack: f.pack, desc: f.desc[0], placeDesc: f.place[0], bossFlavor: f.boss[0],
    mons: f.mons.map(([en, uk, of, arch, dmg, fl, flUk]: string[]) => { word(en, uk); word(fl, flUk); ownOf[en] = of; return [en, arch, dmg, fl]; }) });
}
function add(n: News, l: Omit<LandRow, 'bounty' | 'gather' | 'both' | 'river' | 'p' | 'level' | 'side' | 'boss' | 'place' | 'id'> & { id: string; place: string }, boss: [string, string, string, string?], dmg: string, three: Fam['mons'], pack: string | null) {
  const s = strip(l.name);
  word(l.name, l.uk); word(`${s} Diggings`, `Копальні ${l.of}`);
  // The lands along the borders have both, for the world grew and the way to the better places with it.
  const both = n.kind === 'long', gather = ['fungal', 'fen', 'meadow', 'wither', 'fog'].includes(l.terrain) || hash(l.id) % 2 === 0 ? 'herbs' : 'forest', river = wet.has(n.id);
  if (both || gather === 'herbs') word(`${s} Herb Glade`, `Трав'яна галявина ${l.of}`);
  if (both || gather === 'forest') word(`${s} Timberwood`, `Лісосіка ${l.of}`);
  if (river) word(`${s} River`, `Річка «${l.uk}»`);
  word(`${s} Garrison`, `Гарнізон ${l.of}`); word(`Whoever holds ${l.name} keeps soldiers here.`, `${l.uk}: хто володіє цією землею, той тримає тут солдатів.`);
  word(`Bounty: ${l.name}`, `Винагорода: ${l.uk}`); word(`Wanted: ${boss[0]}`, `Розшук: ${boss[1]}`);
  word(`${boss[0]} holds ${l.name}. The Watch has put a price on that head. Look for the lair; do not go alone if you can help it.`,
    `Ворог: ${boss[1]}, край «${l.uk}». Варта призначила ціну за цю голову. Шукай лігво, і краще візьми когось із собою.`);
  const [bEn, bUk] = BOUNTY[l.terrain], bid = freeId(slug(strip(freeName(boss[0])))); word(boss[0], boss[1]);
  at.set(n.id, l.id);
  lands.push({ ...l, p: n.p, level: n.level, side: n.side === 'wild' ? null : n.side, gather, both, river, boss: bid, bounty: word(bEn.replace('%', l.name), bUk.replace('%', l.uk)) });
  three.forEach(([name, arch, d, flavor, pk], k) => mons.push({ id: freeId(`${slug(name)}_${slug(s)}`), zone: l.place, name, level: n.level + k, kind: 'normal', arch, dmg: d, flavor, pack: pk === undefined ? pack : pk, of: ownOf[name] }));
  mons.push({ id: bid, zone: l.place, name: boss[0], level: n.level + 4, kind: 'boss', arch: 'avg', dmg, flavor: boss[2], pack: null, of: '' });
  mons.push({ id: freeId(`guard_${l.id}`), zone: l.place, name: `${s} Garrison`, level: n.level + 2, kind: 'guard', arch: 'tank', dmg: 'physical', flavor: `Whoever holds ${l.name} keeps soldiers here.`, pack: null, of: '' });
}
const turn: Record<string, number> = {};
for (const [n, id] of assign(layout) as Map<News, string>) {
  const f = fams.get(id)!, k = (turn[id] = (turn[id] ?? -1) + 1), line = LANDS[id as keyof typeof LANDS].split('\n')[k];
  if (!line) throw new Error('no name left for ' + id);
  const [name, uk, of, bEn, bUk] = line.split('|'), stem = name.startsWith('The ') ? name.slice(4).split(' ')[0] : name;
  const places = PLACES[id as keyof typeof PLACES].split('\n').map((p) => p.split('|')), [pEn, pUk, pOf] = places[k % places.length];
  const placeName = freeName(pEn.replace('%', stem));
  word(placeName, pUk.replace('%', of));
  const m = f.mons.length;
  add(n, { id: freeId('rl_' + slug(strip(freeName(name)))), name, uk, of, desc: f.desc.replace('%', name), terrain: f.terrain, isle: false, place: freeId('rp_' + slug(strip(name))), placeName, placeOf: pOf.replace('%', of), placeDesc: f.placeDesc },
    [bEn, bUk, f.bossFlavor], f.dmg, [0, 1, 2].map((j) => f.mons[(k * 2 + j) % m]), f.pack);
}
word('Pine forest and snowfields where the wolf packs of Kaldmark hunt. % belongs to whoever can keep the wolves off the sheep.'.replace('%', ''), ''); ua.delete('Pine forest and snowfields where the wolf packs of Kaldmark hunt.  belongs to whoever can keep the wolves off the sheep.');
for (const l of lands.filter((x) => x.desc.startsWith('Pine forest'))) word(l.desc, `Сосновий ліс і снігові поля, де полюють вовчі зграї Кальдмарку. Край «${l.uk}» належить тому, хто вбереже овець від вовків.`);
layout.news.filter((n) => n.kind === 'isle').sort((a, b) => a.level - b.level).forEach((n, i) => {
  const l = ISLE[i];
  word(...(l.desc as [string, string])); word(...(l.placeDesc as [string, string])); word(l.place[0], l.place[1]); word(l.boss[2], l.boss[3]);
  const three = l.mons.map(([en, uk, of, arch, dmg, fl, flUk]) => { word(en, uk); word(fl, flUk); ownOf[en] = of; return [freeName(en), arch, dmg, fl] as [string, string, string, string]; });
  add(n, { id: freeId(l.id), name: freeName(l.name[0]), uk: l.name[1], of: l.name[2], desc: l.desc[0], terrain: l.terrain, isle: true, place: freeId(l.id + '_place'), placeName: freeName(l.place[0]), placeOf: l.place[2], placeDesc: l.placeDesc[0] },
    [l.boss[0], l.boss[1], l.boss[2]], l.mons[2][4], three, null);
});

// ---- Drops: two keepsakes for every place. A monster drops the piece its own kind is known for; where none is near its level, a new one.
type Opt = { noun: string; slot: string; type: string; seed: object; own?: boolean };
type Item = { id: string; name: string; slot: string; typ: string; rarity: string; level: number; seed: object; flavor: string; zone: string | null; monster: string | null; chance: number };
const items: Item[] = [], more: [string, string][] = [];
const noun = (n: string) => { const u = (NOUN as Record<string, string>)[n]; if (!u) throw new Error('no Ukrainian for ' + n); return u; };
for (const l of lands) [0, 1].forEach((tier) => {
  const opts = ((LAND as Record<string, Opt[][]>)[l.terrain] ?? LAND.meadow)[tier] as Opt[], h = hash(l.place + ':' + tier);
  for (let i = 0; i < opts.length; i++) {
    const o = opts[(h + i) % opts.length], name = `${strip(l.placeName)} ${o.noun}`;
    if (usedItem.has(name.toLowerCase())) continue;
    usedItem.add(name.toLowerCase()); word(name, `${noun(o.noun)} ${l.placeOf}`);
    items.push({ id: `loc_${l.place}_${tier + 1}`, name, slot: o.slot, typ: o.type, seed: o.seed, rarity: tier ? 'rare' : 'uncommon', level: Math.min(40, l.level + (tier ? 3 : 1)), zone: l.place, monster: null, chance: tier ? 0.0075 : 0.02,
      flavor: tier ? word(`A keepsake of ${l.placeName}. Any monster there may carry one, but seldom.`, `Пам'ятка з ${l.placeOf}. Її може мати будь-який тамтешній монстр, але рідко.`)
        : word(`Made and worn only around ${l.placeName}; any monster there may drop it.`, `Виготовляють і носять лише в околицях ${l.placeOf}; випасти може з будь-якого тамтешнього монстра.`) });
    break;
  }
});
for (const m of mons.filter((x) => x.kind === 'normal').sort((a, b) => a.level - b.level || a.id.localeCompare(b.id))) {
  const near = sigs.filter((s) => s.name === m.name && s.l <= m.level + 1 && s.l >= m.level - 3).sort((a, b) => Math.abs(a.l - m.level) - Math.abs(b.l - m.level) || a.id.localeCompare(b.id))[0];
  if (near) { more.push([m.id, near.id]); continue; }
  const theme = (THEMES.find((t: { id: string; re: RegExp }) => t.id !== 'any' && t.re.test(m.name.split(' ').pop()!)) ?? THEMES.find((t: { re: RegExp }) => t.re.test(m.name))) as { own?: boolean; opts: Opt[] }, h = hash(m.id);
  if (!m.of) throw new Error('no genitive for ' + m.name);
  let hit: [string, Opt] | null = null;
  for (let i = 0; i < theme.opts.length && !hit; i++) {
    const o = theme.opts[(h + i) % theme.opts.length];
    if (m.name.toLowerCase().split(' ').includes(o.noun.split(' ')[0].toLowerCase())) continue;
    const name = theme.own && !/s$/.test(m.name) && !m.name.includes("'") ? `${m.name}'s ${o.noun}` : `${m.name} ${o.noun}`;
    if (!usedItem.has(name.toLowerCase()) && (NOUN as Record<string, string>)[o.noun]) hit = [name, o];
  }
  if (!hit) { // every piece of this kind is taken: the one nearest in level
    const s = sigs.filter((x) => x.name === m.name).sort((a, b) => Math.abs(a.l - m.level) - Math.abs(b.l - m.level) || a.id.localeCompare(b.id))[0];
    if (!s) throw new Error('no item name for ' + m.id);
    more.push([m.id, s.id]); continue;
  }
  const [name, o] = hit, id = `sig_${m.id}`;
  usedItem.add(name.toLowerCase()); word(name, `${noun(o.noun)} ${m.of}`);
  sigs.push({ name: m.name, id, l: m.level });
  items.push({ id, name, slot: o.slot, typ: o.type, seed: o.seed, rarity: 'common', level: Math.min(40, m.level), zone: null, monster: m.id, chance: 0.03, flavor: word(`Only the ${m.name} drops this.`, `Випадає лише з монстра «${ua.get(m.name) ?? KNOWN(m.name)}».`) });
}
function KNOWN(n: string): string { const u = (JSON.parse(text('known.json')) as Record<string, string>)[n]; if (!u) throw new Error('no Ukrainian for ' + n); return u; }

// ---- Roads. What crosses a river: the main bridge of a border, a ford, or nothing but water.
const cross = new Map(layout.crossings.map((c) => [`${c.a}|${c.b}`, c])), id = (x: string) => at.get(x) ?? x;
const roads = layout.roads.map((r) => {
  const c = cross.get(`${r.a}|${r.b}`) ?? cross.get(`${r.b}|${r.a}`), kind = c?.kind ?? (r.swim ? 'swim' : null);
  const name = c?.kind === 'bridge' ? (BRIDGES as Record<string, string[]>)[c.pair] : null;
  if (name) word(name[0], name[1]);
  return [id(r.a), id(r.b), r.seconds, kind, name?.[0] ?? null];
});
// The isle: a short road between any two lands that share a border, as the map draws them.
const isle = [...isleNow.map((x) => ({ id: x, p: layout.P[x] })), ...lands.filter((l) => l.isle)];
const every = [...isle.map((l) => l.p), ...Object.entries(layout.P).filter(([k]) => !isleNow.includes(k)).map(([, p]) => p)];
const cells = cellsNear(every, circleOutline(0, 0, 90), 4);
isle.forEach((a, i) => cells[i].across.forEach((j, k) => {
  const p = cells[i].poly[k], o = cells[i].poly[(k + 1) % cells[i].poly.length];
  if (j <= i || j >= isle.length || Math.hypot(p[0] - o[0], p[1] - o[1]) < 0.4) return;
  roads.push([a.id, isle[j].id, a.id === 'hearthmoor_vale' || isle[j].id === 'hearthmoor_vale' ? 150 : 180, null, null]);
}));

if (taken.length) console.log('TAKEN NAMES: ' + taken.join('; '));
if (process.argv.includes('--check')) {
  for (const l of lands) console.log(l.id.padEnd(26), String(l.level).padStart(2), (l.side ?? '-').padEnd(10), l.name, '|', l.placeName, '|', mons.filter((m) => m.zone === l.place && m.kind !== 'guard').map((m) => m.name).join(', '), l.river ? '~' : '');
  console.log(lands.length, 'lands', mons.length, 'monsters', items.length, 'items', more.length, 'shared drops', roads.length, 'roads', ua.size, 'words');
  process.exit(0);
}
const lit = (s: unknown): string => (s == null ? 'null' : typeof s === 'number' || typeof s === 'boolean' ? String(s) : `'${String(s).replace(/'/g, "''")}'`), n2 = (v: number) => +v.toFixed(2);
const ins = (t: string, rows: unknown[][]) => `insert into ${t} values\n${rows.map((r) => `(${r.map(lit).join(', ')})`).join(',\n')};`;
const ARCH: Record<string, [number, number]> = { tank: [1.3, 0.82], glass: [0.78, 1.22], avg: [1, 1] };
const parts: Record<string, string> = {
  at: ins('tv_at', Object.entries(layout.P).map(([k, p]) => [k, n2(p[0]), n2(p[1])])),
  lands: ins('tv_land', lands.map((l) => [l.id, l.name, l.desc, l.level, n2(l.p[0]), n2(l.p[1]), l.side, l.isle, l.terrain, l.place, l.placeName, l.placeDesc, l.boss, l.bounty, l.gather, l.river, l.both])),
  mons: ins('tv_mon', mons.map((m) => [m.id, m.zone, m.name, m.level, m.kind, ...ARCH[m.arch], m.dmg, JSON.stringify(RES[m.dmg]), m.flavor, m.pack, RAGE[m.dmg]])),
  items: ins('tv_loot', items.map((r) => [r.id, r.name, r.slot, r.typ, r.rarity, r.level, JSON.stringify(r.seed), r.flavor, r.zone, r.monster, r.chance])),
  more: ins('tv_more', more), roads: ins('tv_road', roads),
  waters: text('waters.txt') || "  (0, '-', '-', 1, 0, 0, 1, '{}', '{}', '{}')",
  spots: text('spots.txt') ? `insert into public.place_spots (key, region, dx, dy) values\n${text('spots.txt')}\non conflict (key) do nothing;` : '-- (none yet)',
};
const out = 'supabase/migrations/0390_rivers.sql', mark = '-- ---- Ukrainian', old = existsSync(out) ? readFileSync(out, 'utf8') : '';
writeFileSync(out, text('body.sql').replace(/^--@(\w+)$/gm, (_, k) => parts[k]) + '\n\n' + (old.includes(mark) ? old.slice(old.indexOf(mark)) : ''));
writeFileSync(new URL('ua.json', dir), JSON.stringify([...ua], null, 0).replace(/\],\[/g, '],\n['));
console.log(`${out}: ${lands.length} lands, ${mons.length} monsters, ${items.length} items, ${roads.length} roads`);
