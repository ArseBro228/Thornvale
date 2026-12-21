-- v0.32.6: Camp gear, step 5 of the cooking and camps plan.
-- Camp gear is a new kind of item (slot 'camp'). A hero packs one piece of each kind into the Camp kit (equip slots
-- camp_<kind>): packed gear takes no bag space and works at the hero's own camp, for every guest at that fire too.
-- Tier 1-10 like tools; camp gear has no work or combat lines (it rolls plain, like a tome), only its tier counts.
--   bedroll   healing at a burning camp x1.5 (tier 1) .. x2 (tier 10)
--   tent      weather adds no gloom at the camp; the night gloom there is 3% lower per tier
--   spit      roast and fry pots cooked at the camp roll quality like in a Kitchen: 55% of the Kitchen bonus at tier 1,
--   cauldron  boil, stew and brew                                                     the full bonus at tier 10
--   oven      bake
--   wards     ward stakes: the dark finds an idle hero at the camp 7.5% less often per tier (down to a quarter)
--   hearth    the Hearth-Stone: no gloom at all at the camp. Rare: 10% in the last chest of every dungeon (opened the first time a hero reaches the bottom).
-- Where the gear comes from (Arsen, 15:56 UTC: "think through the purchasing and creation process for all the new items"):
--   * crafted at the General Workshop, tiers 1-10 with the same level steps and gold as the tools:
--       bedroll  Tailoring       4 herbs (fibre) + 1 leather
--       tent     Leatherworking  4 leather + 2 planks
--       spit     Smithing        2 ingots + 1 plank
--       cauldron Smithing        4 ingots
--       oven     Smithing        1 ingot + 6 ore (stone and clay)
--       wards    Woodworking     3 planks + 1 essence
--   * the Toolmaker sells tier 1 of each (the same shop as the starter tools);
--   * any piece can be sold at the auction house, traded and mailed like other items.
-- All numbers are first guesses. Re-runnable.

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

insert into public.combat_tune (key, val, note) values
  ('camp_bed_base',     1.5,   'bedroll: healing at a burning camp x this at tier 1'),
  ('camp_bed_tier',     0.055, 'bedroll: + this x per tier above 1'),
  ('camp_tent_tier',    0.03,  'tent: night gloom at the camp lower by this share per tier'),
  ('camp_ward_tier',    0.075, 'ward stakes: the dark finds an idle hero this share less often per tier'),
  ('camp_station_base', 0.5,   'camp cooking station: share of the Kitchen quality bonus at tier 0'),
  ('camp_station_tier', 0.05,  'camp cooking station: + this share per tier'),
  ('hearth_drop',       0.1,   'chance the last chest of a dungeon holds a Hearth-Stone')
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- The items
-- ---------------------------------------------------------------------------------------------------------------
alter table public.item_templates drop constraint if exists item_templates_slot_check;
alter table public.item_templates add constraint item_templates_slot_check check (slot in
  ('weapon','shield','arrows','head','shoulders','chest','hands','legs','feet','ring','necklace','artifact','backpack','tome','belt','mount','tool','camp'));
alter table public.item_templates add column if not exists camp_kind text;
alter table public.item_templates drop constraint if exists item_templates_camp_kind_check;
alter table public.item_templates add constraint item_templates_camp_kind_check
  check (camp_kind in ('bedroll', 'tent', 'spit', 'cauldron', 'oven', 'wards', 'hearth'));

alter table public.inventory drop constraint if exists inventory_equip_slot_check;
alter table public.inventory add constraint inventory_equip_slot_check check (equip_slot = any (array['head', 'shoulders', 'chest', 'hands', 'legs',
  'feet', 'ring1', 'ring2', 'necklace', 'artifact', 'hand1', 'hand2', 'backpack', 'belt', 'mount', 'tool_pick', 'tool_axe', 'tool_sickle',
  'tool_skinknife', 'tool_hammer', 'tool_saw', 'tool_knife', 'tool_needle', 'tool_mortar', 'tool_chisel', 'tool_rod', 'tool_fishrod',
  'tool_cookpot', 'camp_bedroll', 'camp_tent', 'camp_spit', 'camp_cauldron', 'camp_oven', 'camp_wards', 'camp_hearth']));

create temp table tv_camp_kinds (kind text, noun text, prof text, inputs jsonb, flavor text, shop int, sort int) on commit drop;
insert into tv_camp_kinds values
  ('bedroll',  'Bedroll',      'tailoring',      '{"herb": 4, "leather": 1}', 'Rolled tight it fits behind a saddle. Rolled out it is the best bed for three days in any direction.', 60, 1),
  ('tent',     'Tent',         'leatherworking', '{"leather": 4, "plank": 2}', 'Hide stretched on poles. Rain drums on it and gets no further.', 90, 2),
  ('spit',     'Roasting Spit','smithing',       '{"ingot": 2, "plank": 1}',  'Two forked irons and a turning rod. Whatever goes on it comes off browner.', 70, 3),
  ('cauldron', 'Camp Cauldron','smithing',       '{"ingot": 4}',              'Black inside and out. It has boiled more soups than anyone remembers.', 90, 4),
  ('oven',     'Clay Oven',    'smithing',       '{"ingot": 1, "ore": 6}',    'A dome of fired clay on an iron hoop. Bury it in embers and it bakes like a town oven.', 90, 5),
  ('wards',    'Ward Stakes',  'woodworking',    '{"plank": 3, "essence": 1}', 'Six stakes cut with old signs. Things that hunt by night walk around the ring they make.', 110, 6);
