-- v0.21.1 (level 70, stage 1 of 8): the level cap rises from 40 to 70.
--
-- Levels 1-40 stay exactly as they were: the XP curve, attribute points, passive points, branch points and skill
-- points keep their formulas and simply run on to 70. What changes:
--   * max_level() = 70; give_xp levels up to it. Heroes sitting at 40 keep their banked XP and start toward 41.
--   * Skill sockets: a 4th at level 50 and a 5th at 65 (3 at 35 as before).
--   * Skill slots: 10 at 40 as before, an 11th at 50 and a 12th at 60.
--   * Tiers 8-10 for everything that has tiers: level_tier() gives tier 8 from level 42, 9 from 52, 10 from 62;
--     all 10 material kinds get tiers 8-10 (raw, refined and essence) with refining, fusing, splitting and herb
--     transmuting; every tool kind gets tiers 8-10. Profession needs by tier: 60 / 70 / 80 (gear and tools) and
--     36 / 42 / 48 (material refining), continuing the old steps.
-- Gathering spots, monsters, gear and shops for levels 41-70 come with the world stages. Re-runnable.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- The cap
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.max_level() returns int language sql immutable as $$ select 70 $$;
grant execute on function public.max_level() to anon, authenticated;

select pg_temp.patch('public.give_xp_v0206(uuid, integer)'::regprocedure,
  $a$while c.level < 40 and$a$, $b$while c.level < public.max_level() and$b$);
select pg_temp.patch('public.give_xp_v0206(uuid, integer)'::regprocedure,
  $a$if c.level >= 40 then c.xp := least(c.xp, public.xp_to_next(40)); end if;$a$,
  $b$if c.level >= public.max_level() then c.xp := least(c.xp, public.xp_to_next(public.max_level())); end if;$b$);

-- Sockets and slots past 40.
create or replace function public.skill_sockets(lvl integer) returns integer language sql immutable as $$
  select case when lvl >= 65 then 5 when lvl >= 50 then 4 when lvl >= 35 then 3 when lvl >= 20 then 2 when lvl >= 10 then 1 else 0 end
$$;
create or replace function public.skill_slots(lvl integer) returns integer language sql immutable as $$
  select case when lvl >= 60 then 12 when lvl >= 50 then 11 else least(10, 2 + greatest(0, lvl) / 5) end
$$;

-- ---------------------------------------------------------------------------------------------------------------
-- Tiers 8-10
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.level_tier(p_level integer) returns integer language sql immutable as $$
  select 1 + (p_level >= 5)::int + (p_level >= 10)::int + (p_level >= 15)::int + (p_level >= 20)::int + (p_level >= 25)::int
           + (p_level >= 30)::int + (p_level >= 42)::int + (p_level >= 52)::int + (p_level >= 62)::int
$$;

create or replace function public.prof_need(p_tier integer) returns integer language sql immutable as $$
  select (array[0, 5, 10, 20, 30, 40, 50, 60, 70, 80])[least(10, greatest(1, p_tier))]
$$;

-- Tier 7 gatherers keep full XP up to 100 until tier 8 places exist (world stage); tier 10 always to 100.
create or replace function public.gather_xp_cap(p_tier integer) returns integer language sql immutable as $$
  select case when p_tier >= 7 then 100 else public.prof_need(p_tier + 1) + 10 end
$$;

alter table public.resources drop constraint if exists resources_tier_check;
alter table public.resources add constraint resources_tier_check check (tier between 1 and 10);

