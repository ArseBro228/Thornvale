-- v0.44.1: a storage place for each kind of ammunition: a quiver for arrows, a bolt pouch, a shot bag.
--
-- * They are gear of the slot 'holder', worn in holder_arrow, holder_bolt and holder_shot, 18 tiers each, made at the
--   Ranged Workshop with Leatherworking and sold between players like any gear.
-- * Without one a hero carries 500 of a kind; a worn one raises that (up to 10,000) and gives a small bonus while its kind
--   is shot: a quiver crit, a bolt pouch ignored armor, a shot bag stun.
-- * The limit stops crafting and buying. Nothing a hero owns is taken away, and what arrives some other way still goes in.
-- * The ammunition loses the container words from its names: "Quiver of Rough Arrows" is "Rough Arrows".
--
-- It runs in one transaction and may be run again. The numbers are guesses to tune.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------------------------------------
-- 1. What locks tables (first, because everything below needs the new columns)
-- ------------------------------------------------------------------------------------------------
do $$
declare n int := 0;
begin
  loop
    begin
      lock table public.item_templates, public.inventory in access exclusive mode nowait;
      exit;
    exception when lock_not_available then
      n := n + 1;
      if n > 300 then raise exception 'The game was busy all the time. Nothing was changed: try again in a quieter moment'; end if;
      perform pg_sleep(0.1);
    end;
  end loop;
end $$;
alter table public.item_templates add column if not exists holds int;
alter table public.item_templates add column if not exists perk numeric;
alter table public.item_templates drop constraint if exists item_templates_slot_check;
alter table public.item_templates add constraint item_templates_slot_check check (slot in ('weapon', 'shield', 'arrows', 'head', 'shoulders',
  'chest', 'hands', 'legs', 'feet', 'ring', 'necklace', 'artifact', 'backpack', 'tome', 'belt', 'mount', 'tool', 'camp', 'holder'));
alter table public.inventory drop constraint if exists inventory_equip_slot_check;
alter table public.inventory add constraint inventory_equip_slot_check check (equip_slot in ('head', 'shoulders', 'chest', 'hands', 'legs',
  'feet', 'ring1', 'ring2', 'necklace', 'artifact', 'hand1', 'hand2', 'backpack', 'belt', 'mount', 'tool_pick', 'tool_axe', 'tool_sickle',
  'tool_skinknife', 'tool_hammer', 'tool_saw', 'tool_knife', 'tool_needle', 'tool_mortar', 'tool_chisel', 'tool_rod', 'tool_fishrod',
  'tool_cookpot', 'camp_bedroll', 'camp_tent', 'camp_spit', 'camp_cauldron', 'camp_oven', 'camp_wards', 'camp_hearth',
  'holder_arrow', 'holder_bolt', 'holder_shot'));

-- ------------------------------------------------------------------------------------------------
-- 2. The holders, after the eighteen backpacks: their levels, leathers and patterns
-- ------------------------------------------------------------------------------------------------
drop table if exists pg_temp.tiers;
create temp table tiers as
select w.n, w.word, w.holds, p.id as pack, substring(p.id from '\d+$')::int as mat
  from (values (1, 'Scrap Leather', 1000), (2, 'Light Leather', 1500), (3, 'Tough Leather', 2100), (4, 'Heavy Leather', 2600),
               (5, 'Scaled Leather', 3100), (6, 'Drake', 3600), (7, 'Thornbeast', 4200), (8, 'Frostmane', 4700), (9, 'Wyrmleather', 5200),
               (10, 'Nightstalker', 5800), (11, 'Titanleather', 6300), (12, 'Griffin', 6800), (13, 'Heartbeast', 7400), (14, 'Mammoth', 7900),
               (15, 'Elder Dragon', 8400), (16, 'Leviathan', 8900), (17, 'Gloamwing', 9500), (18, 'Chainbeast', 10000)) w(n, word, holds)
  join (select id, row_number() over (order by min_level) as n from public.item_templates where slot = 'backpack' and id ~ '^craft_pack_\d+$') p on p.n = w.n;

drop table if exists pg_temp.kinds;
create temp table kinds (pre text, ammo text, noun text, base numeric, span numeric, second text, sort int, flavor text);
insert into kinds values
  ('quiver', 'arrow', 'Quiver', 0.01, 0.04, 'plank', 60700, 'Keeps the fletching dry and every arrow where your hand is.'),
  ('boltpouch', 'bolt', 'Bolt Pouch', 0.02, 0.08, 'ingot', 60800, 'Short, heavy and in easy reach.'),
  ('shotbag', 'shot', 'Shot Bag', 0.01, 0.03, 'cloth', 60900, 'Balls, patches and spare flints, all in one place.');

insert into public.item_templates
select x.* from tiers t cross join kinds k join public.item_templates p on p.id = t.pack
  cross join lateral jsonb_populate_record(p, jsonb_build_object('id', k.pre || '_' || t.n, 'name', t.word || ' ' || k.noun, 'slot', 'holder',
    'ammo_kind', k.ammo, 'capacity', 0, 'res_capacity', 0, 'holds', t.holds, 'perk', round((k.base + k.span * (t.n - 1) / 17.0) * 200) / 200,
    'flavor', k.flavor)) x
on conflict (id) do nothing;