create temp table tv_camp_tiers (tier int, adj text) on commit drop;
insert into tv_camp_tiers values (1, 'Rough'), (2, 'Plain'), (3, 'Sturdy'), (4, 'Stout'), (5, 'Fine'),
  (6, 'Ranger''s'), (7, 'Veteran''s'), (8, 'Master''s'), (9, 'Warden''s'), (10, 'Kingsroad');

insert into public.item_templates (id, name, slot, rarity, min_level, value, flavor, camp_kind, tool_tier)
select 'camp_' || k.kind || '_' || t.tier, t.adj || ' ' || k.noun, 'camp', 'common', 1, h.value, k.flavor, k.kind, t.tier
  from tv_camp_kinds k cross join tv_camp_tiers t join public.item_templates h on h.id = 'tool_hammer_' || t.tier
on conflict (id) do update set name = excluded.name, slot = excluded.slot, value = excluded.value, flavor = excluded.flavor,
  camp_kind = excluded.camp_kind, tool_tier = excluded.tool_tier;
insert into public.item_templates (id, name, slot, rarity, min_level, value, flavor, camp_kind, tool_tier)
values ('camp_hearth_1', 'Hearth-Stone', 'camp', 'epic', 1, 2500,
        'A flat stone that stays warm in the snow. Set it in a fire ring and the dark will not come near that fire.', 'hearth', 1)
on conflict (id) do update set name = excluded.name, slot = excluded.slot, value = excluded.value, flavor = excluded.flavor,
  camp_kind = excluded.camp_kind, tool_tier = excluded.tool_tier;

-- Crafted at the General Workshop, with the tools' level steps and gold.
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_camp_' || k.kind || '_' || r.tier, i.name, r.kind, 'item', i.id, 1,
       (select jsonb_object_agg(e.key || '_' || r.tier, e.value) from jsonb_each(k.inputs) e),
       r.gold, r.tier, 400 + k.sort * 10 + r.tier, k.prof, r.prof_level, 'general'
  from tv_camp_kinds k join public.recipes r on r.out_id like 'tool\_hammer\_%' and r.id = 'r_tool_hammer_' || r.tier
  join public.item_templates i on i.id = 'camp_' || k.kind || '_' || r.tier
on conflict (id) do update set name = excluded.name, inputs = excluded.inputs, prof = excluded.prof, station = excluded.station;

-- Tier 1 of each at the Toolmaker.
insert into public.shop_stock (npc, item_id, price, sort)
select 'toolmaker', 'camp_' || k.kind || '_1', k.shop, 300 + k.sort from tv_camp_kinds k
on conflict (npc, item_id) do update set price = excluded.price;

-- The Hearth-Stone: now and then in the last chest of every dungeon, beside its relic.
delete from public.monster_loot where item_id = 'camp_hearth_1';
create or replace function public.hearth_find(cid uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if public.rnd() >= public.ct('hearth_drop') or public.bag_used(cid) >= public.bag_capacity(cid) then return; end if;
  perform public.roll_item(cid, 'camp_hearth_1');
  perform public.write_log(cid, 'loot', format('Under the relic lies a flat stone, warm to the touch: a Hearth-Stone.'));
end $$;
revoke all on function public.hearth_find(uuid) from public, anon, authenticated;
select pg_temp.patch('public.dungeon_floor_cleared(uuid, text)'::regprocedure,
  $a$  update public.characters set gold = gold + g where id = cid;$a$,
  $b$  update public.characters set gold = gold + g where id = cid;
  if z.floor >= d.floors then perform public.hearth_find(cid); end if;  /* v0326 Hearth-Stone */$b$);

-- Camp gear rolls plain and cannot be aimed at a rarity.
select pg_temp.patch('public.roll_item(uuid, text)'::regprocedure,
  $a$  if t.slot = 'tome' then  -- tomes are plain$a$,
  $b$  if t.slot in ('tome', 'camp') then  -- tomes and camp gear are plain  /* v0326 */$b$);
select pg_temp.patch('public.craft_untaxed'::regproc::regprocedure,
  $a$t.id = r.out_id and t.slot = 'tome')) then$a$,
  $b$t.id = r.out_id and t.slot in ('tome', 'camp'))) then  /* v0326 */$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- The Camp kit
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.camp_kit(cid uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_object_agg(t.camp_kind, t.tool_tier), '{}'::jsonb)
    from public.inventory i join public.item_templates t on t.id = i.item_id
   where i.character_id = cid and i.equip_slot like 'camp\_%' and t.slot = 'camp'
$$;

-- The owner's camp takes the kit's gear; HP of everyone at the fire is written down first.
create or replace function public.camp_gear_sync(cid uuid) returns void
language plpgsql security definer set search_path = public as $$
declare k public.camps; g jsonb;
begin
  select * into k from public.camps where owner_id = cid;
  if k.id is null then return; end if;
  g := public.camp_kit(cid);
  if g = k.gear then return; end if;
  perform public.camp_stamp_all(k.id);
  update public.camps set gear = g where id = k.id;
end $$;

create or replace function public.inventory_camp_gear() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    if old.equip_slot like 'camp\_%' then perform public.camp_gear_sync(old.character_id); end if;
    return old;
  end if;
  if coalesce(old.equip_slot, '') like 'camp\_%' or coalesce(new.equip_slot, '') like 'camp\_%' then
    perform public.camp_gear_sync(new.character_id);
    if old.character_id is distinct from new.character_id then perform public.camp_gear_sync(old.character_id); end if;
  end if;
  return new;