insert into public.resources (id, name, kind, tier, value, sort)
select k.kind || '_' || t.n, k.names[t.n - 7], k.kind, t.n,
       (select r.value from public.resources r where r.id = k.kind || '_7') * power(2, t.n - 7)::int,
       (select r.sort from public.resources r where r.id = k.kind || '_7') + (t.n - 7)
  from generate_series(8, 10) t(n)
  cross join (values
    ('ore',     array['Duskiron Ore', 'Skyforge Ore', 'Heartstone Ore']),
    ('gem',     array['Abyssal Opal', 'Stormheart Ruby', 'Heartstone Shard']),
    ('wood',    array['Ghostbark Log', 'Skyroot Log', 'Heartwood Log']),
    ('herb',    array['Duskbloom', 'Skyreed', 'Heartvine']),
    ('hide',    array['Wyrm Hide', 'Titan Hide', 'Heartbeast Hide']),
    ('ingot',   array['Duskiron Ingot', 'Skyforge Ingot', 'Heartstone Ingot']),
    ('cutgem',  array['Cut Abyssal Opal', 'Cut Stormheart Ruby', 'Cut Heartstone']),
    ('plank',   array['Ghostbark Plank', 'Skyroot Plank', 'Heartwood Plank']),
    ('leather', array['Wyrm Leather', 'Titan Leather', 'Heartbeast Leather']),
    ('essence', array['Void Essence', 'Celestial Essence', 'Heartstone Essence'])
  ) k(kind, names)
on conflict (id) do nothing;

-- Refining tiers 8-10: copy the tier 7 recipe of each kind, inputs one tier up, gold +8 a tier, need +6 a tier.
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select regexp_replace(r.id, '_7$', '_' || t.n),
       (select name from public.resources where id = regexp_replace(r.out_id, '_7$', '_' || t.n)),
       r.kind, r.out_kind, regexp_replace(r.out_id, '_7$', '_' || t.n), r.out_qty,
       (select jsonb_object_agg(regexp_replace(k, '_\d+$', '_' || (t.n - 7 + substring(k from '_(\d+)$')::int)), v)
          from jsonb_each(r.inputs) e(k, v)),
       r.gold + 8 * (t.n - 7), t.n, r.sort + 10 * (t.n - 7), r.prof, r.prof_level + 6 * (t.n - 7), r.station
  from public.recipes r cross join generate_series(8, 10) t(n)
 where r.kind = 'material' and r.tier = 7 and r.id !~ '^r_essence_down_'
on conflict (id) do nothing;
-- Fuse names say what goes in ("Fuse Primal Essence" makes Void Essence).
update public.recipes r set name = 'Fuse ' || (select name from public.resources where id = 'essence_' || (r.tier - 1))
 where r.id ~ '^r_essence_up_(8|9|10)$';
update public.recipes r set name = 'Transmute ' || (select name from public.resources where id = 'herb_' || r.tier)
 where r.id ~ '^r_transmute_herb_(8|9|10)$';
-- Splitting one down: tier 7 to 9 (essence_down_N makes tier N from tier N+1).
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_essence_down_' || t, 'Split ' || (select name from public.resources where id = 'essence_' || (t + 1)), 'material', 'resource',
       'essence_' || t, 2, jsonb_build_object('essence_' || (t + 1), 1), 4 * t, t, 150 + t, 'enchanting', 0, 'arcane'
  from generate_series(7, 9) t
on conflict (id) do nothing;

-- Tools tiers 8-10: copy each tier 7 tool, metal name swapped, value x2 a tier, strength need +5 a tier.
insert into public.item_templates
select (jsonb_populate_record(null::public.item_templates, to_jsonb(t) || jsonb_build_object(
          'id', regexp_replace(t.id, '_7$', '_' || n),
          'name', replace(t.name, 'Thornheart', (array['Duskiron', 'Skyforge', 'Heartstone'])[n - 7]),
          'tool_tier', n, 'value', t.value * power(2, n - 7)::int, 'prof_level', public.prof_need(n),
          'req_str', case when t.req_str > 0 then t.req_str + 5 * (n - 7) else 0 end,
          'req_agi', case when t.req_agi > 0 then t.req_agi + 5 * (n - 7) else 0 end,
          'req_int', case when t.req_int > 0 then t.req_int + 5 * (n - 7) else 0 end,
          'req_dex', case when t.req_dex > 0 then t.req_dex + 5 * (n - 7) else 0 end))).*
  from public.item_templates t cross join generate_series(8, 10) n
 where t.slot = 'tool' and t.tool_tier = 7 and t.id ~ '_7$'
