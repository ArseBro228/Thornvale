#!/usr/bin/env node
// v0.22.13: writes supabase/migrations/0167_l10n_dungeons_sites.sql, the Ukrainian and Russian for everything added
// on Dec 14 (v0.22.5-v0.22.11).
//
//   KEEP_DB=1 npm run test:db      (a database with every migration up to 0166)
//   node scripts/l10n0167/gen.mjs [--check]
//
// Interface keys are checked against the client catalog and codes against textcodes.json, so a key that does not
// exist (or a typo) stops the script. Dungeon content is composed from parts (dungeons.mjs) for every row in the
// database, so the seed always covers all 60 dungeons; --check lists what in the database is still not covered.
import pg from 'pg';
import { readFileSync, writeFileSync } from 'node:fs';
import { buildCatalog } from '../i18n-catalog.mjs';
import { UI } from './ui.mjs';
import { GUIDE, NOTES } from './guide.mjs';
import { CODES } from './codes.mjs';
import { DUNGEONS, FLOORS, BLURBS, GUARDS, RELICS, PREFIX } from './dungeons.mjs';
import { CITIES, WORKS, PLACES } from './places.mjs';

const ROOT = new URL('../../', import.meta.url).pathname;
const url = process.env.TEST_DB_URL ?? 'postgres://postgres:postgres@127.0.0.1:54329/postgres';
const BASES_UK = JSON.parse(readFileSync(new URL('./bases-uk.json', import.meta.url)));
const BASES_RU = JSON.parse(readFileSync(new URL('./bases-ru.json', import.meta.url)));

// ---------------------------------------------------------------------------------------------------------
// Agreement of a dungeon prefix with the monster it names.
const UK_GENDER = { 'Банші': 'f', 'Корінча': 'n', 'Виверненя': 'n', 'Дитя': 'n', 'Пташеня': 'n', 'Мати': 'f', 'Посіпака': 'm', 'Тінь': 'f' };
const RU_GENDER = { 'Банши': 'f', 'Дитя': 'n', 'Мать': 'f', 'Тень': 'f', 'Тварь': 'f' };
function gender(name, lang) {
  const w = name.split(' ')[0].split('-')[0];
  const ex = (lang === 'uk' ? UK_GENDER : RU_GENDER)[w];
  if (ex) return ex;
  if (lang === 'uk') {
    if (/(ий|ій)$/.test(w)) return 'm';
    if (/[ая]$/.test(w)) return 'f';
    if (/[еєо]$/.test(w)) return 'n';
    return 'm';
  }
  if (/(ый|ий|ой)$/.test(w)) return 'm';
  if (/(ая|яя)$/.test(w)) return 'f';
  if (/(ое|ее)$/.test(w)) return 'n';
  if (/[ая]$/.test(w)) return 'f';
  if (/[еоё]$/.test(w)) return 'n';
  return 'm';
}
function agree(adj, g, lang) {
  if (g === 'm') return adj;
  const [w, ...rest] = adj.split(' ');
  let out = w;
  if (lang === 'uk') {
    if (/ий$/.test(w)) out = w.slice(0, -2) + (g === 'f' ? 'а' : 'е');
    else if (/ій$/.test(w)) out = w.slice(0, -2) + (g === 'f' ? 'я' : 'є');
  } else if (/(ый|ой)$/.test(w)) out = w.slice(0, -2) + (g === 'f' ? 'ая' : 'ое');
  else if (/[гкх]ий$/.test(w)) out = w.slice(0, -2) + (g === 'f' ? 'ая' : 'ое');
  else if (/[жшчщ]ий$/.test(w)) out = w.slice(0, -2) + (g === 'f' ? 'ая' : 'ее');
  else if (/ий$/.test(w)) out = w.slice(0, -2) + (g === 'f' ? 'яя' : 'ее');
  return [out, ...rest].join(' ');
}
const PROPER = /^(Харзульськ|Харзульск)/;
function prefixed(pre, base, lang) {
  if (pre.startsWith('~')) return `${base} ${pre.slice(1)}`;
  const a = agree(pre, gender(base, lang), lang);
  const first = base.split(' ')[0];
  if (first.toLowerCase() === a.split(' ')[0].toLowerCase()) return a + base.slice(first.length);   // "Tunnel Tunnel Horror"
  return `${a} ${PROPER.test(base) ? base : base[0].toLowerCase() + base.slice(1)}`;
}

// ---------------------------------------------------------------------------------------------------------
const rows = { ui: new Map(), code: new Map(), content: new Map() };   // key -> [uk, ru, source]
const problems = [];
const add = (sec, key, uk, ru, src = key) => {
  if (!key) return;
  const old = rows[sec].get(key);
  if (old && (old[0] !== uk || old[1] !== ru)) problems.push(`two translations for ${sec} "${key}"`);
  rows[sec].set(key, [uk, ru, src]);
};
const tr = (dict, en, what) => {
  const t = dict[en];
  if (!t) { problems.push(`no ${what} translation for "${en}"`); return [en, en]; }
  return t;
};