end $$;
drop trigger if exists inventory_camp_gear on public.inventory;
create trigger inventory_camp_gear after update of equip_slot, equipped, character_id or delete on public.inventory
  for each row execute function public.inventory_camp_gear();

-- Pack a piece into the kit (one of each kind) or take it out.
create or replace function public.camp_pack(p_inventory_id bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); t public.item_templates;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select it.* into t from public.inventory i join public.item_templates it on it.id = i.item_id
   where i.id = p_inventory_id and i.character_id = c.id;
  if t.id is null then raise exception 'Item not found' using detail = public.err_ev('e_item_not_found', '[]'::jsonb); end if;
  if t.slot <> 'camp' then raise exception 'That is not camp gear' using detail = public.err_ev('e_camp_not_gear', '[]'::jsonb); end if;
  update public.inventory set equip_slot = null where character_id = c.id and equip_slot = 'camp_' || t.camp_kind and id <> p_inventory_id;
  update public.inventory set equip_slot = 'camp_' || t.camp_kind where id = p_inventory_id;
  return public.camp_kit_json(c.id);
end $$;
create or replace function public.camp_unpack(p_inventory_id bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if public.bag_used(c.id) >= public.bag_capacity(c.id) then
    raise exception 'Your bag is full' using detail = public.err_ev('e_camp_bag_full', '[]'::jsonb);
  end if;
  update public.inventory set equipped = false where id = p_inventory_id and character_id = c.id and equip_slot like 'camp\_%';
  return public.camp_kit_json(c.id);
end $$;
-- Equip from the bag packs camp gear.
select pg_temp.patch('public.equip_item_v0206(bigint, text)'::regprocedure,
  $a$  if t.slot <> 'tool' then perform public.equip_item_v0110(p_inventory_id, p_slot); return; end if;$a$,
  $b$  if t.slot = 'camp' then perform public.camp_pack(p_inventory_id); return; end if;  /* v0326 camp gear */
  if t.slot <> 'tool' then perform public.equip_item_v0110(p_inventory_id, p_slot); return; end if;$b$);

-- Packed gear and the camp gear in the bag, for the camp card.
create or replace function public.camp_kit_json(cid uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', i.id, 'item_id', t.id, 'name', t.name, 'kind', t.camp_kind, 'tier', t.tool_tier,
                                               'packed', i.equip_slot is not null)
                            order by t.camp_kind, i.equip_slot is null, t.tool_tier desc, i.id), '[]'::jsonb)
    from public.inventory i join public.item_templates t on t.id = i.item_id
   where i.character_id = cid and t.slot = 'camp'
$$;

-- ---------------------------------------------------------------------------------------------------------------
-- What the gear does
-- ---------------------------------------------------------------------------------------------------------------
-- The gear of the camp this hero sits at (own or joined), as hero_pitch picks it.
create or replace function public.hero_camp_gear(c public.characters) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce((select k.gear from public.camps k
                    where (k.owner_id = c.id or k.id = c.camp_sit) and k.zone_id = c.location
                      and coalesce(c.action, '') <> 'travel' and c.group_auto is null
                    order by k.lit_until desc limit 1), '{}'::jsonb)
$$;

create or replace function public.camp_parts(g integer, night boolean, wmult numeric, gear jsonb, out regen numeric, out tick numeric)
language plpgsql stable as $$
declare p record; w numeric := wmult;
  tent numeric := coalesce((gear ->> 'tent')::numeric, 0); bed numeric := coalesce((gear ->> 'bedroll')::numeric, 0);
begin
  if tent > 0 then w := least(w, 1); end if;
  p := public.gloom_parts(g, night, false, w);
  regen := p.regen; tick := p.tick;
  if g <= 0 then return; end if;
  tick := tick * public.ct('camp_drain') * greatest(0, 1 - public.ct('camp_tent_tier') * tent);
  if coalesce((gear ->> 'hearth')::numeric, 0) > 0 then tick := 0; end if;
  regen := greatest(regen, public.ct('camp_regen'));
  if bed > 0 then regen := regen * (public.ct('camp_bed_base') + public.ct('camp_bed_tier') * (bed - 1)); end if;
end $$;
create or replace function public.camp_parts(g integer, night boolean, wmult numeric, out regen numeric, out tick numeric)
language sql stable as $$
  select p.regen, p.tick from public.camp_parts(g, night, wmult, '{}'::jsonb) p
$$;

select pg_temp.patch('public.gloom_hp(public.characters, integer, integer, timestamptz)'::regprocedure,
  $a$pit timestamptz := public.hero_pitch(c);$a$,
  $b$pit timestamptz := public.hero_pitch(c); kg jsonb := public.hero_camp_gear(c);  /* v0326 gear */$b$);
select pg_temp.patch('public.gloom_hp(public.characters, integer, integer, timestamptz)'::regprocedure,
  $a$from public.camp_parts(g, night, w) cp;$a$,
  $b$from public.camp_parts(g, night, w, kg) cp;$b$);
select pg_temp.patch('public.rest_secs(public.characters, integer, integer, integer, timestamptz)'::regprocedure,
  $a$public.clime_fx(z.region, 'gloom', t) else 1 end);
  end if;
  rate := p.regen / 120 - p.tick / 5;$a$,
  $b$public.clime_fx(z.region, 'gloom', t) else 1 end, public.hero_camp_gear(c));  /* v0326 gear */
  end if;
  rate := p.regen / 120 - p.tick / 5;$b$);