-- The fee is a tenth of what goes in, as for every pattern.
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station, pattern)
select 'r_' || k.pre || '_' || t.n, t.word || ' ' || k.noun, 'gear', 'item', k.pre || '_' || t.n, 1, x.i, y.fee, r.tier, k.sort + t.n,
       'leatherworking', r.prof_level, 'ranged', jsonb_build_object('in', x.i, 'gold', y.fee)
  from tiers t cross join kinds k join public.recipes r on r.id = 'r_' || t.pack
  cross join lateral (select jsonb_build_object('leather_' || t.mat, 3, k.second || '_' || t.mat, 1) as i) x
  cross join lateral (select greatest(1, ceil(0.1 * sum(res.value * e.v::int)))::int as fee from jsonb_each_text(x.i) e(k, v) join public.resources res on res.id = e.k) y
on conflict (id) do nothing;

-- Priced as recipes_price() prices gear: what goes in, over 0.78. A plain one is worth to it what a backpack's is to the backpack's.
update public.item_templates t set made_value = round(y.m / 0.78)::int, value = greatest(1, round(p.value * (y.m / 0.78) / greatest(1, p.made_value)))::int
  from tiers z, public.item_templates p,
       (select r.out_id, sum(res.value * e.v::int)::numeric as m from public.recipes r cross join lateral jsonb_each_text(r.inputs) e(k, v) join public.resources res on res.id = e.k
         where r.out_id ~ '^(quiver|boltpouch|shotbag)_[0-9]+$' group by r.out_id) y
 where t.id = y.out_id and p.id = z.pack and substring(t.id from '[0-9]+$')::int = z.n;