// Interface, guide, patch notes, server sentences.
const cat = buildCatalog(ROOT);
const uiKeys = new Set(cat.ui.map((r) => r[0]));
for (const [en, uk, ru] of [...UI, ...GUIDE, ...NOTES]) {
  if (!uiKeys.has(en)) problems.push(`not an interface key: "${en.slice(0, 80)}"`);
  if ((en.match(/\{\d\}/g) ?? []).sort().join() !== (uk.match(/\{\d\}/g) ?? []).sort().join()
      || (en.match(/\{\d\}/g) ?? []).sort().join() !== (ru.match(/\{\d\}/g) ?? []).sort().join()) problems.push(`placeholders differ: "${en.slice(0, 60)}"`);
  add('ui', en, uk, ru);
}
// Codes.
const codes = JSON.parse(readFileSync(ROOT + 'src/lib/textcodes.json', 'utf8')).codes;
for (const [k, uk, ru] of CODES) {
  if (!codes[k]) { problems.push(`unknown code ${k}`); continue; }
  add('code', k, uk, ru, codes[k].text);
}

// Content from the database.
const db = new pg.Client({ connectionString: url });
await db.connect();
const q = async (sql) => (await db.query(sql)).rows;

for (const d of await q('select id, name, description, floor_names from public.dungeons order by sort')) {
  const [dUk, dRu] = tr(DUNGEONS, d.name, 'dungeon');
  add('content', d.name, dUk, dRu);
  add('content', d.description, ...tr(BLURBS, d.description, 'blurb'));
  for (const f of d.floor_names) add('content', f, ...tr(FLOORS, f, 'floor'));
}
const dg = Object.fromEntries((await q('select id, name, description, floor_names from public.dungeons')).map((d) => [d.id, d]));
for (const z of await q(`select id, name, description, dungeon, floor from public.zones where dungeon is not null`)) {
  const d = dg[z.dungeon]; const nf = d.floor_names.length; const f = d.floor_names[z.floor - 1];
  const [dUk, dRu] = tr(DUNGEONS, d.name, 'dungeon'); const [fUk, fRu] = tr(FLOORS, f, 'floor'); const [bUk, bRu] = tr(BLURBS, d.description, 'blurb');
  if (z.name !== `${d.name}: ${f}`) problems.push(`unexpected floor name ${z.name}`);
  add('content', z.name, `${dUk}: ${fUk}`, `${dRu}: ${fRu}`);
  if (z.floor === 1) { if (z.description !== d.description) problems.push(`unexpected floor text ${z.id}`); }
  else {
    if (z.description !== `Floor ${z.floor} of ${nf}. ${d.description}`) problems.push(`unexpected floor text ${z.id}`);
    add('content', z.description, `Ярус ${z.floor} з ${nf}. ${bUk}`, `Ярус ${z.floor} из ${nf}. ${bRu}`);
  }
}
const preRe = new RegExp(`^(${Object.keys(PREFIX).sort((a, b) => b.length - a.length).map((p) => p.replace(/[-]/g, '\\-')).join('|')}) (.+)$`);
for (const m of await q(`select m.id, m.name, m.flavor, z.dungeon, z.floor from public.monsters m join public.zones z on z.id = m.zone_id where z.dungeon is not null`)) {
  const d = dg[m.dungeon];
  if (m.id.endsWith('_g')) {
    add('content', m.name, ...tr(GUARDS, m.name, 'guardian'));
    const last = m.floor === d.floor_names.length; const f = d.floor_names[m.floor - 1];
    const [dUk, dRu] = tr(DUNGEONS, d.name, 'dungeon'); const [fUk, fRu] = tr(FLOORS, f, 'floor');
    if (last) {
      if (m.flavor !== `Whatever ${d.name} was dug for, this is what sits at the bottom of it.`) problems.push(`unexpected flavor ${m.id}`);
      add('content', m.flavor, `Хай би для чого копали «${dUk}», на самому дні сидить ось це.`, `Для чего бы ни рыли «${dRu}», на самом дне сидит вот это.`);
    } else {
      if (m.flavor !== `Nothing goes below ${f} without its leave.`) problems.push(`unexpected flavor ${m.id}`);
      add('content', m.flavor, `Ніхто не спуститься глибше, ніж «${fUk}», без його дозволу.`, `Никто не спустится глубже, чем «${fRu}», без его позволения.`);
    }
    continue;
  }
  const mm = m.name.match(preRe);
  if (!mm) { problems.push(`no prefix in ${m.name}`); continue; }
  const [, pre, base] = mm;
  const [pUk, pRu] = PREFIX[pre];
  const bUk = BASES_UK[base], bRu = BASES_RU[base];
  if (!bUk || !bRu) { problems.push(`no base translation for ${base}`); continue; }
  add('content', m.name, prefixed(pUk, bUk, 'uk'), prefixed(pRu, bRu, 'ru'));
}
for (const it of await q(`select id, name, flavor from public.item_templates where id like 'dg\\_relic\\_%'`)) {
  add('content', it.name, ...tr(RELICS, it.name, 'relic'));
  const dn = it.flavor.match(/^Taken from the last floor of (.+)\. It drops nowhere else\.$/)?.[1];
  if (!dn) { problems.push(`unexpected relic flavor ${it.id}`); continue; }
  const [dUk, dRu] = tr(DUNGEONS, dn, 'dungeon');
  add('content', it.flavor, `Здобуто на останньому ярусі підземелля «${dUk}». Більше ніде не випадає.`, `Добыто на последнем ярусе подземелья «${dRu}». Больше нигде не выпадает.`);
}
// Safe town works and the Lantern Point glade.
const worksRe = new RegExp(`^(${Object.keys(CITIES).join('|')}) (${Object.keys(WORKS).join('|')})$`);
for (const z of await q(`select id, name from public.zones where id like 'g\\_%' and (site = 'safe' or id = 'g_herbs_lantern_point')`)) {
  const mm = z.name.match(worksRe);
  if (!mm) continue;                       // the isle's four sites keep their old names
  const c = CITIES[mm[1]], w = WORKS[mm[2]];
  add('content', z.name, `${w[0]} ${c[1]}`, `${w[1]} ${c[3]}`);
}
for (const [en, uk, ru] of PLACES) add('content', en, uk, ru);