select pg_temp.patch('public.clime_state(uuid)'::regprocedure,
  $a$public.clime_fx(r.id, 'gloom', now()) else 1 end);
  end if;
  fx := '{}'::jsonb;$a$,
  $b$public.clime_fx(r.id, 'gloom', now()) else 1 end, public.hero_camp_gear(c));  /* v0326 gear */
  end if;
  fx := '{}'::jsonb;$b$);
select pg_temp.patch('public.clime_state(uuid)'::regprocedure,
  $a$    'my_camp', public.camp_json(c.id),$a$,
  $b$    'my_camp', public.camp_json(c.id),
    'camp_gear', case when public.hero_pitch(c) is not null then public.hero_camp_gear(c) end,
    'camp_kit', public.camp_kit_json(c.id),  /* v0326 gear */$b$);
select pg_temp.patch('public.night_watch(uuid)'::regprocedure,
  $a$secs := secs * public.ct('camp_prowl_mult'); end if;$a$,
  $b$secs := secs * public.ct('camp_prowl_mult')
        / greatest(0.25, 1 - public.ct('camp_ward_tier') * coalesce((public.hero_camp_gear(c) ->> 'wards')::numeric, 0)); end if;  /* v0326 ward stakes */$b$);

-- A new camp takes the kit at once.
select pg_temp.patch('public.camp_make()'::regprocedure,
  $a$  perform public.write_log(c.id, 'info', format('You make camp at %s and light the fire.', z.name));$a$,
  $b$  perform public.camp_gear_sync(c.id);  /* v0326 gear */
  perform public.write_log(c.id, 'info', format('You make camp at %s and light the fire.', z.name));$b$);
update public.camps k set gear = public.camp_kit(k.owner_id) where k.gear is distinct from public.camp_kit(k.owner_id);

-- Cooking stations: a pot cooked at a burning camp with the right station rolls quality like in a Kitchen.
create or replace function public.camp_station(p_method text) returns text language sql immutable as $$
  select case p_method when 'roast' then 'spit' when 'fry' then 'spit' when 'boil' then 'cauldron' when 'stew' then 'cauldron'
                       when 'brew' then 'cauldron' when 'bake' then 'oven' end
$$;
create or replace function public.camp_station_q(cid uuid, p_method text, p_kitchen boolean) returns numeric
language sql stable security definer set search_path = public as $$
  select case when p_kitchen then 0 else coalesce((
    select public.ct('cook_kitchen_q') * least(1, public.ct('camp_station_base') + public.ct('camp_station_tier') * (public.hero_camp_gear(c) ->> public.camp_station(p_method))::numeric)
      from public.characters c
     where c.id = cid and public.hero_pitch(c) > now() and public.hero_camp_gear(c) ? public.camp_station(p_method)), 0) end
$$;
select pg_temp.patch('public.cook_core(uuid, jsonb, text, integer, boolean)'::regprocedure,
  $a$  qb := public.cook_q_base(c.id, d.tier, p_kitchen);$a$,
  $b$  qb := public.cook_q_base(c.id, d.tier, p_kitchen) + public.camp_station_q(c.id, d.method, p_kitchen);  /* v0326 camp stations */$b$);
select pg_temp.patch('public.cook_preview(jsonb, text)'::regprocedure,
  $a$'quality', public.cook_q_odds(public.cook_q_base(c.id, d.tier, kit)), 'kitchen', kit,$a$,
  $b$'quality', public.cook_q_odds(public.cook_q_base(c.id, d.tier, kit) + public.camp_station_q(c.id, d.method, kit)), 'kitchen', kit,
    'station', case when public.camp_station_q(c.id, d.method, kit) > 0 then public.camp_station(d.method) end,  /* v0326 */$b$);

insert into public.play_rules (fn, kind) values ('camp_pack', 'act'), ('camp_unpack', 'act') on conflict (fn) do nothing;