-- The pattern's station goes by its kind; a holder is gear and stands with the ammunition all the same.
select pg_temp.patch('public.recipe_station(public.recipes)', 'when r.kind = ''gear'' then ''general''',
  'when r.kind = ''gear'' and exists (select 1 from public.item_templates h where h.id = r.out_id and h.slot = ''holder'') then ''ranged''   /* v0441 */
    when r.kind = ''gear'' then ''general''');
update public.recipes set station = 'ranged' where id ~ '^r_(quiver|boltpouch|shotbag)_\d+$' and station is distinct from 'ranged';

-- ------------------------------------------------------------------------------------------------
-- 3. The ammunition is called what it is
-- ------------------------------------------------------------------------------------------------
update public.item_templates set name = regexp_replace(name, '^(Quiver|Case|Pouch) of ', '')
 where slot = 'arrows' and name ~ '^(Quiver|Case|Pouch) of ';
update public.recipes r set name = t.name from public.item_templates t
 where r.kind = 'ammo' and r.out_id = t.id and t.slot = 'arrows' and r.name ~ '^(Quiver|Case|Pouch) of ';
update public.city_spots set blurb = replace(blurb, 'Arrows by the quiver, never by the piece.', 'Arrows by the bundle, never by the piece.')
 where npc = 'fletcher' and blurb like '%Arrows by the quiver, never by the piece.%';

-- ------------------------------------------------------------------------------------------------
-- 4. How much a hero can carry
-- ------------------------------------------------------------------------------------------------
create or replace function public.ammo_holds(cid uuid, p_kind text) returns int language sql stable security definer set search_path = public as $$
  select coalesce((select t.holds from public.inventory i join public.item_templates t on t.id = i.item_id
                    where i.character_id = cid and i.equip_slot = 'holder_' || p_kind and t.holds is not null limit 1), 500)
$$;
revoke all on function public.ammo_holds(uuid, text) from public, anon, authenticated;

-- Raises when p_bundles of this ammunition do not all fit. The last bundle may go over: a bundle is not split.
create or replace function public.ammo_room_check(cid uuid, p_item text, p_bundles int) returns void language plpgsql stable security definer set search_path = public as $$
declare t public.item_templates; k text; holds int; have bigint; fit bigint;
begin
  select * into t from public.item_templates where id = p_item and slot = 'arrows';
  if t.id is null then return; end if;
  k := coalesce(t.ammo_kind, 'arrow'); holds := public.ammo_holds(cid, k);
  select coalesce(sum(a.qty), 0) into have from public.character_arrows a join public.item_templates o on o.id = a.item_id
   where a.character_id = cid and coalesce(o.ammo_kind, 'arrow') = k;
  fit := greatest(0, ceil((holds - have)::numeric / greatest(1, t.ammo)))::bigint;
  if fit = 0 and k = 'arrow' then raise exception 'You can carry % arrows. A better quiver holds more', holds using detail = public.err_ev('e_arrows_full', jsonb_build_array(holds));
  elsif fit = 0 and k = 'bolt' then raise exception 'You can carry % bolts. A better bolt pouch holds more', holds using detail = public.err_ev('e_bolts_full', jsonb_build_array(holds));
  elsif fit = 0 then raise exception 'You can carry % shot. A better shot bag holds more', holds using detail = public.err_ev('e_shot_full', jsonb_build_array(holds));
  elsif p_bundles > fit then raise exception 'There is room for only % more bundles', fit using detail = public.err_ev('e_ammo_room', jsonb_build_array(fit));
  end if;
end $$;
revoke all on function public.ammo_room_check(uuid, text, int) from public, anon, authenticated;

select pg_temp.patch('public.buy_item_untaxed(text, integer)', '  total := s.price::bigint * n;',
  '  total := s.price::bigint * n;
  perform public.ammo_room_check(c.id, p_item, n);   /* v0441 */');
select pg_temp.patch('public.craft_start(text, integer, text, text, text, text)', '  res := public.craft_start_v0206(p_recipe, p_times, p_aim);',
  '  perform public.ammo_room_check(cid, (select out_id from public.recipes where id = p_recipe and out_kind = ''item''), greatest(1, coalesce(p_times, 1)));   /* v0441 */
  res := public.craft_start_v0206(p_recipe, p_times, p_aim);');

-- ------------------------------------------------------------------------------------------------
-- 5. Wearing one
-- ------------------------------------------------------------------------------------------------
select pg_temp.patch('public.equip_item_v0110(bigint, text)', '  places := public.equip_slots_for(t.slot);',
  '  places := case when t.slot = ''holder'' then array[''holder_'' || t.ammo_kind] else public.equip_slots_for(t.slot) end;   /* v0441 */');
select pg_temp.patch('public.inventory_equip_sync()', 'select public.equip_slots_for(t.slot) into places',
  'select case when t.slot = ''holder'' then array[''holder_'' || t.ammo_kind] else public.equip_slots_for(t.slot) end into places');
-- Plain gear: no quality and no rarity roll, a quiver holds what its pattern says.
select pg_temp.patch('public.roll_item(uuid, text)', 'if t.slot in (''tome'', ''camp'') then', 'if t.slot in (''tome'', ''camp'', ''holder'') then   /* v0441 */');
select pg_temp.patch('public.craft_untaxed(text, integer)', 't.slot in (''tome'', ''camp''))) then', 't.slot in (''tome'', ''camp'', ''holder''))) then');
-- Taken apart, a storage gives back two of the three leathers that went in, whatever its rarity.
select pg_temp.patch('public.dismantle_yield(public.inventory, public.item_templates)', 'bulk := (array[',
  'if t.slot = ''holder'' then return jsonb_build_object(''leather'' || m, 2); end if;   /* v0441 */
  bulk := (array[');

-- The bonus of the worn holder of the kind that is shot.
create or replace function public.holder_perk(cid uuid, p_loaded text, p_kind text) returns numeric language sql stable security definer set search_path = public as $$
  select case when p_loaded = p_kind then coalesce((select t.perk from public.inventory i join public.item_templates t on t.id = i.item_id
                    where i.character_id = cid and i.equip_slot = 'holder_' || p_kind limit 1), 0) else 0 end
$$;
revoke all on function public.holder_perk(uuid, text, text) from public, anon, authenticated;

select pg_temp.patch('public.gear_info_v0110(uuid)', '''crit'', crit, ''double'', dbl', '''crit'', crit + public.holder_perk(cid, case when arrow_id is not null then ammo end, ''arrow''), ''double'', dbl');
select pg_temp.patch('public.gear_info_v0110(uuid)', '''pierce'', pierce, ''stun'', stun,',
  '''pierce'', pierce + public.holder_perk(cid, case when arrow_id is not null then ammo end, ''bolt''), ''stun'', stun + public.holder_perk(cid, case when arrow_id is not null then ammo end, ''shot''),');
select pg_temp.patch('public.gear_look(uuid)', '''crit'', w.crit, ''double'', w.dbl', '''crit'', w.crit + public.holder_perk(cid, case when arrow_id is not null then w.ammo end, ''arrow''), ''double'', w.dbl');
select pg_temp.patch('public.gear_look(uuid)', '''pierce'', w.pierce, ''stun'', w.stun,',
  '''pierce'', w.pierce + public.holder_perk(cid, case when arrow_id is not null then w.ammo end, ''bolt''), ''stun'', w.stun + public.holder_perk(cid, case when arrow_id is not null then w.ammo end, ''shot''),');

-- Artificers start with a pouch for their thousand bolts; those who already are get one too.
select pg_temp.patch('public.initiate_class(uuid, text)', 'perform public.arrows_add(cid, ''bolts_rough'', 1000); end if;   /* v0436 */',
  'perform public.arrows_add(cid, ''bolts_rough'', 1000); end if;   /* v0436 */
  if cls = ''artificer'' and not exists (select 1 from public.inventory where character_id = cid and equip_slot = ''holder_bolt'') then
    insert into public.inventory (character_id, item_id, equipped) values (cid, ''boltpouch_1'', true);   /* v0441 */
  end if;');
insert into public.inventory (character_id, item_id, equipped)
select c.id, 'boltpouch_1', true from public.characters c
 where c.class = 'artificer' and not exists (select 1 from public.inventory i where i.character_id = c.id and i.item_id like 'boltpouch\_%');

-- A holder is what its pattern says: the Smith does not upgrade it, and the Junk Dealer's cart does not roll one.
select pg_temp.patch('public.upgrade_item_core(bigint)', '  if t.slot = ''tome'' then raise exception ''Tomes cannot be upgraded''',
  '  if t.slot = ''holder'' then raise exception ''Quivers and pouches cannot be upgraded'' using detail = public.err_ev(''e_holder_no_upgrade'', ''[]''::jsonb); end if;   /* v0441 */
  if t.slot = ''tome'' then raise exception ''Tomes cannot be upgraded''');
select pg_temp.patch('public.junk_refresh(text)', 'x.slot not in (''tome'', ''tool'', ''mount'', ''arrows'')', 'x.slot not in (''tome'', ''tool'', ''mount'', ''arrows'', ''holder'')');

-- ---- Ukrainian (written by npm run l10n -- 0376) ----
drop function if exists pg_temp.names(text, text);
create function pg_temp.names(p_lang text, t text) returns text language plpgsql as $$
declare m text;
begin
  for m in select distinct x[1] from regexp_matches(t, '\{\{([^}]+)\}\}', 'g') x loop
    t := replace(t, '{{' || m || '}}', coalesce((select tr.text from public.translations tr
           where tr.lang = p_lang and tr.section = 'content' and tr.key = m and tr.text <> ''), m));
  end loop;
  return t;
end $$;
-- Twenty texts and more by one hand within a second came with a file (Localization tab): they are corrected like those of a migration.
drop table if exists pg_temp.came_in_bulk;
create temp table came_in_bulk as
  select lang, updated_by as who, date_trunc('second', updated_at) as at from public.translations where updated_by is null or updated_by not like '%migration'
   group by 1, 2, 3 having count(*) >= 20;

-- Interface, patch notes and journal lines (32)
with t(k, uk, src) as (values
  ('Quivers and pouches', 'Сагайдаки й підсумки', 'Quivers and pouches'),
  ('The auction house (from level 5) when someone lists one, or a direct trade with a hero standing beside you.', 'Аукціон (з 5 рівня), коли хтось виставить таку річ, або прямий обмін з героєм, що стоїть поруч.', 'The auction house (from level 5) when someone lists one, or a direct trade with a hero standing beside you.'),
  ('Gives {0} × {1}.', 'Дає {0} × {1}.', 'Gives {0} × {1}.'),
  ('The Junk Dealer pays about {0} gold for one that a hero made. Or list it at the auction house.', 'Скупник платить приблизно {0} золотих за річ, зроблену героєм. Або вистав її на аукціоні.', 'The Junk Dealer pays about {0} gold for one that a hero made. Or list it at the auction house.'),
  ('The Junk Dealer pays about {0} gold for one that a hero made.', 'Скупник платить приблизно {0} золотих за річ, зроблену героєм.', 'The Junk Dealer pays about {0} gold for one that a hero made.'),
  ('Ammunition storage', 'Сховище боєприпасів', 'Ammunition storage'),
  ('Quiver', 'Сагайдак', 'Quiver'),
  ('Bolt pouch', 'Підсумок для болтів', 'Bolt pouch'),
  ('Shot bag', 'Сумка для куль', 'Shot bag'),
  ('No quiver', 'Без сагайдака', 'No quiver'),
  ('No bolt pouch', 'Без підсумка', 'No bolt pouch'),
  ('No shot bag', 'Без сумки для куль', 'No shot bag'),
  ('No room: you carry {0} of {1}', 'Немає місця: у тебе {0} з {1}', 'No room: you carry {0} of {1}'),
  ('You carry up to 500 of each kind. A quiver, a bolt pouch and a shot bag raise that and help while you shoot their kind. They are made at the Ranged Workshop with Leatherworking, and players can sell them to each other.', 'Кожного виду можна нести до 500 штук. Сагайдак, підсумок для болтів і сумка для куль збільшують це число й допомагають, поки ти стріляєш тим, що в них. Їх роблять у Стрілецькій майстерні (Шкіряна справа), а гравці можуть продавати їх одне одному.', 'You carry up to 500 of each kind. A quiver, a bolt pouch and a shot bag raise that and help while you shoot their kind. They are made at the Ranged Workshop with Leatherworking, and players can sell them to each other.'),
  ('Nothing in your bag fits here. The Ranged Workshop makes them with Leatherworking, and other players sell them.', 'У сумці немає нічого, що сюди пасує. Їх роблять у Стрілецькій майстерні (Шкіряна справа), а ще їх продають інші гравці.', 'Nothing in your bag fits here. The Ranged Workshop makes them with Leatherworking, and other players sell them.'),
  ('Holds {0} arrows', 'Вміщує стріл: {0}', 'Holds {0} arrows'),
  ('Holds {0} bolts', 'Вміщує болтів: {0}', 'Holds {0} bolts'),
  ('Holds {0} shot', 'Вміщує куль: {0}', 'Holds {0} shot'),
  ('+{0}% critical chance with arrows', '+{0}% шансу крита зі стрілами', '+{0}% critical chance with arrows'),
  ('+{0}% armor ignored with bolts', '+{0}% броні ігнорується з болтами', '+{0}% armor ignored with bolts'),
  ('+{0}% stun chance with shot', '+{0}% шансу приголомшити кулями', '+{0}% stun chance with shot'),
  ('The Fletcher of any city sells arrows by the bundle, and the Ranged Workshop makes them.', 'Стрілороб у будь-якому місті продає стріли пучками, а ще їх роблять у Стрілецькій майстерні.', 'The Fletcher of any city sells arrows by the bundle, and the Ranged Workshop makes them.'),
  ('Bows, crossbows, guns and arrows by the bundle. Bolts and shot you make yourself. A bow without arrows is a stick with opinions.', 'Луки, арбалети, вогнепальна зброя й стріли пучками. Болти й кулі роби сам. Лук без стріл це палиця з власною думкою.', 'Bows, crossbows, guns and arrows by the bundle. Bolts and shot you make yourself. A bow without arrows is a stick with opinions.'),
  ('Consumables live in the pouch, arrows, bolts and shot in the ammunition slot with their quiver, bolt pouch and shot bag; none of it takes bag slots. The belt limits how many consumables you use per fight and carry.', 'Витратні речі лежать у торбинці, а стріли, болти й кулі в комірці боєприпасів разом із сагайдаком, підсумком і сумкою для куль; ніщо з цього не займає місця в сумці. Пояс обмежує, скільки витратних речей ти носиш і використовуєш за бій.', 'Consumables live in the pouch, arrows, bolts and shot in the ammunition slot with their quiver, bolt pouch and shot bag; none of it takes bag slots. The belt limits how many consumables you use per fight and carry.'),
  ('<strong>Quivers, bolt pouches and shot bags</strong>: with none of them you carry up to 500 arrows, 500 bolts and 500 shot, counted apart. A quiver (arrows), a bolt pouch (bolts) and a shot bag (shot) raise that to between 1,000 and 10,000, by tier. Each also helps while you shoot its kind: a quiver adds critical chance, a bolt pouch ignores more armor, a shot bag stuns more often. Each has its own place in the ammunition slot. They are made at the Ranged Workshop with Leatherworking, and other players sell them. You can buy or make more while you carry less than the limit, so the last bundle may go a little over. Ammunition you own is never taken away.', '<strong>Сагайдаки, підсумки для болтів і сумки для куль</strong>: без них ти несеш до 500 стріл, 500 болтів і 500 куль, кожен вид окремо. Сагайдак (стріли), підсумок (болти) й сумка (кулі) збільшують це до 1000–10 000, залежно від рангу. Кожен ще й допомагає, поки ти стріляєш тим, що в ньому: сагайдак додає шансу крита, підсумок дає ігнорувати більше броні, сумка частіше приголомшує. Кожен має власне місце в комірці боєприпасів. Їх роблять у Стрілецькій майстерні (Шкіряна справа), а ще їх продають інші гравці. Купувати чи робити боєприпаси можна, поки їх у тебе менше за межу, тож останній пучок може трохи її перевищити. Те, що вже твоє, ніколи не забирають.', '<strong>Quivers, bolt pouches and shot bags</strong>: with none of them you carry up to 500 arrows, 500 bolts and 500 shot, counted apart. A quiver (arrows), a bolt pouch (bolts) and a shot bag (shot) raise that to between 1,000 and 10,000, by tier. Each also helps while you shoot its kind: a quiver adds critical chance, a bolt pouch ignores more armor, a shot bag stuns more often. Each has its own place in the ammunition slot. They are made at the Ranged Workshop with Leatherworking, and other players sell them. You can buy or make more while you carry less than the limit, so the last bundle may go a little over. Ammunition you own is never taken away.'),
  ('<strong>Prices</strong> are measured in fights. An ordinary fight at your level brings about 6 gold per level plus 5, counting what the loot sells for (about 125 at level 20, 185 at level 30). A shop weapon or chest piece of your level costs about 10 fights at level 5, 30 at level 10, 80 at level 20 and 120 at level 30, so a full shop set takes about half of what you earn while you level through its tier. A healing or mana potion of your level costs about one fight, a bundle of 300 to 400 arrows about four, so ammunition is a small tax, not a wall. Crafting the same things costs far less gold but needs materials and proficiency, so loot, crafting and the auction house still matter. Horses, smith upgrades and mercenaries are the big long-term gold sinks.', '<strong>Ціни</strong> міряються боями. Звичайний бій твого рівня приносить близько 6 золотих за кожен рівень і ще 5, разом із тим, за що продається здобич (приблизно 125 на 20-му рівні, 185 на 30-му). Крамнична зброя чи нагрудник твого рівня коштує близько 10 боїв на 5-му рівні, 30 на 10-му, 80 на 20-му і 120 на 30-му, тож повний крамничний набір забирає приблизно половину того, що ти заробиш, поки пройдеш його ранг. Зілля лікування чи мани твого рівня коштує близько одного бою, пучок із 300–400 стріл близько чотирьох, тож боєприпаси це невеликий податок, а не стіна. Зробити те саме своїми руками набагато дешевше в золоті, але потрібні матеріали й вправність, тому здобич, ремесло й аукціон і далі важливі. Коні, покращення в коваля й найманці це головні великі витрати золота надовго.', '<strong>Prices</strong> are measured in fights. An ordinary fight at your level brings about 6 gold per level plus 5, counting what the loot sells for (about 125 at level 20, 185 at level 30). A shop weapon or chest piece of your level costs about 10 fights at level 5, 30 at level 10, 80 at level 20 and 120 at level 30, so a full shop set takes about half of what you earn while you level through its tier. A healing or mana potion of your level costs about one fight, a bundle of 300 to 400 arrows about four, so ammunition is a small tax, not a wall. Crafting the same things costs far less gold but needs materials and proficiency, so loot, crafting and the auction house still matter. Horses, smith upgrades and mercenaries are the big long-term gold sinks.'),
  ('Quivers and Pouches', 'Сагайдаки й підсумки', 'Quivers and Pouches'),
  ('Quivers, bolt pouches and shot bags: a storage for each kind of ammunition, each with its own place in the ammunition slot. They come in all 18 tiers. You make them at the Ranged Workshop with Leatherworking, or buy them from other players at the auction house.', 'Сагайдаки, підсумки для болтів і сумки для куль: своє сховище для кожного виду боєприпасів і своє місце для нього в комірці боєприпасів. Вони є у всіх 18 рангах. Їх роблять у Стрілецькій майстерні (Шкіряна справа) або купують в інших гравців на аукціоні.', 'Quivers, bolt pouches and shot bags: a storage for each kind of ammunition, each with its own place in the ammunition slot. They come in all 18 tiers. You make them at the Ranged Workshop with Leatherworking, or buy them from other players at the auction house.'),
  ('Without one you carry up to 500 arrows, 500 bolts and 500 shot. A storage raises that to between 1,000 and 10,000, and helps while you shoot its kind: a quiver adds critical chance, a bolt pouch ignores more armor, a shot bag stuns more often.', 'Без них ти несеш до 500 стріл, 500 болтів і 500 куль. Сховище збільшує це до 1000–10 000 і допомагає, поки ти стріляєш тим, що в ньому: сагайдак додає шансу крита, підсумок дає ігнорувати більше броні, сумка для куль частіше приголомшує.', 'Without one you carry up to 500 arrows, 500 bolts and 500 shot. A storage raises that to between 1,000 and 10,000, and helps while you shoot its kind: a quiver adds critical chance, a bolt pouch ignores more armor, a shot bag stuns more often.'),
  ('No ammunition you own is taken away. Over the limit you only cannot buy or make more.', 'Боєприпаси, які в тебе вже є, ніхто не забирає. Понад межу лише не можна купити чи зробити ще.', 'No ammunition you own is taken away. Over the limit you only cannot buy or make more.'),
  ('Every Artificer has been given a Scrap Leather Bolt Pouch.', 'Кожен Механік отримав Підсумок для болтів з обрізків шкіри.', 'Every Artificer has been given a Scrap Leather Bolt Pouch.'),
  ('Ammunition has shorter names: the Quiver of Rough Arrows is now Rough Arrows, and bolts and shot lost their cases and pouches the same way.', 'Боєприпаси мають коротші назви: «Сагайдак стріл грубої роботи» тепер просто «Стріли грубої роботи», а болти й кулі так само втратили скриньки й торбинки.', 'Ammunition has shorter names: the Quiver of Rough Arrows is now Rough Arrows, and bolts and shot lost their cases and pouches the same way.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0376 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.text is distinct from excluded.text      -- or whose wording was corrected here; what an admin typed stays
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (5)
with t(k, uk, src) as (values
  ('e_ammo_room', 'Місця вистачить лише ще на стільки пучків: {0}', 'There is room for only {0} more bundles'),
  ('e_arrows_full', 'Стріл можна нести: {0}. Кращий сагайдак вміщує більше', 'You can carry {0} arrows. A better quiver holds more'),
  ('e_bolts_full', 'Болтів можна нести: {0}. Кращий підсумок вміщує більше', 'You can carry {0} bolts. A better bolt pouch holds more'),
  ('e_shot_full', 'Куль можна нести: {0}. Краща сумка вміщує більше', 'You can carry {0} shot. A better shot bag holds more'),
  ('e_holder_no_upgrade', 'Сагайдаки й підсумки не можна покращити', 'Quivers and pouches cannot be upgraded')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, pg_temp.names(l.code, t.uk), t.src, '0376 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.text is distinct from excluded.text      -- or whose wording was corrected here; what an admin typed stays
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (115)
with t(k, uk, src) as (values
  ('Scrap Leather Quiver', 'Сагайдак з обрізків шкіри', 'Scrap Leather Quiver'),
  ('Light Leather Quiver', 'Сагайдак з легкої шкіри', 'Light Leather Quiver'),
  ('Tough Leather Quiver', 'Сагайдак із цупкої шкіри', 'Tough Leather Quiver'),
  ('Heavy Leather Quiver', 'Сагайдак з важкої шкіри', 'Heavy Leather Quiver'),
  ('Scaled Leather Quiver', 'Сагайдак з лускатої шкіри', 'Scaled Leather Quiver'),
  ('Drake Quiver', 'Сагайдак зі шкіри дрейка', 'Drake Quiver'),
  ('Thornbeast Quiver', 'Сагайдак зі шкіри тернозвіра', 'Thornbeast Quiver'),
  ('Frostmane Quiver', 'Сагайдак зі шкіри морозогрива', 'Frostmane Quiver'),
  ('Wyrmleather Quiver', 'Сагайдак зі шкіри змія', 'Wyrmleather Quiver'),
  ('Nightstalker Quiver', 'Сагайдак зі шкіри нічника', 'Nightstalker Quiver'),
  ('Titanleather Quiver', 'Сагайдак зі шкіри титана', 'Titanleather Quiver'),
  ('Griffin Quiver', 'Сагайдак зі шкіри грифона', 'Griffin Quiver'),
  ('Heartbeast Quiver', 'Сагайдак зі шкіри звіра-серця', 'Heartbeast Quiver'),
  ('Mammoth Quiver', 'Сагайдак зі шкіри мамута', 'Mammoth Quiver'),
  ('Elder Dragon Quiver', 'Сагайдак зі шкіри стародавнього дракона', 'Elder Dragon Quiver'),
  ('Leviathan Quiver', 'Сагайдак зі шкіри левіафана', 'Leviathan Quiver'),
  ('Gloamwing Quiver', 'Сагайдак зі шкіри морококрила', 'Gloamwing Quiver'),
  ('Chainbeast Quiver', 'Сагайдак зі шкіри ланцюгозвіра', 'Chainbeast Quiver'),
  ('Scrap Leather Bolt Pouch', 'Підсумок для болтів з обрізків шкіри', 'Scrap Leather Bolt Pouch'),
  ('Light Leather Bolt Pouch', 'Підсумок для болтів з легкої шкіри', 'Light Leather Bolt Pouch'),
  ('Tough Leather Bolt Pouch', 'Підсумок для болтів із цупкої шкіри', 'Tough Leather Bolt Pouch'),
  ('Heavy Leather Bolt Pouch', 'Підсумок для болтів з важкої шкіри', 'Heavy Leather Bolt Pouch'),
  ('Scaled Leather Bolt Pouch', 'Підсумок для болтів з лускатої шкіри', 'Scaled Leather Bolt Pouch'),
  ('Drake Bolt Pouch', 'Підсумок для болтів зі шкіри дрейка', 'Drake Bolt Pouch'),
  ('Thornbeast Bolt Pouch', 'Підсумок для болтів зі шкіри тернозвіра', 'Thornbeast Bolt Pouch'),
  ('Frostmane Bolt Pouch', 'Підсумок для болтів зі шкіри морозогрива', 'Frostmane Bolt Pouch'),
  ('Wyrmleather Bolt Pouch', 'Підсумок для болтів зі шкіри змія', 'Wyrmleather Bolt Pouch'),
  ('Nightstalker Bolt Pouch', 'Підсумок для болтів зі шкіри нічника', 'Nightstalker Bolt Pouch'),
  ('Titanleather Bolt Pouch', 'Підсумок для болтів зі шкіри титана', 'Titanleather Bolt Pouch'),
  ('Griffin Bolt Pouch', 'Підсумок для болтів зі шкіри грифона', 'Griffin Bolt Pouch'),
  ('Heartbeast Bolt Pouch', 'Підсумок для болтів зі шкіри звіра-серця', 'Heartbeast Bolt Pouch'),
  ('Mammoth Bolt Pouch', 'Підсумок для болтів зі шкіри мамута', 'Mammoth Bolt Pouch'),
  ('Elder Dragon Bolt Pouch', 'Підсумок для болтів зі шкіри стародавнього дракона', 'Elder Dragon Bolt Pouch'),
  ('Leviathan Bolt Pouch', 'Підсумок для болтів зі шкіри левіафана', 'Leviathan Bolt Pouch'),
  ('Gloamwing Bolt Pouch', 'Підсумок для болтів зі шкіри морококрила', 'Gloamwing Bolt Pouch'),
  ('Chainbeast Bolt Pouch', 'Підсумок для болтів зі шкіри ланцюгозвіра', 'Chainbeast Bolt Pouch'),
  ('Scrap Leather Shot Bag', 'Сумка для куль з обрізків шкіри', 'Scrap Leather Shot Bag'),
  ('Light Leather Shot Bag', 'Сумка для куль з легкої шкіри', 'Light Leather Shot Bag'),
  ('Tough Leather Shot Bag', 'Сумка для куль із цупкої шкіри', 'Tough Leather Shot Bag'),
  ('Heavy Leather Shot Bag', 'Сумка для куль з важкої шкіри', 'Heavy Leather Shot Bag'),
  ('Scaled Leather Shot Bag', 'Сумка для куль з лускатої шкіри', 'Scaled Leather Shot Bag'),
  ('Drake Shot Bag', 'Сумка для куль зі шкіри дрейка', 'Drake Shot Bag'),
  ('Thornbeast Shot Bag', 'Сумка для куль зі шкіри тернозвіра', 'Thornbeast Shot Bag'),
  ('Frostmane Shot Bag', 'Сумка для куль зі шкіри морозогрива', 'Frostmane Shot Bag'),
  ('Wyrmleather Shot Bag', 'Сумка для куль зі шкіри змія', 'Wyrmleather Shot Bag'),
  ('Nightstalker Shot Bag', 'Сумка для куль зі шкіри нічника', 'Nightstalker Shot Bag'),
  ('Titanleather Shot Bag', 'Сумка для куль зі шкіри титана', 'Titanleather Shot Bag'),
  ('Griffin Shot Bag', 'Сумка для куль зі шкіри грифона', 'Griffin Shot Bag'),
  ('Heartbeast Shot Bag', 'Сумка для куль зі шкіри звіра-серця', 'Heartbeast Shot Bag'),
  ('Mammoth Shot Bag', 'Сумка для куль зі шкіри мамута', 'Mammoth Shot Bag'),
  ('Elder Dragon Shot Bag', 'Сумка для куль зі шкіри стародавнього дракона', 'Elder Dragon Shot Bag'),
  ('Leviathan Shot Bag', 'Сумка для куль зі шкіри левіафана', 'Leviathan Shot Bag'),
  ('Gloamwing Shot Bag', 'Сумка для куль зі шкіри морококрила', 'Gloamwing Shot Bag'),
  ('Chainbeast Shot Bag', 'Сумка для куль зі шкіри ланцюгозвіра', 'Chainbeast Shot Bag'),
  ('Rough Arrows', 'Стріли грубої роботи', 'Rough Arrows'),
  ('Rough Bolts', 'Болти грубої роботи', 'Rough Bolts'),
  ('Rough Shot', 'Кулі грубої роботи', 'Rough Shot'),
  ('Broadheads', 'Широколезі стріли', 'Broadheads'),
  ('Broadhead Bolts', 'Широколезі болти', 'Broadhead Bolts'),
  ('Wide Shot', 'Великі кулі', 'Wide Shot'),
  ('Pitch Arrows', 'Стріли зі смолою', 'Pitch Arrows'),
  ('Pitch Bolts', 'Болти зі смолою', 'Pitch Bolts'),
  ('Pitch Shot', 'Кулі зі смолою', 'Pitch Shot'),
  ('Barbed Arrows', 'Зазубрені стріли', 'Barbed Arrows'),
  ('Barbed Bolts', 'Зазубрені болти', 'Barbed Bolts'),
  ('Barbed Shot', 'Колючі кулі', 'Barbed Shot'),
  ('Rime Arrows', 'Стріли з інеєм', 'Rime Arrows'),
  ('Rime Bolts', 'Болти з інеєм', 'Rime Bolts'),
  ('Rime Shot', 'Кулі з інеєм', 'Rime Shot'),
  ('Bodkins', 'Бронебійні стріли', 'Bodkins'),
  ('Bodkin Bolts', 'Бронебійні болти', 'Bodkin Bolts'),
  ('Piercing Shot', 'Бронебійні кулі', 'Piercing Shot'),
  ('Stormcrag Arrows', 'Стріли з грозової скелі', 'Stormcrag Arrows'),
  ('Stormcrag Bolts', 'Болти з грозової скелі', 'Stormcrag Bolts'),
  ('Stormcrag Shot', 'Кулі з грозової скелі', 'Stormcrag Shot'),
  ('Thornheart Arrows', 'Стріли з терносерця', 'Thornheart Arrows'),
  ('Thornheart Bolts', 'Болти з терносерця', 'Thornheart Bolts'),
  ('Thornheart Shot', 'Кулі з терносерця', 'Thornheart Shot'),
  ('Rimesteel Arrows', 'Стріли з паморозевої сталі', 'Rimesteel Arrows'),
  ('Rimesteel Bolts', 'Болти з паморозевої сталі', 'Rimesteel Bolts'),
  ('Rimesteel Shot', 'Кулі з паморозевої сталі', 'Rimesteel Shot'),
  ('Duskiron Arrows', 'Стріли з сутінкового заліза', 'Duskiron Arrows'),
  ('Duskiron Bolts', 'Болти з сутінкового заліза', 'Duskiron Bolts'),
  ('Duskiron Shot', 'Кулі з сутінкового заліза', 'Duskiron Shot'),
  ('Moonsteel Arrows', 'Стріли з місячної сталі', 'Moonsteel Arrows'),
  ('Moonsteel Bolts', 'Болти з місячної сталі', 'Moonsteel Bolts'),
  ('Moonsteel Shot', 'Кулі з місячної сталі', 'Moonsteel Shot'),
  ('Skyforge Arrows', 'Стріли з небесної сталі', 'Skyforge Arrows'),
  ('Skyforge Bolts', 'Болти з небесної сталі', 'Skyforge Bolts'),
  ('Skyforge Shot', 'Кулі з небесної сталі', 'Skyforge Shot'),
  ('Sunbrass Arrows', 'Стріли із сонячної латуні', 'Sunbrass Arrows'),
  ('Sunbrass Bolts', 'Болти із сонячної латуні', 'Sunbrass Bolts'),
  ('Sunbrass Shot', 'Кулі із сонячної латуні', 'Sunbrass Shot'),
  ('Heartstone Arrows', 'Стріли з серцекаменю', 'Heartstone Arrows'),
  ('Heartstone Bolts', 'Болти з серцекаменю', 'Heartstone Bolts'),
  ('Heartstone Shot', 'Кулі з серцекаменю', 'Heartstone Shot'),
  ('Kingsgold Arrows', 'Стріли з королівського золота', 'Kingsgold Arrows'),
  ('Kingsgold Bolts', 'Болти з королівського золота', 'Kingsgold Bolts'),
  ('Kingsgold Shot', 'Кулі з королівського золота', 'Kingsgold Shot'),
  ('Vaelsteel Arrows', 'Стріли з ваельської сталі', 'Vaelsteel Arrows'),
  ('Vaelsteel Bolts', 'Болти з ваельської сталі', 'Vaelsteel Bolts'),
  ('Vaelsteel Shot', 'Кулі з ваельської сталі', 'Vaelsteel Shot'),
  ('Godmarrow Arrows', 'Стріли з божої кістки', 'Godmarrow Arrows'),
  ('Godmarrow Bolts', 'Болти з божої кістки', 'Godmarrow Bolts'),
  ('Godmarrow Shot', 'Кулі з божої кістки', 'Godmarrow Shot'),
  ('Gloomsilver Arrows', 'Стріли з морочного срібла', 'Gloomsilver Arrows'),
  ('Gloomsilver Bolts', 'Болти з морочного срібла', 'Gloomsilver Bolts'),
  ('Gloomsilver Shot', 'Кулі з морочного срібла', 'Gloomsilver Shot'),
  ('Worldsteel Arrows', 'Стріли зі світової сталі', 'Worldsteel Arrows'),
  ('Worldsteel Bolts', 'Болти зі світової сталі', 'Worldsteel Bolts'),
  ('Worldsteel Shot', 'Кулі зі світової сталі', 'Worldsteel Shot'),
  ('Keeps the fletching dry and every arrow where your hand is.', 'Береже оперення сухим, а кожну стрілу під рукою.', 'Keeps the fletching dry and every arrow where your hand is.'),
  ('Short, heavy and in easy reach.', 'Короткі, важкі й завжди напохваті.', 'Short, heavy and in easy reach.'),
  ('Balls, patches and spare flints, all in one place.', 'Кулі, пижі й запасні кремені, усе в одному місці.', 'Balls, patches and spare flints, all in one place.'),
  ('Tamsin Reed''s bows and quivers. Arrows by the bundle, never by the piece.', 'Луки й сагайдаки Тамсін Рід. Стріли пучками, ніколи поштучно.', 'Tamsin Reed''s bows and quivers. Arrows by the bundle, never by the piece.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, pg_temp.names(l.code, t.uk), t.src, '0376 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.text is distinct from excluded.text      -- or whose wording was corrected here; what an admin typed stays
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

drop table if exists pg_temp.came_in_bulk;
notify pgrst, 'reload schema';
