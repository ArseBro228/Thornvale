-- v0.12.3: many more things to craft (Arsen's update 7, point 13). Numbers are guesses. Safe to run again.
-- * New Workshop trade "Jewelry" at the Arcane Workshop (Orrin Vael), made by Gemcutting and Enchanting:
--   rings (Might, Swiftness, Insight), pendants (Ward, Fang, Focus) and artifacts (Idol, Lens), 7 tiers each.
-- * Belts at the General Workshop (Leatherworking), 7 tiers, more potion uses and carry weight.
-- 63 new crafted pieces. Like all crafted gear they roll quality and rarity.

alter table public.recipes drop constraint if exists recipes_kind_check;
alter table public.recipes add constraint recipes_kind_check
  check (kind = any (array['material', 'tool', 'medicine', 'weapon', 'armor', 'ammo', 'gear', 'jewelry']));

create or replace function public.recipe_station(r public.recipes) returns text
language sql stable set search_path = public as $$
  select case
    when r.kind = 'ammo' then 'ranged'
    when r.kind = 'gear' then 'general'
    when r.kind = 'jewelry' then 'arcane'
    when r.kind = 'material' and r.out_id like 'essence%' then 'arcane'
    when r.kind in ('weapon', 'armor') then coalesce((
      select case
        when t.slot = 'weapon' and t.wtype = 'bow' then 'ranged'
        when t.slot = 'weapon' and t.wtype in ('staff', 'wand', 'grimoire') then 'arcane'
        when t.slot = 'weapon' then 'melee'
        when t.slot = 'shield' then 'melee'
        when t.armor_type = 'light' then 'ranged'
        when t.armor_type = 'robe' then 'arcane'
        else 'melee' end
      from public.item_templates t where t.id = r.out_id), 'melee')
    else 'general' end
$$;

-- Tier t: level 1,5,10,...,30; names from that tier's gem, wood and leather.
create temporary table _tier on commit drop as
select t, (array[1, 5, 10, 15, 20, 25, 30])[t] as lvl,
       (array['common', 'common', 'common', 'uncommon', 'uncommon', 'rare', 'rare'])[t] as rar,
       (array['Quartz', 'Amber', 'Jade', 'Garnet', 'Sapphire', 'Moonstone', 'Briar Diamond'])[t] as gem,
       (array['Birch', 'Oak', 'Ash', 'Yew', 'Ironwood', 'Emberpine', 'Elderthorn'])[t] as wood,
       (array['Stitched Hide Belt', 'Light Leather Belt', 'Tough Leather Girdle', 'Heavy Leather Bandolier',
              'Scaled Bandolier', 'Drakehide Bandolier', 'Thornbeast Baldric'])[t] as belt,
       round(20 * t * t)::int as val, round(40 * power(t, 1.7))::int as gold
  from generate_series(1, 7) t;

-- line: id part, slot, name pattern, stat columns, flavor
create temporary table _line (line text, slot text, pat text, prof text, flavor text) on commit drop;
insert into _line values
  ('might',  'ring',     '% Band of Might',     'gemcutting', 'A heavy band. Your grip tightens just wearing it.'),
  ('swift',  'ring',     '% Band of Swiftness', 'gemcutting', 'Light as a thought, and your feet agree.'),
  ('sage',   'ring',     '% Band of Insight',   'gemcutting', 'The stone hums softly when you think hard.'),
  ('ward',   'necklace', '% Ward Amulet',       'gemcutting', 'Set to turn a blade that is aimed at the heart.'),
  ('fang',   'necklace', '% Fang Pendant',      'gemcutting', 'Cut sharp on purpose. Hunters swear by it.'),
  ('focus',  'necklace', '% Focus Pendant',     'gemcutting', 'A calm stone for a busy mind.'),
  ('idol',   'artifact', 'Carved % Idol',       'enchanting', 'A small guardian, carved and then woken with essence.'),
  ('lens',   'artifact', 'Ground % Lens',       'enchanting', 'Look through it and the world slows down a little.');

insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, str, agi, intellect, vit, value, flavor)
select 'craft_' || l.line || '_' || x.t,
       replace(l.pat, '%', case when l.line = 'idol' then x.wood else x.gem end),
       l.slot, x.rar, x.lvl,
       case l.line when 'fang' then x.t else 0 end,
       case l.line when 'ward' then 1 + x.t when 'focus' then (x.t + 1) / 2 when 'idol' then x.t else 0 end,
       case l.line when 'might' then 1 + x.t when 'fang' then (x.t + 1) / 2 else 0 end,
       case l.line when 'swift' then 1 + x.t when 'lens' then (x.t + 1) / 2 else 0 end,
       case l.line when 'sage' then 1 + x.t when 'focus' then 1 + x.t when 'lens' then 1 + x.t else 0 end,
       case l.line when 'might' then (x.t + 1) / 2 when 'swift' then (x.t + 1) / 2 when 'sage' then (x.t + 1) / 2
                   when 'ward' then 1 + x.t when 'idol' then 1 + x.t else 0 end,
       x.val, l.flavor
  from _line l cross join _tier x