on conflict (id) do nothing;

insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select regexp_replace(r.id, '_7$', '_' || n),
       (select name from public.item_templates where id = regexp_replace(r.out_id, '_7$', '_' || n)),
       r.kind, r.out_kind, regexp_replace(r.out_id, '_7$', '_' || n), r.out_qty,
       (select jsonb_object_agg(regexp_replace(k, '_7$', '_' || n), v) from jsonb_each(r.inputs) e(k, v)),
       r.gold * power(2, n - 7)::int, n, r.sort + 3 * (n - 7), r.prof, public.prof_need(n), r.station
  from public.recipes r cross join generate_series(8, 10) n
 where r.kind = 'tool' and r.tier = 7 and r.out_id ~ '_7$'
   and exists (select 1 from public.item_templates i where i.id = regexp_replace(r.out_id, '_7$', '_' || n))
on conflict (id) do nothing;

-- Runes may now ask for essence up to tier 10.
select pg_temp.patch('public.rune_combine(bigint)'::regprocedure,
  $a$'essence_' || least(7, r.rank + 1)$a$, $b$'essence_' || least(10, r.rank + 1)$b$);
select pg_temp.patch('public.rune_state()'::regprocedure,
  $a$'tier', least(7, r.rank + 1)$a$, $b$'tier', least(10, r.rank + 1)$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- Ukrainian and Russian for the new names and texts (rows an admin already wrote are kept; Ukrainian goes to
-- whichever language is Ukrainian, nothing is created if there is none). Generated by a one-off script.
-- ---------------------------------------------------------------------------------------------------------------
with t(en, uk, ru) as (values
  ('Duskiron Carpenter''s Saw', 'Теслярська пилка з сутінкового заліза', 'Плотницкая пила из сумрачного железа'),
  ('Duskiron Enchanter''s Rod', 'Жезл зачаровувача з сутінкового заліза', 'Жезл зачарователя из сумрачного железа'),
  ('Duskiron Gem Chisel', 'Різець гранувальника з сутінкового заліза', 'Резец гранильщика из сумрачного железа'),
  ('Duskiron Mortar and Pestle', 'Ступка з товкачиком з сутінкового заліза', 'Ступка с пестиком из сумрачного железа'),
  ('Duskiron Pickaxe', 'Кайло з сутінкового заліза', 'Кирка из сумрачного железа'),
  ('Duskiron Sickle', 'Серп з сутінкового заліза', 'Серп из сумрачного железа'),
  ('Duskiron Skinning Knife', 'Ніж для білування з сутінкового заліза', 'Свежевальный нож из сумрачного железа'),
  ('Duskiron Smithing Hammer', 'Ковальський молот з сутінкового заліза', 'Кузнечный молот из сумрачного железа'),
  ('Duskiron Tailor''s Needle', 'Кравецька голка з сутінкового заліза', 'Портновская игла из сумрачного железа'),
  ('Duskiron Tanner''s Knife', 'Ніж кушніра з сутінкового заліза', 'Нож кожевника из сумрачного железа'),
  ('Duskiron Woodaxe', 'Сокира лісоруба з сутінкового заліза', 'Топор лесоруба из сумрачного железа'),
  ('Skyforge Carpenter''s Saw', 'Теслярська пилка з небесної сталі', 'Плотницкая пила из небесной стали'),
  ('Skyforge Enchanter''s Rod', 'Жезл зачаровувача з небесної сталі', 'Жезл зачарователя из небесной стали'),
  ('Skyforge Gem Chisel', 'Різець гранувальника з небесної сталі', 'Резец гранильщика из небесной стали'),
  ('Skyforge Mortar and Pestle', 'Ступка з товкачиком з небесної сталі', 'Ступка с пестиком из небесной стали'),
  ('Skyforge Pickaxe', 'Кайло з небесної сталі', 'Кирка из небесной стали'),
  ('Skyforge Sickle', 'Серп з небесної сталі', 'Серп из небесной стали'),
  ('Skyforge Skinning Knife', 'Ніж для білування з небесної сталі', 'Свежевальный нож из небесной стали'),
  ('Skyforge Smithing Hammer', 'Ковальський молот з небесної сталі', 'Кузнечный молот из небесной стали'),
  ('Skyforge Tailor''s Needle', 'Кравецька голка з небесної сталі', 'Портновская игла из небесной стали'),
  ('Skyforge Tanner''s Knife', 'Ніж кушніра з небесної сталі', 'Нож кожевника из небесной стали'),
  ('Skyforge Woodaxe', 'Сокира лісоруба з небесної сталі', 'Топор лесоруба из небесной стали'),
  ('Heartstone Carpenter''s Saw', 'Теслярська пилка з серцекаменю', 'Плотницкая пила из сердцекамня'),
  ('Heartstone Enchanter''s Rod', 'Жезл зачаровувача з серцекаменю', 'Жезл зачарователя из сердцекамня'),
  ('Heartstone Gem Chisel', 'Різець гранувальника з серцекаменю', 'Резец гранильщика из сердцекамня'),
  ('Heartstone Mortar and Pestle', 'Ступка з товкачиком з серцекаменю', 'Ступка с пестиком из сердцекамня'),
  ('Heartstone Pickaxe', 'Кайло з серцекаменю', 'Кирка из сердцекамня'),
  ('Heartstone Sickle', 'Серп з серцекаменю', 'Серп из сердцекамня'),
  ('Heartstone Skinning Knife', 'Ніж для білування з серцекаменю', 'Свежевальный нож из сердцекамня'),
  ('Heartstone Smithing Hammer', 'Ковальський молот з серцекаменю', 'Кузнечный молот из сердцекамня'),
  ('Heartstone Tailor''s Needle', 'Кравецька голка з серцекаменю', 'Портновская игла из сердцекамня'),
  ('Heartstone Tanner''s Knife', 'Ніж кушніра з серцекаменю', 'Нож кожевника из сердцекамня'),
  ('Heartstone Woodaxe', 'Сокира лісоруба з серцекаменю', 'Топор лесоруба из сердцекамня'),
  ('Duskiron Ore', 'Сутінкова залізна руда', 'Сумрачная железная руда'),
  ('Skyforge Ore', 'Руда небесної сталі', 'Руда небесной стали'),
  ('Heartstone Ore', 'Руда серцекаменю', 'Руда сердцекамня'),
  ('Duskiron Ingot', 'Злиток сутінкового заліза', 'Слиток сумрачного железа'),
  ('Skyforge Ingot', 'Злиток небесної сталі', 'Слиток небесной стали'),
  ('Heartstone Ingot', 'Злиток серцекаменю', 'Слиток сердцекамня'),
  ('Abyssal Opal', 'Безодній опал', 'Бездонный опал'),
  ('Stormheart Ruby', 'Рубін грозового серця', 'Рубин грозового сердца'),
  ('Heartstone Shard', 'Уламок серцекаменю', 'Осколок сердцекамня'),
  ('Cut Abyssal Opal', 'Огранований безодній опал', 'Огранённый бездонный опал'),
  ('Cut Stormheart Ruby', 'Огранований рубін грозового серця', 'Огранённый рубин грозового сердца'),
  ('Cut Heartstone', 'Огранований серцекамінь', 'Огранённый сердцекамень'),
  ('Ghostbark Log', 'Колода примарної кори', 'Бревно призрачной коры'),
  ('Skyroot Log', 'Колода небесного кореня', 'Бревно небесного корня'),
  ('Heartwood Log', 'Колода серцевини', 'Бревно сердцевины'),
  ('Ghostbark Plank', 'Дошка примарної кори', 'Доска призрачной коры'),
  ('Skyroot Plank', 'Дошка небесного кореня', 'Доска небесного корня'),
  ('Heartwood Plank', 'Дошка серцевини', 'Доска сердцевины'),
  ('Duskbloom', 'Сутінковий цвіт', 'Сумрачный цвет'),
  ('Skyreed', 'Небесна очеретина', 'Небесный тростник'),
  ('Heartvine', 'Серцева лоза', 'Сердечная лоза'),
  ('Wyrm Hide', 'Шкура змія', 'Шкура змия'),
  ('Titan Hide', 'Шкура титана', 'Шкура титана'),
  ('Heartbeast Hide', 'Шкура звіра-серця', 'Шкура зверя-сердца'),
  ('Wyrm Leather', 'Шкіра змія', 'Кожа змия'),
  ('Titan Leather', 'Шкіра титана', 'Кожа титана'),
  ('Heartbeast Leather', 'Шкіра звіра-серця', 'Кожа зверя-сердца'),
  ('Void Essence', 'Есенція порожнечі', 'Эссенция пустоты'),
  ('Celestial Essence', 'Небесна есенція', 'Небесная эссенция'),
  ('Heartstone Essence', 'Есенція серцекаменю', 'Эссенция сердцекамня'),
  ('Fuse Primal Essence', 'Сплавити: Первісна есенція', 'Сплавить: Первозданная эссенция'),
  ('Fuse Void Essence', 'Сплавити: Есенція порожнечі', 'Сплавить: Эссенция пустоты'),
  ('Fuse Celestial Essence', 'Сплавити: Небесна есенція', 'Сплавить: Небесная эссенция'),
  ('Split Void Essence', 'Розділити: Есенція порожнечі', 'Разделить: Эссенция пустоты'),
  ('Split Celestial Essence', 'Розділити: Небесна есенція', 'Разделить: Небесная эссенция'),
  ('Split Heartstone Essence', 'Розділити: Есенція серцекаменю', 'Разделить: Эссенция сердцекамня'),
  ('Transmute Duskbloom', 'Трансмутація: Сутінковий цвіт', 'Трансмутация: Сумрачный цвет'),
  ('Transmute Skyreed', 'Трансмутація: Небесна очеретина', 'Трансмутация: Небесный тростник'),
  ('Transmute Heartvine', 'Трансмутація: Серцева лоза', 'Трансмутация: Сердечная лоза')
), langs(code, col) as (
  select code, 'uk' from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
  union select code, 'ru' from public.languages where code = 'ru'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.en, case l.col when 'uk' then t.uk else t.ru end, t.en, 'v0.21.1 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

with t(en, uk, ru) as (values
  ('Each level gives <strong>5 stat points</strong> and fully heals you. The level cap is 70, and every level takes longer than the one before.', 'Кожен рівень дає <strong>5 очок характеристик</strong> і повністю лікує. Межа рівня — 70, і кожен рівень триває довше за попередній.', 'Каждый уровень даёт <strong>5 очков характеристик</strong> и полностью лечит. Предел уровня — 70, и каждый уровень дольше предыдущего.'),
  ('+ 100 XP: 140 at level 1, about 2,300 at level 5, 12,700 at level 10, 71,700 at level 20, 197,000 at level 30, 380,000 at level 39, 707,000 at level 50 and 1.58 million at level 69. The road to level 40 is about 4.4 million XP, and to level 70 about 32 million. The level table is under Tables & numbers.', '+ 100 досвіду: 140 на 1 рівні, близько 2 300 на 5, 12 700 на 10, 71 700 на 20, 197 000 на 30, 380 000 на 39, 707 000 на 50 і 1,58 мільйона на 69. Дорога до 40 рівня — близько 4,4 мільйона досвіду, до 70 — близько 32 мільйонів. Таблиця рівнів — у розділі «Таблиці й числа».', '+ 100 опыта: 140 на 1 уровне, около 2 300 на 5, 12 700 на 10, 71 700 на 20, 197 000 на 30, 380 000 на 39, 707 000 на 50 и 1,58 миллиона на 69. Путь до 40 уровня — около 4,4 миллиона опыта, до 70 — около 32 миллионов. Таблица уровней — в разделе «Таблицы и числа».'),
  ('10 skill slots, 48 passive points, 11 branch points, 24 skill points.', '10 слотів умінь, 48 пасивних очок, 11 очок гілки, 24 очки умінь.', '10 слотов умений, 48 пассивных очков, 11 очков ветви, 24 очка умений.'),
  ('Level 42', 'Рівень 42', 'Уровень 42'),
  ('Tier 8 gear and materials (tier 9 from 52, tier 10 from 62).', 'Спорядження й матеріали 8 ступеня (9 ступінь — з 52, 10 — з 62).', 'Снаряжение и материалы 8 ступени (9 ступень — с 52, 10 — с 62).'),
  ('Level 50', 'Рівень 50', 'Уровень 50'),
  ('A 4th Sigil socket in every skill. 11th skill slot.', '4-те гніздо для Сигіли в кожному вмінні. 11-й слот умінь.', '4-е гнездо для Сигилы в каждом умении. 11-й слот умений.'),
  ('Level 60', 'Рівень 60', 'Уровень 60'),
  ('12th skill slot.', '12-й слот умінь.', '12-й слот умений.'),
  ('Level 65', 'Рівень 65', 'Уровень 65'),
  ('A 5th Sigil socket in every skill.', '5-те гніздо для Сигіли в кожному вмінні.', '5-е гнездо для Сигилы в каждом умении.'),
  ('Level 70', 'Рівень 70', 'Уровень 70'),
  ('The level cap. 12 skill slots, 84 passive points, 21 branch points, 42 skill points.', 'Межа рівня. 12 слотів умінь, 84 пасивні очки, 21 очко гілки, 42 очки умінь.', 'Предел уровня. 12 слотов умений, 84 пассивных очка, 21 очко ветви, 42 очка умений.'),
  ('<strong>Sockets</strong>: every skill has 1 socket from level 10, 2 from level 20, 3 from level 35, 4 from level 50 and 5 from level 65. Tap a skill in your loadout on the Skills tab to fill them. Changes are free whenever you are not fighting.', '<strong>Гнізда</strong>: кожне вміння має 1 гніздо з 10 рівня, 2 — з 20, 3 — з 35, 4 — з 50 і 5 — з 65. Торкніться вміння в наборі на вкладці «Уміння», щоб заповнити їх. Зміни безкоштовні, коли ви не в бою.', '<strong>Гнёзда</strong>: у каждого умения 1 гнездо с 10 уровня, 2 — с 20, 3 — с 35, 4 — с 50 и 5 — с 65. Нажмите на умение в наборе на вкладке «Умения», чтобы заполнить их. Изменения бесплатны, когда вы не в бою.'),
  ('The road to seventy', 'Дорога до сімдесяти', 'Дорога к семидесяти'),
  ('The level cap rises from 40 to 70. Heroes at level 40 keep the XP they banked and start toward 41 right away. Levels 1 to 40 work exactly as before; the XP curve, attribute points, passive points, branch points and skill points simply carry on to 70.', 'Межа рівня зростає з 40 до 70. Герої 40 рівня зберігають накопичений досвід і одразу рухаються до 41. Рівні 1–40 працюють точно як раніше; крива досвіду, очки характеристик, пасивні очки, очки гілки та очки умінь просто тривають до 70.', 'Предел уровня растёт с 40 до 70. Герои 40 уровня сохраняют накопленный опыт и сразу идут к 41. Уровни 1–40 работают точно как раньше; кривая опыта, очки характеристик, пассивные очки, очки ветви и очки умений просто продолжаются до 70.'),
  ('Skills get a 4th Sigil socket at level 50 and a 5th at level 65. The loadout gets an 11th skill slot at level 50 and a 12th at level 60.', 'Уміння отримують 4-те гніздо для Сигіли на 50 рівні та 5-те на 65. Набір отримує 11-й слот умінь на 50 рівні та 12-й на 60.', 'Умения получают 4-е гнездо для Сигилы на 50 уровне и 5-е на 65. Набор получает 11-й слот умений на 50 уровне и 12-й на 60.'),
  ('Tiers 8, 9 and 10 for everything that has tiers: from level 42, 52 and 62. Every material gets three new tiers (Duskiron, Skyforge and Heartstone ore and ingots, Abyssal Opal, Stormheart Ruby and Heartstone gems, Ghostbark, Skyroot and Heartwood timber, Duskbloom, Skyreed and Heartvine, Wyrm, Titan and Heartbeast hides and leather, Void, Celestial and Heartstone Essence), with refining, fusing, splitting and herb transmuting. Every tool comes in Duskiron, Skyforge and Heartstone.', 'Ступені 8, 9 і 10 для всього, що має ступені: з 42, 52 і 62 рівня. Кожен матеріал отримує три нові ступені (руда й злитки сутінкового заліза, небесної сталі та серцекаменю; безодній опал, рубін грозового серця й уламок серцекаменю; деревина примарної кори, небесного кореня й серцевини; сутінковий цвіт, небесна очеретина й серцева лоза; шкури й шкіра змія, титана та звіра-серця; есенції порожнечі, небесна й серцекаменю), з переробкою, сплавленням, розділенням і трансмутацією трав. Кожен інструмент тепер є із сутінкового заліза, небесної сталі та серцекаменю.', 'Ступени 8, 9 и 10 для всего, у чего есть ступени: с 42, 52 и 62 уровня. Каждый материал получает три новые ступени (руда и слитки сумрачного железа, небесной стали и сердцекамня; бездонный опал, рубин грозового сердца и осколок сердцекамня; древесина призрачной коры, небесного корня и сердцевины; сумрачный цвет, небесный тростник и сердечная лоза; шкуры и кожа змия, титана и зверя-сердца; эссенции пустоты, небесная и сердцекамня), с переработкой, сплавлением, разделением и трансмутацией трав. Каждый инструмент теперь есть из сумрачного железа, небесной стали и сердцекамня.'),
  ('Professions reach the new tiers at 60, 70 and 80 for gear and tools, and at 36, 42 and 48 for refining materials. The guide''s tables now run to level 70 and tier 10.', 'Професії відкривають нові ступені на 60, 70 і 80 для спорядження та інструментів і на 36, 42 і 48 для переробки матеріалів. Таблиці посібника тепер сягають 70 рівня й 10 ступеня.', 'Профессии открывают новые ступени на 60, 70 и 80 для снаряжения и инструментов и на 36, 42 и 48 для переработки материалов. Таблицы руководства теперь доходят до 70 уровня и 10 ступени.'),
  ('This is the first step of the road to level 70. The new lands, monsters, gear, skills and tree nodes for levels 41 to 70 come in the next updates.', 'Це перший крок на шляху до 70 рівня. Нові землі, чудовиська, спорядження, уміння та вузли дерева для рівнів 41–70 з’являться в наступних оновленнях.', 'Это первый шаг на пути к 70 уровню. Новые земли, чудовища, снаряжение, умения и узлы дерева для уровней 41–70 появятся в следующих обновлениях.')
), langs(code, col) as (
  select code, 'uk' from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
  union select code, 'ru' from public.languages where code = 'ru'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.en, case l.col when 'uk' then t.uk else t.ru end, t.en, 'v0.21.1 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