// Russian only: the outside monsters the dungeon names are built on, and the city names (Ukrainian already has them).
for (const [en, ru] of Object.entries(BASES_RU)) if (!rows.content.has(en)) add('content', en, null, ru);
for (const [en, c] of Object.entries(CITIES)) add('content', en, null, c[2]);

// Every content key must be a text the game really has.
const content = new Set((await q(`
  select name t from public.monsters union select flavor from public.monsters union select name from public.zones
  union select description from public.zones union select name from public.item_templates union select flavor from public.item_templates
  union select name from public.monster_moves union select blurb from public.monster_moves union select blurb from public.settlement_types
  union select name from public.dungeons union select description from public.dungeons union select unnest(floor_names) from public.dungeons
  union select name from public.regions`)).map((r) => r.t));
for (const k of rows.content.keys()) if (!content.has(k)) problems.push(`not a game text: "${k.slice(0, 80)}"`);
await db.end();

if (problems.length) { console.error(problems.join('\n')); process.exit(1); }

// ---------------------------------------------------------------------------------------------------------
const sq = (s) => (s == null ? 'null' : `'${String(s).replace(/'/g, "''")}'`);
function block(sec, label) {
  const list = [...rows[sec].entries()].sort((a, b) => (a[0] < b[0] ? -1 : 1));
  const vals = list.map(([k, [uk, ru, src]]) => `  (${sq(k)}, ${sq(uk)}, ${sq(ru)}, ${sq(src)})`).join(',\n');
  return `-- ${label} (${list.length})
with t(k, uk, ru, src) as (values
${vals}
), langs(code, col) as (
  select code, 'uk' from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
  union select code, 'ru' from public.languages where code = 'ru'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, '${sec}', t.k, x.text, t.src, 'v0.22.13 migration'
    from t cross join langs l
    cross join lateral (select case l.col when 'uk' then t.uk else t.ru end as text) x
   where x.text is not null
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);
`;
}
const head = `-- v0.22.13: Ukrainian and Russian for everything added on Dec 14 (v0.22.5-v0.22.11), and dungeons in the admin
-- Localization tab.
--
-- Written by scripts/l10n0167/gen.mjs (do not edit the seed by hand): interface, guide and patch-note texts of the
-- longer fights, monster intents, full mana and gentler start, dungeons and resource sites; their fight-log lines
-- and errors; and the game content of v0.22.10-v0.22.11 (60 dungeons with their floors, guardians, monsters and
-- relics, the safe town works, the new monster moves and site buildings). Russian also gets the names of the
-- outside monsters the dungeon monsters are named after, and of the cities, which it did not have yet.
--
-- Ukrainian goes to any language that looks Ukrainian (code uk/ua or the name), Russian to 'ru' if it exists.
-- Rows an admin already wrote are kept (on conflict do nothing). Re-runnable.

-- Dungeons (name, description, floor names) were missing from the Localization tab's list of game texts.
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;
select pg_temp.patch('public.admin_tr_content()'::regprocedure,
  $a$      union all select 'Places', name, 'City spot: ' || id from public.city_spots$a$,
  $b$      union all select 'Places', name, 'Dungeon: ' || id from public.dungeons
      union all select 'Places', description, 'Dungeon: ' || name from public.dungeons
      union all select 'Places', f, 'Dungeon floor: ' || name from public.dungeons, unnest(floor_names) f
      union all select 'Places', name, 'City spot: ' || id from public.city_spots$b$);

`;
const sql = head + block('ui', 'Interface, guide, patch notes and server sentences') + '\n'
  + block('code', 'Fight-log lines and errors') + '\n' + block('content', 'Game content');
const out = ROOT + 'supabase/migrations/0167_l10n_dungeons_sites.sql';
writeFileSync(out, sql);
console.log(`ui ${rows.ui.size}, code ${rows.code.size}, content ${rows.content.size} -> ${out}`);