revoke all on function public.camp_kit(uuid), public.camp_gear_sync(uuid), public.camp_kit_json(uuid) from public, anon, authenticated;
revoke all on function public.camp_pack(bigint), public.camp_unpack(bigint) from public, anon;
grant execute on function public.camp_pack(bigint), public.camp_unpack(bigint) to authenticated;
-- ---- Ukrainian (written by scripts/l10n0234/gen.mjs) ----
-- Interface, patch notes and journal lines (35)
with t(k, uk, src) as (values
  ('<strong>Camp gear.</strong> Pack one piece of each kind into your <strong>Camp kit</strong> (⛺ Pack in the bag, or the sky window): it leaves your bag and works at your own camp, for every guest at your fire too. Only the tier (1 to 10) counts. A <strong>Bedroll</strong> heals ×1.5 at your camp (×2 at tier 10); a <strong>Tent</strong> keeps the weather from adding gloom and takes 3% off the night per tier; a <strong>Roasting Spit</strong> (roast, fry), <strong>Camp Cauldron</strong> (boil, stew, brew) or <strong>Clay Oven</strong> (bake) makes those pots roll quality like in a Kitchen (55% of its bonus at tier 1, all of it at tier 10); <strong>Ward Stakes</strong> make the dark find you 7.5% less often per tier. The <strong>Hearth-Stone</strong> stops the gloom at your fire altogether. The Toolmaker sells tier 1 of each; the General Workshop makes tiers 1 to 10 (bedrolls by Tailoring, tents by Leatherworking, spits, cauldrons and ovens by Smithing, ward stakes by Woodworking). Hearth-Stones are found only in the last chest of a dungeon (10%, the first time you reach the bottom).', '<strong>Табірне спорядження.</strong> Покладіть по одній речі кожного виду у свій <strong>Табірний набір</strong> (⛺ Спакувати в торбі або у вікні неба): річ виходить із торби й працює у вашому власному таборі, і для кожного гостя біля вашого вогню теж. Важить лише рівень (від 1 до 10). <strong>Спальник</strong> лікує в таборі ×1,5 (×2 на рівні 10); <strong>Намет</strong> не дає погоді додавати морок і знімає 3% нічного мороку за рівень; <strong>Рожен</strong> (смажити на вогні, на пательні), <strong>Табірний казан</strong> (варити, тушкувати, заварювати) чи <strong>Глиняна піч</strong> (пекти) дають цим казанам якість, як на Кухні (55% її переваги на рівні 1, уся на рівні 10); <strong>Обережні кілки</strong> роблять так, що темрява знаходить вас на 7,5% рідше за рівень. <strong>Камінь вогнища</strong> зовсім зупиняє морок біля вашого вогню. Інструментар продає рівень 1 кожного виду; Загальна майстерня робить рівні від 1 до 10 (спальники — Кравецтво, намети — Шкірництво, рожни, казани й печі — Ковальство, обережні кілки — Деревообробка). Камені вогнища трапляються лише в останній скрині підземелля (10%, коли ви вперше дістаєтеся дна).', '<strong>Camp gear.</strong> Pack one piece of each kind into your <strong>Camp kit</strong> (⛺ Pack in the bag, or the sky window): it leaves your bag and works at your own camp, for every guest at your fire too. Only the tier (1 to 10) counts. A <strong>Bedroll</strong> heals ×1.5 at your camp (×2 at tier 10); a <strong>Tent</strong> keeps the weather from adding gloom and takes 3% off the night per tier; a <strong>Roasting Spit</strong> (roast, fry), <strong>Camp Cauldron</strong> (boil, stew, brew) or <strong>Clay Oven</strong> (bake) makes those pots roll quality like in a Kitchen (55% of its bonus at tier 1, all of it at tier 10); <strong>Ward Stakes</strong> make the dark find you 7.5% less often per tier. The <strong>Hearth-Stone</strong> stops the gloom at your fire altogether. The Toolmaker sells tier 1 of each; the General Workshop makes tiers 1 to 10 (bedrolls by Tailoring, tents by Leatherworking, spits, cauldrons and ovens by Smithing, ward stakes by Woodworking). Hearth-Stones are found only in the last chest of a dungeon (10%, the first time you reach the bottom).'),
  ('Into your Camp kit: out of the bag, working at your camp (sky window)', 'До Табірного набору: геть із торби, працює у вашому таборі (вікно неба)', 'Into your Camp kit: out of the bag, working at your camp (sky window)'),
  ('⛺ Pack', '⛺ Спакувати', '⛺ Pack'),
  ('Pack it into your Camp kit (one of each kind): it leaves your bag and works at your camp, for everyone at your fire. Only the tier counts.', 'Покладіть це у свій Табірний набір (по одному кожного виду): річ виходить із торби й працює у вашому таборі, для всіх біля вашого вогню. Важить лише рівень.', 'Pack it into your Camp kit (one of each kind): it leaves your bag and works at your camp, for everyone at your fire. Only the tier counts.'),
  ('· camp {0} bonus', '· перевага табору: {0}', '· camp {0} bonus'),
  ('Camp kit', 'Табірний набір', 'Camp kit'),
  ('Gear at this fire: {0}', 'Спорядження біля цього вогню: {0}', 'Gear at this fire: {0}'),
  ('One piece of each kind goes in the kit. Packed gear leaves your bag and works at your own camp, for every guest at your fire too.', 'У набір іде по одній речі кожного виду. Спаковане спорядження виходить із торби й працює у вашому власному таборі, і для кожного гостя біля вашого вогню теж.', 'One piece of each kind goes in the kit. Packed gear leaves your bag and works at your own camp, for every guest at your fire too.'),
  ('{0}: not packed', '{0}: не спаковано', '{0}: not packed'),
  ('No camp gear yet. A bedroll heals faster, a tent keeps the weather off, a spit, cauldron or clay oven cooks like a Kitchen, ward stakes keep the dark away, and a Hearth-Stone stops the gloom at your fire. The Toolmaker sells tier 1 of each; the General Workshop makes tiers 1 to 10 (bedrolls by Tailoring, tents by Leatherworking, spits, cauldrons and ovens by Smithing, ward stakes by Woodworking). Hearth-Stones are found only in the last chest of a dungeon.', 'Табірного спорядження поки немає. Спальник лікує швидше, намет захищає від негоди, рожен, казан чи глиняна піч готують, як на Кухні, обережні кілки тримають темряву на відстані, а Камінь вогнища зупиняє морок біля вашого вогню. Інструментар продає рівень 1 кожного виду; Загальна майстерня робить рівні від 1 до 10 (спальники — Кравецтво, намети — Шкірництво, рожни, казани й печі — Ковальство, обережні кілки — Деревообробка). Камені вогнища трапляються лише в останній скрині підземелля.', 'No camp gear yet. A bedroll heals faster, a tent keeps the weather off, a spit, cauldron or clay oven cooks like a Kitchen, ward stakes keep the dark away, and a Hearth-Stone stops the gloom at your fire. The Toolmaker sells tier 1 of each; the General Workshop makes tiers 1 to 10 (bedrolls by Tailoring, tents by Leatherworking, spits, cauldrons and ovens by Smithing, ward stakes by Woodworking). Hearth-Stones are found only in the last chest of a dungeon.'),
  ('Swap for {0}', 'Замінити на: {0}', 'Swap for {0}'),
  ('Pack {0}', 'Спакувати: {0}', 'Pack {0}'),
  ('Dungeon chests', 'Скрині підземель', 'Dungeon chests'),
  ('The last chest of every dungeon, the first time you reach the bottom: 10%. Nothing else holds one.', 'Остання скриня кожного підземелля, коли ви вперше дістаєтеся дна: 10%. Більше ніде його немає.', 'The last chest of every dungeon, the first time you reach the bottom: 10%. Nothing else holds one.'),
  ('{0}Pack it into your Camp kit from the sky window (one of each kind): it leaves your bag and works at your own camp, for every guest at your fire too. Only the tier counts.', '{0}Покладіть це у свій Табірний набір у вікні неба (по одному кожного виду): річ виходить із торби й працює у вашому власному таборі, і для кожного гостя біля вашого вогню теж. Важить лише рівень.', '{0}Pack it into your Camp kit from the sky window (one of each kind): it leaves your bag and works at your own camp, for every guest at your fire too. Only the tier counts.'),
  ('Camp gear', 'Табірне спорядження', 'Camp gear'),
  ('Cooking and camps, part 5: camp gear. Six kinds in tiers 1 to 10: a Bedroll (healing at your camp ×1.5, up to ×2), a Tent (weather adds no gloom at your camp, and the night takes 3% less per tier), a Roasting Spit, Camp Cauldron and Clay Oven (pots cooked at your camp roll quality like in a Kitchen: roast and fry on the spit; boil, stew and brew in the cauldron; bake in the oven), and Ward Stakes (the dark finds you at camp 7.5% less often per tier).', 'Кулінарія й табори, частина 5: табірне спорядження. Шість видів, рівні від 1 до 10: Спальник (лікування в таборі ×1,5, до ×2), Намет (погода не додає мороку в таборі, а ніч забирає на 3% менше за рівень), Рожен, Табірний казан і Глиняна піч (казани, зварені в таборі, отримують якість, як на Кухні: смажити на вогні й на пательні — на рожні; варити, тушкувати й заварювати — у казані; пекти — у печі) та Обережні кілки (темрява знаходить вас у таборі на 7,5% рідше за рівень).', 'Cooking and camps, part 5: camp gear. Six kinds in tiers 1 to 10: a Bedroll (healing at your camp ×1.5, up to ×2), a Tent (weather adds no gloom at your camp, and the night takes 3% less per tier), a Roasting Spit, Camp Cauldron and Clay Oven (pots cooked at your camp roll quality like in a Kitchen: roast and fry on the spit; boil, stew and brew in the cauldron; bake in the oven), and Ward Stakes (the dark finds you at camp 7.5% less often per tier).'),
  ('Pack one piece of each kind into your Camp kit with ⛺ Pack in the bag or from the sky window. Packed gear leaves your bag and works at your own camp, for every guest at your fire too. Camp gear has no rarity lines; only its tier counts.', 'Покладіть по одній речі кожного виду у свій Табірний набір кнопкою ⛺ Спакувати в торбі або у вікні неба. Спаковане спорядження виходить із торби й працює у вашому власному таборі, і для кожного гостя біля вашого вогню теж. Табірне спорядження не має рядків рідкісності; важить лише його рівень.', 'Pack one piece of each kind into your Camp kit with ⛺ Pack in the bag or from the sky window. Packed gear leaves your bag and works at your own camp, for every guest at your fire too. Camp gear has no rarity lines; only its tier counts.'),
  ('Where to get it: the Toolmaker sells tier 1 of each. The General Workshop makes tiers 1 to 10 with the same level steps as tools: bedrolls by Tailoring (herbs and leather), tents by Leatherworking (leather and planks), spits, cauldrons and clay ovens by Smithing (ingots, plus planks or ore), ward stakes by Woodworking (planks and essence). Any piece can be sold at the auction house, traded or mailed.', 'Де взяти: Інструментар продає рівень 1 кожного виду. Загальна майстерня робить рівні від 1 до 10 з тими самими кроками рівнів, що й інструменти: спальники — Кравецтво (трави й шкіра), намети — Шкірництво (шкіра й дошки), рожни, казани й глиняні печі — Ковальство (злитки, а також дошки чи руда), обережні кілки — Деревообробка (дошки й есенція). Будь-яку річ можна продати на аукціоні, обміняти чи надіслати поштою.', 'Where to get it: the Toolmaker sells tier 1 of each. The General Workshop makes tiers 1 to 10 with the same level steps as tools: bedrolls by Tailoring (herbs and leather), tents by Leatherworking (leather and planks), spits, cauldrons and clay ovens by Smithing (ingots, plus planks or ore), ward stakes by Woodworking (planks and essence). Any piece can be sold at the auction house, traded or mailed.'),
  ('The rare Hearth-Stone stops the gloom at your fire altogether. Only the last chest of a dungeon holds one (10%, the first time you reach the bottom).', 'Рідкісний Камінь вогнища зовсім зупиняє морок біля вашого вогню. Він трапляється лише в останній скрині підземелля (10%, коли ви вперше дістаєтеся дна).', 'The rare Hearth-Stone stops the gloom at your fire altogether. Only the last chest of a dungeon holds one (10%, the first time you reach the bottom).'),
  ('Bedroll', 'Спальник', 'Bedroll'),
  ('Tent', 'Намет', 'Tent'),
  ('Roasting spit', 'Рожен', 'Roasting spit'),
  ('Camp cauldron', 'Табірний казан', 'Camp cauldron'),
  ('Clay oven', 'Глиняна піч', 'Clay oven'),
  ('Ward stakes', 'Обережні кілки', 'Ward stakes'),
  ('Hearth-Stone', 'Камінь вогнища', 'Hearth-Stone'),
  ('Healing at your camp ×{0}.', 'Лікування у вашому таборі ×{0}.', 'Healing at your camp ×{0}.'),
  ('Weather adds no gloom at your camp; the night there takes {0}% less.', 'Погода не додає мороку у вашому таборі; ніч там забирає на {0}% менше.', 'Weather adds no gloom at your camp; the night there takes {0}% less.'),
  ('Roast and fry at your camp like in a Kitchen ({0}% of its quality bonus).', 'Смажте на вогні й на пательні у таборі, як на Кухні ({0}% її переваги в якості).', 'Roast and fry at your camp like in a Kitchen ({0}% of its quality bonus).'),
  ('Boil, stew and brew at your camp like in a Kitchen ({0}% of its quality bonus).', 'Варіть, тушкуйте й заварюйте у таборі, як на Кухні ({0}% її переваги в якості).', 'Boil, stew and brew at your camp like in a Kitchen ({0}% of its quality bonus).'),
  ('Bake at your camp like in a Kitchen ({0}% of its quality bonus).', 'Печіть у таборі, як на Кухні ({0}% її переваги в якості).', 'Bake at your camp like in a Kitchen ({0}% of its quality bonus).'),
  ('The dark finds you at your camp {0}% less often.', 'Темрява знаходить вас у таборі на {0}% рідше.', 'The dark finds you at your camp {0}% less often.'),
  ('No gloom at all at your camp.', 'У вашому таборі зовсім немає мороку.', 'No gloom at all at your camp.'),
  ('Under the relic lies a flat stone, warm to the touch: a Hearth-Stone.', 'Під реліквією лежить плаский камінь, теплий на дотик: Камінь вогнища.', 'Under the relic lies a flat stone, warm to the touch: a Hearth-Stone.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.32.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (2)
with t(k, uk, src) as (values
  ('e_camp_bag_full', 'Ваша торба повна', 'Your bag is full'),
  ('e_camp_not_gear', 'Це не табірне спорядження', 'That is not camp gear')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.32.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (68)
with t(k, uk, src) as (values
  ('Rough Bedroll', 'Грубий спальник', 'Rough Bedroll'),
  ('Plain Bedroll', 'Простий спальник', 'Plain Bedroll'),
  ('Sturdy Bedroll', 'Міцний спальник', 'Sturdy Bedroll'),
  ('Stout Bedroll', 'Кремезний спальник', 'Stout Bedroll'),
  ('Fine Bedroll', 'Добротний спальник', 'Fine Bedroll'),
  ('Ranger''s Bedroll', 'Слідопитів спальник', 'Ranger''s Bedroll'),
  ('Veteran''s Bedroll', 'Ветеранів спальник', 'Veteran''s Bedroll'),
  ('Master''s Bedroll', 'Майстрів спальник', 'Master''s Bedroll'),
  ('Warden''s Bedroll', 'Вартовий спальник', 'Warden''s Bedroll'),
  ('Kingsroad Bedroll', 'Королівський спальник', 'Kingsroad Bedroll'),
  ('Rough Tent', 'Грубий намет', 'Rough Tent'),
  ('Plain Tent', 'Простий намет', 'Plain Tent'),
  ('Sturdy Tent', 'Міцний намет', 'Sturdy Tent'),
  ('Stout Tent', 'Кремезний намет', 'Stout Tent'),
  ('Fine Tent', 'Добротний намет', 'Fine Tent'),
  ('Ranger''s Tent', 'Слідопитів намет', 'Ranger''s Tent'),
  ('Veteran''s Tent', 'Ветеранів намет', 'Veteran''s Tent'),
  ('Master''s Tent', 'Майстрів намет', 'Master''s Tent'),
  ('Warden''s Tent', 'Вартовий намет', 'Warden''s Tent'),
  ('Kingsroad Tent', 'Королівський намет', 'Kingsroad Tent'),
  ('Rough Roasting Spit', 'Грубий рожен', 'Rough Roasting Spit'),
  ('Plain Roasting Spit', 'Простий рожен', 'Plain Roasting Spit'),
  ('Sturdy Roasting Spit', 'Міцний рожен', 'Sturdy Roasting Spit'),
  ('Stout Roasting Spit', 'Кремезний рожен', 'Stout Roasting Spit'),
  ('Fine Roasting Spit', 'Добротний рожен', 'Fine Roasting Spit'),
  ('Ranger''s Roasting Spit', 'Слідопитів рожен', 'Ranger''s Roasting Spit'),
  ('Veteran''s Roasting Spit', 'Ветеранів рожен', 'Veteran''s Roasting Spit'),
  ('Master''s Roasting Spit', 'Майстрів рожен', 'Master''s Roasting Spit'),
  ('Warden''s Roasting Spit', 'Вартовий рожен', 'Warden''s Roasting Spit'),
  ('Kingsroad Roasting Spit', 'Королівський рожен', 'Kingsroad Roasting Spit'),
  ('Rough Camp Cauldron', 'Грубий табірний казан', 'Rough Camp Cauldron'),
  ('Plain Camp Cauldron', 'Простий табірний казан', 'Plain Camp Cauldron'),
  ('Sturdy Camp Cauldron', 'Міцний табірний казан', 'Sturdy Camp Cauldron'),
  ('Stout Camp Cauldron', 'Кремезний табірний казан', 'Stout Camp Cauldron'),
  ('Fine Camp Cauldron', 'Добротний табірний казан', 'Fine Camp Cauldron'),
  ('Ranger''s Camp Cauldron', 'Слідопитів табірний казан', 'Ranger''s Camp Cauldron'),
  ('Veteran''s Camp Cauldron', 'Ветеранів табірний казан', 'Veteran''s Camp Cauldron'),
  ('Master''s Camp Cauldron', 'Майстрів табірний казан', 'Master''s Camp Cauldron'),
  ('Warden''s Camp Cauldron', 'Вартовий табірний казан', 'Warden''s Camp Cauldron'),
  ('Kingsroad Camp Cauldron', 'Королівський табірний казан', 'Kingsroad Camp Cauldron'),
  ('Rough Clay Oven', 'Груба глиняна піч', 'Rough Clay Oven'),
  ('Plain Clay Oven', 'Проста глиняна піч', 'Plain Clay Oven'),
  ('Sturdy Clay Oven', 'Міцна глиняна піч', 'Sturdy Clay Oven'),
  ('Stout Clay Oven', 'Кремезна глиняна піч', 'Stout Clay Oven'),
  ('Fine Clay Oven', 'Добротна глиняна піч', 'Fine Clay Oven'),
  ('Ranger''s Clay Oven', 'Слідопитова глиняна піч', 'Ranger''s Clay Oven'),
  ('Veteran''s Clay Oven', 'Ветеранова глиняна піч', 'Veteran''s Clay Oven'),
  ('Master''s Clay Oven', 'Майстрова глиняна піч', 'Master''s Clay Oven'),
  ('Warden''s Clay Oven', 'Вартова глиняна піч', 'Warden''s Clay Oven'),
  ('Kingsroad Clay Oven', 'Королівська глиняна піч', 'Kingsroad Clay Oven'),
  ('Rough Ward Stakes', 'Грубі обережні кілки', 'Rough Ward Stakes'),
  ('Plain Ward Stakes', 'Прості обережні кілки', 'Plain Ward Stakes'),
  ('Sturdy Ward Stakes', 'Міцні обережні кілки', 'Sturdy Ward Stakes'),
  ('Stout Ward Stakes', 'Кремезні обережні кілки', 'Stout Ward Stakes'),
  ('Fine Ward Stakes', 'Добротні обережні кілки', 'Fine Ward Stakes'),
  ('Ranger''s Ward Stakes', 'Слідопитові обережні кілки', 'Ranger''s Ward Stakes'),
  ('Veteran''s Ward Stakes', 'Ветеранові обережні кілки', 'Veteran''s Ward Stakes'),
  ('Master''s Ward Stakes', 'Майстрові обережні кілки', 'Master''s Ward Stakes'),
  ('Warden''s Ward Stakes', 'Вартові обережні кілки', 'Warden''s Ward Stakes'),
  ('Kingsroad Ward Stakes', 'Королівські обережні кілки', 'Kingsroad Ward Stakes'),
  ('Hearth-Stone', 'Камінь вогнища', 'Hearth-Stone'),
  ('Rolled tight it fits behind a saddle. Rolled out it is the best bed for three days in any direction.', 'Скручений тісно, вміщається за сідлом. Розстелений, це найкраще ліжко на три дні дороги в будь-який бік.', 'Rolled tight it fits behind a saddle. Rolled out it is the best bed for three days in any direction.'),
  ('Hide stretched on poles. Rain drums on it and gets no further.', 'Шкура, напнута на жердини. Дощ барабанить по ній і далі не проходить.', 'Hide stretched on poles. Rain drums on it and gets no further.'),
  ('Two forked irons and a turning rod. Whatever goes on it comes off browner.', 'Дві залізні рогачки й прут, що обертається. Що б на нього не потрапило, знімається рум’янішим.', 'Two forked irons and a turning rod. Whatever goes on it comes off browner.'),
  ('Black inside and out. It has boiled more soups than anyone remembers.', 'Чорний усередині й ззовні. Він зварив більше юшок, ніж хтось пам’ятає.', 'Black inside and out. It has boiled more soups than anyone remembers.'),
  ('A dome of fired clay on an iron hoop. Bury it in embers and it bakes like a town oven.', 'Купол із випаленої глини на залізному обручі. Закопайте її в жар, і вона пече, як міська піч.', 'A dome of fired clay on an iron hoop. Bury it in embers and it bakes like a town oven.'),
  ('Six stakes cut with old signs. Things that hunt by night walk around the ring they make.', 'Шість кілків із вирізаними давніми знаками. Те, що полює вночі, обходить коло, яке вони творять.', 'Six stakes cut with old signs. Things that hunt by night walk around the ring they make.'),
  ('A flat stone that stays warm in the snow. Set it in a fire ring and the dark will not come near that fire.', 'Плаский камінь, що лишається теплим навіть у снігу. Покладіть його в коло вогнища, і темрява не підійде до того вогню.', 'A flat stone that stays warm in the snow. Set it in a fire ring and the dark will not come near that fire.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.32.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
