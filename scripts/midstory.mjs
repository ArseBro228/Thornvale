#!/usr/bin/env node
// v0.34.4: writes supabase/migrations/0253_kingdom_story.sql: the kingdom story from level 10 to 30 (11 quests for each
// of the 7 banners), three hunting places for levels 11 to 30 in the land of Ashcross, and the Ukrainian for all of it.
// The texts are in scripts/midstory/.
//
//   node scripts/midstory.mjs
import { writeFileSync } from 'node:fs';
import { STORY_1 } from './midstory/story1.mjs';
import { GIFTS, PLACES, RELICS, STORY_2 } from './midstory/story2.mjs';

const STORY = { ...STORY_1, ...STORY_2 };
const q = (s) => (s === null ? 'null' : `'${String(s).replace(/'/g, "''")}'`);
const uk = new Map(), problems = [];
const say = (en, ua) => {
  const t = ua.replace(/'/g, 'ʼ');
  if (uk.has(en) && uk.get(en) !== t) problems.push(`two translations of "${en}"`);
  uk.set(en, t);
  return en;
};
// What the text says must be what the quest counts.
const WINS = /(?:Win|Beat|Break) (\d+)\b/;

const quests = [], items = [];
for (const [side, list] of Object.entries(STORY)) {
  if (list.length !== 11) problems.push(`${side}: ${list.length} quests`);
  list.forEach(([level, title, titleUk, kind, target, need, intro, introUk], i) => {
    const n = +(intro.match(WINS)?.[1] ?? 1);
    if (kind !== 'do' && n !== need) problems.push(`${side} ${title}: counts ${need}, says ${n}`);
    if (need > 1 && !introUk.includes(String(need))) problems.push(`${side} ${title}: the Ukrainian does not say ${need}`);
    if (i && level < list[i - 1][0]) problems.push(`${side} ${title}: level goes down`);
    const boss = kind === 'kill' && need === 1;
    // The ring after the first ruler, the necklace after the big one at 21, the artifact at the end.
    const gift = { 3: 0, 6: 1, 10: 2 }[i];
    const relic = { 6: 'relic_breadsalt', 10: 'relic_realmthanks' }[i] ?? null;
    quests.push(`(${[`first_${side}_${i + 5}`, say(title, titleUk), say(intro, introUk)].map(q).join(', ')}, ${level}, ${q(kind)}, ${q(target)}, ${need}, ${kind === 'do' ? 0.05 : boss ? 0.13 : 0.1}, ${kind === 'do' ? 5 : boss ? 20 : 12}, ${gift === undefined ? 'null' : q(`crown_${side}_${gift + 1}`)}, ${q(relic)}, ${-88 + i}, ${q(`first_${side}_${i + 4}`)})`);
  });
  GIFTS[side].forEach(([name, nameUk, seed, flavor, flavorUk], i) => {
    items.push(`(${[`crown_${side}_${i + 1}`, say(name, nameUk), ['ring', 'necklace', 'artifact'][i], '', i === 2 ? 'epic' : 'rare'].map(q).join(', ')}, ${[15, 20, 30][i]}, ${q(JSON.stringify(seed))}, ${q(say(flavor, flavorUk))}, null, null, null)`);
  });
}

const places = [], mobs = [], bosses = [];
for (const p of PLACES) {
  places.push(`(${[p.id, say(...p.name), say(...p.desc)].map(q).join(', ')}, ${p.level}, ${p.walk})`);
  const only = (en, ua) => say(`Only the ${en.replace(/^The /, '')} of ${p.name[0]} drops this.`, `Здобич лише з одного ворога: ${ua} (${p.name[1]}).`);
  for (const [id, lvl, name, ua, dmg, res, pack, reach, fl, flUk, [iname, iua, slot, typ, seed]] of p.mobs) {
    mobs.push(`(${[id, p.id, say(name, ua)].map(q).join(', ')}, ${lvl}, ${q(dmg)}, ${q(JSON.stringify(res))}, ${q(pack)}, ${reach}, ${q(say(fl, flUk))})`);
    items.push(`(${[`sig_${id}`, say(iname, iua), slot, typ, 'common'].map(q).join(', ')}, ${lvl}, ${q(JSON.stringify(seed))}, ${q(only(name, ua))}, null, ${q(id)}, 0.03)`);
  }
  const [id, lvl, name, ua, dmg, res, fl, flUk, turn, turnUk, [iname, iua, slot, typ, seed]] = p.boss;
  bosses.push(`(${[id, p.id, say(name, ua)].map(q).join(', ')}, ${lvl}, ${q(dmg)}, ${q(JSON.stringify(res))}, ${q(say(fl, flUk))}, ${q(say(turn, turnUk))})`);
  items.push(`(${[`boss_${id}`, say(iname, iua), slot, typ, 'rare'].map(q).join(', ')}, ${lvl}, ${q(JSON.stringify(seed))}, ${q(only(name, ua))}, null, ${q(id)}, null)`);
  p.keep.forEach(([iname2, iua2, slot2, typ2, seed2], i) => {
    const flavor = i ? say(`A keepsake of ${p.name[0]}. Any monster there may carry one, but seldom.`, `Памʼятка з місця «${p.name[1]}». Її може мати будь-який тамтешній ворог, але рідко.`)
      : say(`Made and worn only around ${p.name[0]}; any monster there may drop it.`, `Таке роблять і носять лише тут: ${p.name[1]}. Може випасти з будь-якого тамтешнього ворога.`);
    items.push(`(${[`loc_${p.id}_${i + 1}`, say(iname2, iua2), slot2, typ2, i ? 'rare' : 'uncommon'].map(q).join(', ')}, ${p.level + (i ? 3 : 1)}, ${q(JSON.stringify(seed2))}, ${q(flavor)}, ${q(p.id)}, null, ${i ? 0.0075 : 0.02})`);
  });
}
const relics = RELICS.map(([id, name, nameUk, icon, kind, amount, fl, flUk], i) => `(${[id, say(name, nameUk), say(fl, flUk), kind].map(q).join(', ')}, ${amount}, ${q(icon)}, ${11 + i})`);
const paid = PLACES.map((p) => `(${[`hunt_${p.id}`, say(`Bounty: ${p.name[0]}`, `Винагорода: ${p.name[1]}`),
  say(`The merchants of Ashcross pay for a quiet night. Fifteen wins at ${p.name[0]}, counted on return.`, `Купці Попелохрестя платять за спокійну ніч. Пʼятнадцять перемог, місце «${p.name[1]}», рахують після повернення.`)].map(q).join(', ')}, ${p.level}, ${q(p.id)})`);
for (const p of PLACES) { const [id, lvl, name, ua] = p.boss;
  paid.push(`(${[`wanted_${id}`, say(`Wanted: ${name}`, `Розшук: ${ua}`), say(`${name} holds ${p.name[0]}. There is a price on that head, and Ashcross always pays. Look for the lair; do not go alone if you can help it.`, `Ворог: ${ua}, місце «${p.name[1]}». За цю голову призначено ціну, а Попелохрестя завжди платить. Шукайте лігво, і краще не йдіть самі.`)].map(q).join(', ')}, ${lvl}, ${q(id)})`); }

if (problems.length) { console.error(problems.join('\n')); process.exit(1); }

/** The Ukrainian rows that name something of the map (or those that do not). */
const rows = (named) => [...uk].filter(([, b]) => b.includes('{{') === named).map(([a, b]) => `(${q(a)}, ${q(b)})`).join(',\n');
const LOOT_FROM = { hh_ash_cellars: 'kp_wolf_pinewood', hh_ash_glass: 'kp_stagtower', hh_ash_stair: 'kp_greypeak' };
const BOSS_FROM = { nan_threepence: 'outlaw_captain_aveline', head_gardener: 'lord_gisela_the_pretender', last_lamplighter: 'white_silence' };
writeFileSync(new URL('../supabase/migrations/0253_kingdom_story.sql', import.meta.url), `-- v0.34.4: the kingdom story, levels 10 to 30. Generated by scripts/midstory.mjs; do not edit by hand.
--
-- The steward ran out of words at level 10, and nobody else had any: from there to 70 a hero had no story left, and the
-- "Next step" card had nothing to say. Heroes of Ashcross had no place to go either, for every land around the city is
-- level 36 and more (the nearest land of level 17 is 127 minutes away, through those).
-- 1. Every banner's steward has 11 more quests, one story each, from level 10 to 30: two of them are the choices of the
--    class ladder (subclass at 10, specialization at 20), the others lead to the kingdom's own lands, dungeons and rulers.
--    Auto-Battle beats each boss in them at the level its quest asks for, with every one of the eight classes.
--    A ring at 15, a necklace at 21 and an artifact at 30 are gifts of the crown, and two keepsakes come with them.
-- 2. Three hunting places in the land of Ashcross: the Toll Cellars (11-15), the Glass Gardens (16-21) and the Crater
--    Stair (22-30), each with four monsters, a boss and loot of its own, and bounties for them on the city's board.
-- Re-runnable.

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

create temp table tv_ms_place (id text primary key, name text, description text, lvl int, walk int) on commit drop;
create temp table tv_ms_mon (id text primary key, zone text, name text, lvl int, dmg text, resist jsonb, pack text, reach int, flavor text) on commit drop;
create temp table tv_ms_boss (id text primary key, zone text, name text, lvl int, dmg text, resist jsonb, flavor text, turn text) on commit drop;
create temp table tv_ms_loot (id text primary key, name text, slot text, typ text, rarity text, lvl int, seed jsonb, flavor text,
  zone_id text, monster_id text, chance numeric) on commit drop;
insert into tv_ms_place values
${places.join(',\n')};
insert into tv_ms_mon values
${mobs.join(',\n')};
insert into tv_ms_boss values
${bosses.join(',\n')};
insert into tv_ms_loot values
${items.join(',\n')};

-- ---------------------------------------------------------------- the places
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region)
select p.id, p.name, p.description, p.lvl, 18, 4310 + row_number() over (order by p.lvl), false, c.region
  from tv_ms_place p join public.zones c on c.id = 'ashcross' and c.city
on conflict (id) do update set name = excluded.name, description = excluded.description;
insert into public.zone_paths (a, b, seconds)
select 'ashcross', p.id, p.walk from tv_ms_place p
 where exists (select 1 from public.zones z where z.id = p.id)
   and not exists (select 1 from public.zone_paths x where (x.a = 'ashcross' and x.b = p.id) or (x.b = 'ashcross' and x.a = p.id));

-- Where each place stands in the land on the map (laid out by scripts/placegen.ts; saved spots are never moved).
insert into public.place_spots (key, region, dx, dy)
select v.key, v.region, v.dx, v.dy
  from (values ('hh_ash_cellars', 'ashcross_land', -1.524, -0.324), ('hh_ash_cellars:lair', 'ashcross_land', -1.285, -0.992),
               ('hh_ash_glass', 'ashcross_land', 0.821, -0.33), ('hh_ash_glass:lair', 'ashcross_land', 0.902, 0.375),
               ('hh_ash_stair', 'ashcross_land', 0.01, -1.194), ('hh_ash_stair:lair', 'ashcross_land', -0.651, -1.451)) v(key, region, dx, dy)
 where exists (select 1 from public.zones z where z.id = split_part(v.key, ':', 1))
on conflict (key) do nothing;

-- ---------------------------------------------------------------- the monsters
do $$ begin
  if exists (select 1 from (select id, zone from tv_ms_mon union all select id, zone from tv_ms_boss) m
               join public.monsters o on o.id = m.id and o.zone_id <> m.zone) then raise exception 'a monster id is taken'; end if;
end $$;
-- Health and attack are what the other monsters of that level have on average.
insert into public.monsters (id, zone_id, name, level, hp, atk, kind, flavor, dmg_type, resist, reach, move, traits, moves, move_every, pack, pack_max, pack_chance)
select m.id, m.zone, m.name, m.lvl, n.hp, n.atk, 'normal', m.flavor, m.dmg, m.resist, m.reach, 1, '{}', n.moves, 2, m.pack, 0, 0
  from tv_ms_mon m
  join (values (11, 1170, 82, '{bleed,pierce,windup}'::text[]), (12, 1320, 92, '{poison,pierce,windup,guard}'::text[]),
               (13, 1800, 98, '{flurry,pierce,windup}'::text[]), (15, 2500, 118, '{sunder,pierce,windup,rally}'::text[]),
               (16, 3000, 127, '{bleed,pierce,windup}'::text[]), (17, 3340, 145, '{flurry,pierce,windup,guard}'::text[]),
               (19, 4350, 170, '{sunder,pierce,windup,rally}'::text[]), (20, 4900, 188, '{burn,pierce,windup}'::text[]),
               (22, 7000, 215, '{burn,flurry,pierce,windup}'::text[]), (24, 9200, 245, '{sunder,bleed,pierce,windup}'::text[]),
               (26, 12000, 275, '{burn,barrier,pierce,windup}'::text[]), (28, 15500, 313, '{sunder,pierce,windup,guard}'::text[])) n(lvl, hp, atk, moves) on n.lvl = m.lvl
 where exists (select 1 from public.zones z where z.id = m.zone)
on conflict (id) do update set name = excluded.name, flavor = excluded.flavor;
-- The bosses fight like the rulers of their level.
insert into public.monsters
select (jsonb_populate_record(b, jsonb_build_object('id', m.id, 'zone_id', m.zone, 'name', m.name, 'level', m.lvl, 'flavor', m.flavor,
          'dmg_type', m.dmg, 'resist', m.resist, 'hp', n.hp, 'atk', n.atk, 'phase2', b.phase2 || jsonb_build_object('text', m.turn)))).*
  from tv_ms_boss m
  join (values ${Object.entries(BOSS_FROM).map(([id, from]) => `(${q(id)}, ${q(from)}, ${{ nan_threepence: '2740, 73', head_gardener: '5050, 105', last_lamplighter: '10650, 176' }[id]})`).join(', ')}) n(id, twin, hp, atk) on n.id = m.id
  join public.monsters b on b.id = n.twin
 where exists (select 1 from public.zones z where z.id = m.zone)
on conflict (id) do update set name = excluded.name, flavor = excluded.flavor;

-- ---------------------------------------------------------------- the loot (as in v0.34.2)
insert into public.zone_loot (zone_id, item_id, chance)
select v.id, zl.item_id, zl.chance
  from (values ${Object.entries(LOOT_FROM).map(([a, b]) => `(${q(a)}, ${q(b)})`).join(', ')}) v(id, twin)
  join public.zone_loot zl on zl.zone_id = v.twin and zl.item_id not like 'loc\\_%'
 where exists (select 1 from public.zones z where z.id = v.id)
on conflict (zone_id, item_id) do nothing;
do $$
declare r record; t public.item_templates; base public.item_templates;
begin
  for r in select * from tv_ms_loot u where not exists (select 1 from public.item_templates i where i.id = u.id) order by lvl, id loop
    base := null;
    if r.typ <> '' then
      select it.* into base from public.item_templates it
       where it.slot = r.slot and it.rarity = 'trash'
         and coalesce(it.wtype, it.armor_type, '') = r.typ
         and exists (select 1 from public.shop_stock s where s.item_id = it.id)
       order by (it.min_level <= r.lvl) desc, abs(it.min_level - r.lvl), it.id limit 1;
      if base.id is null then raise exception 'no plain % %', r.slot, r.typ; end if;
    end if;
    t := jsonb_populate_record(coalesce(base, null::public.item_templates),
      jsonb_build_object('id', r.id, 'name', r.name, 'slot', r.slot, 'rarity', r.rarity, 'min_level', r.lvl,
        'flavor', r.flavor, 'str', 0, 'dex', 0, 'agi', 0, 'intellect', 0, 'spirit', 0, 'vit', 0, 'resolve', 0,
        'atk', coalesce(base.atk, 0), 'def', coalesce(base.def, 0), 'value', 1)
      || case when base.id is null then jsonb_build_object('speed', 0, 'capacity', 0, 'belt_uses', 0, 'belt_carry', 0,
             'mount_speed', 0, 'req_str', 0, 'req_agi', 0, 'req_int', 0, 'req_dex', 0, 'spell_power', 0, 'ammo', 0,
             'prof_level', 0, 'spikes', 0, 'res_capacity', 0, 'mods', '{}'::jsonb) else '{}'::jsonb end
      || (select coalesce(jsonb_object_agg(key, value::int), '{}'::jsonb) from jsonb_each_text(r.seed)));
    insert into public.item_templates select t.* on conflict (id) do nothing;
    perform public.named_item_fit(r.id);
    update public.item_templates set value = greatest(1, round(value * 0.7)) where id = r.id;
  end loop;
end $$;
insert into public.monster_loot (monster_id, item_id, chance)
select l.monster_id, l.id, l.chance from tv_ms_loot l join public.monsters m on m.id = l.monster_id
on conflict (monster_id, item_id) do nothing;
insert into public.zone_loot (zone_id, item_id, chance)
select l.zone_id, l.id, l.chance from tv_ms_loot l join public.zones z on z.id = l.zone_id
on conflict (zone_id, item_id) do nothing;

-- ---------------------------------------------------------------- bounties for the three places
insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, land)
select b.id, 'board', b.title, b.intro, greatest(1, b.lvl - case when b.id like 'wanted%' then 2 else 1 end),
       case when b.id like 'wanted%' then 'kill' else 'zone' end, b.target, case when b.id like 'wanted%' then 1 else 15 end, b.lvl,
       public.quest_gold('zone', case when b.id like 'wanted%' then 1 else 15 end, b.lvl, b.id like 'wanted%'),
       public.quest_xp('zone', case when b.id like 'wanted%' then 1 else 15 end, b.lvl, b.id like 'wanted%'), true, 100 + b.lvl, 'ashcross_land'
  from (values
${paid.join(',\n')}
  ) b(id, title, intro, lvl, target)
on conflict (id) do update set title = excluded.title, intro = excluded.intro;

-- ---------------------------------------------------------------- the story
insert into public.story_relics (id, name, flavor, kind, amount, icon, sort) values
${relics.join(',\n')}
on conflict (id) do nothing;
insert into public.quests (id, npc, title, intro, min_level, requires, kind, target, need, target_level, reward_gold, reward_xp, reward_item, reward_relic, reward_qty, repeatable, sort)
select n.id, 'steward', n.title, n.intro, n.lvl, n.req, n.kind, n.target, n.need, n.lvl,
       round(public.fight_income(n.lvl) * n.gold / 10) * 10, round(public.xp_to_next(n.lvl) * n.xp / 50) * 50, n.item, n.relic, case when n.item is null then 0 else 1 end, false, n.sort
  from (values
${quests.join(',\n')}
  ) n(id, title, intro, lvl, kind, target, need, xp, gold, item, relic, sort, req)
on conflict (id) do update set title = excluded.title, intro = excluded.intro, min_level = excluded.min_level, requires = excluded.requires,
  kind = excluded.kind, target = excluded.target, need = excluded.need, target_level = excluded.target_level, reward_gold = excluded.reward_gold,
  reward_xp = excluded.reward_xp, reward_item = excluded.reward_item, reward_relic = excluded.reward_relic, sort = excluded.sort;

-- Proctor Varian (the Buried Archive, a story boss of Sunreach) healed faster than a bard could wound him: 6 of 16 fights
-- won at level 23. Without his regrowth and with a tenth less health it is 15 of 16, and every other class still wins.
update public.monsters set hp = 7060, traits = array_remove(traits, 'regrowth') where id = 'dg_buried_archive_4_g' and hp = 7844;

-- The steward names the next task six levels ahead (two before): the last two quests are four levels apart.
select pg_temp.patch('public.get_city_state_core()', 'or (q.min_level <= c.level + 2 and not (q.id like',
  'or (q.min_level <= c.level + case when q.npc = ''steward'' then 6 else 2 end /* v0344 */ and not (q.id like');

-- "Choose a subclass" and "choose a specialization" are done by choosing, or were done before the quest was taken.
select pg_temp.patch('public.quest_state_check(uuid)', 'or (q.target = ''side'' and c.side is not null)',
  'or (q.target = ''side'' and c.side is not null)
          or (q.target = ''role'' and c.role is not null) or (q.target = ''spec'' and c.subclass is not null) /* v0344 */');
select pg_temp.patch('public.choose_role(text)', '  perform public.write_log(c.id, ''level'', format(''You took the path of the %s.'', r.name));',
  '  perform public.write_log(c.id, ''level'', format(''You took the path of the %s.'', r.name));
  perform public.quest_state_check(c.id);   -- v0344');
select pg_temp.patch('public.choose_subclass(text)', '  perform public.choose_subclass_core(p_subclass);',
  '  perform public.choose_subclass_core(p_subclass);
  perform public.quest_state_check(c.id);   -- v0344');

-- ---------------------------------------------------------------- Ukrainian (content is keyed by the English text)
-- {{Name}} is a name the map already has: it takes that name's translation, or stays English where there is none yet.
create function pg_temp.names(p_lang text, t text) returns text language plpgsql as $$
declare m text;
begin
  for m in select distinct x[1] from regexp_matches(t, '\\{\\{([^}]+)\\}\\}', 'g') x loop
    t := replace(t, '{{' || m || '}}', coalesce((select tr.text from public.translations tr
           where tr.lang = p_lang and tr.section = 'content' and tr.key = m and tr.text <> ''), m));
  end loop;
  return t;
end $$;
do $$
declare l text; n int;
begin
  for l in select code from public.languages where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%' loop
    -- The names and texts of this file first: the quests speak of them.
    with t(k, uk) as (values
${rows(false)}
    ), a as (
      insert into public.translations (lang, section, key, text, source, updated_by)
      select l, 'content', t.k, t.uk, t.k, 'v0.34.4 migration' from t
      on conflict (lang, section, key) do nothing returning 1)
    select count(*) into n from a;
    -- Then the texts that name places and monsters.
    with t(k, uk) as (values
${rows(true)}
    )
    insert into public.translations (lang, section, key, text, source, updated_by)
    select l, 'content', t.k, pg_temp.names(l, t.uk), t.k, 'v0.34.4 migration' from t
    on conflict (lang, section, key) do nothing;
    update public.languages set rev = rev + 1, updated_at = now() where code = l;
  end loop;
end $$;

notify pgrst, 'reload schema';
`);
console.log(`${quests.length} quests, ${PLACES.length} places, ${mobs.length + bosses.length} monsters, ${items.length} items, ${uk.size} texts`);