on conflict (id) do update set name = excluded.name, slot = excluded.slot, rarity = excluded.rarity, min_level = excluded.min_level,
  atk = excluded.atk, def = excluded.def, str = excluded.str, agi = excluded.agi, intellect = excluded.intellect, vit = excluded.vit,
  value = excluded.value, flavor = excluded.flavor;

insert into public.item_templates (id, name, slot, rarity, min_level, vit, belt_uses, belt_carry, value, flavor)
select 'craft_belt_' || t, belt, 'belt', rar, lvl, t / 2,
       (array[3, 3, 4, 4, 5, 5, 6])[t], (array[40, 55, 70, 90, 110, 135, 160])[t], val,
       'Loops for every bottle you own and a few you will buy.'
  from _tier
on conflict (id) do update set name = excluded.name, rarity = excluded.rarity, min_level = excluded.min_level, vit = excluded.vit,
  belt_uses = excluded.belt_uses, belt_carry = excluded.belt_carry, value = excluded.value, flavor = excluded.flavor;

insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_craft_' || l.line || '_' || x.t, i.name, 'jewelry', 'item', i.id, 1,
       case l.slot
         when 'ring' then jsonb_build_object('ingot_' || x.t, 2, 'cutgem_' || x.t, 1 + x.t / 3)
         when 'necklace' then jsonb_build_object('ingot_' || x.t, 1, 'cutgem_' || x.t, 2 + x.t / 3)
         else jsonb_build_object('essence_' || x.t, 2 + x.t / 2, 'cutgem_' || x.t, 1,
                                 case when l.line = 'idol' then 'plank_' || x.t else 'ingot_' || x.t end, 2) end,
       x.gold, x.t, 800 + x.t
         + 10 * array_position(array['might', 'swift', 'sage', 'ward', 'fang', 'focus', 'idol', 'lens'], l.line),
       l.prof, public.prof_need(x.t), 'arcane'
  from _line l cross join _tier x join public.item_templates i on i.id = 'craft_' || l.line || '_' || x.t
on conflict (id) do update set name = excluded.name, kind = excluded.kind, inputs = excluded.inputs, gold = excluded.gold,
  tier = excluded.tier, sort = excluded.sort, prof = excluded.prof, prof_level = excluded.prof_level, station = excluded.station;

insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_craft_belt_' || x.t, i.name, 'gear', 'item', i.id, 1,
       jsonb_build_object('leather_' || x.t, 2 + x.t, 'ingot_' || x.t, 1), x.gold, x.t, 720 + x.t,
       'leatherworking', public.prof_need(x.t), 'general'
  from _tier x join public.item_templates i on i.id = 'craft_belt_' || x.t
on conflict (id) do update set name = excluded.name, kind = excluded.kind, inputs = excluded.inputs, gold = excluded.gold,
  tier = excluded.tier, sort = excluded.sort, prof = excluded.prof, prof_level = excluded.prof_level, station = excluded.station;
