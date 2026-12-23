-- "Tools, belts, bags, camp gear and arrows": the last things the workshops make by hand get shapes too (Arsen, 2026-12-23: "come up with a system like this for everything"). A pickaxe can
-- be a Mattock or a Prospector's Hammer, a belt a Sash or a Money Belt, a tent a Yurt, arrows can whistle. Tools take the wood of a handle as their nature, belts and backpacks a lining of
-- leather. Everything goes through the functions of tempers (0273) and shapes (0289). Re-runnable. How it works: docs/DEVELOPMENT.md, "Tools, bags, camp gear and arrows".

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. The shapes. k2 is the second number of a belt or a backpack: what a belt carries of each remedy, the space for resources.
-- ---------------------------------------------------------------------------------------------------------------
alter table public.shapes add column if not exists k2 numeric;
-- >>> shapes (written by scripts/shapes/gen.mjs)
insert into public.shape_words (mat, tier, word) values
  ('tool', 1, 'Copper'), ('tool', 2, 'Iron'), ('tool', 3, 'Silver'), ('tool', 4, 'Blackiron'), ('tool', 5, 'Starsilver'), ('tool', 6, 'Emberite'), ('tool', 7, 'Thornheart'), ('tool', 8, 'Rimesteel'), ('tool', 9, 'Duskiron'), ('tool', 10, 'Moonsteel'), ('tool', 11, 'Skyforge'), ('tool', 12, 'Sunbrass'), ('tool', 13, 'Heartstone'), ('tool', 14, 'Kingsgold'), ('tool', 15, 'Vaelsteel'), ('tool', 16, 'Godmarrow'), ('tool', 17, 'Gloomsilver'), ('tool', 18, 'Worldsteel'),
  ('arrow', 1, 'Rough'), ('arrow', 2, 'Iron'), ('arrow', 3, 'Pitch'), ('arrow', 4, 'Steel'), ('arrow', 5, 'Rime'), ('arrow', 6, 'Hardened'), ('arrow', 7, 'Stormcrag'), ('arrow', 8, 'Thornheart'), ('arrow', 9, 'Rimesteel'), ('arrow', 10, 'Duskiron'), ('arrow', 11, 'Moonsteel'), ('arrow', 12, 'Skyforge'), ('arrow', 13, 'Sunbrass'), ('arrow', 14, 'Heartstone'), ('arrow', 15, 'Kingsgold'), ('arrow', 16, 'Vaelsteel'), ('arrow', 17, 'Godmarrow'), ('arrow', 18, 'Gloomsilver'), ('arrow', 19, 'Worldsteel')
on conflict (mat, tier) do update set word = excluded.word;
insert into public.shapes (id, family, no, name, mat, need, k, k2, speed, mods) values
  ('lightpick', 'tool_pick', 1, 'Light Pick', 'tool', 5, 1, null, 0, '{"w_speed":0.1,"w_yield":-0.06}'),
  ('mattock', 'tool_pick', 2, 'Mattock', 'tool', 15, 1, null, 0, '{"w_yield":0.09,"w_speed":-0.07}'),
  ('prospector', 'tool_pick', 3, 'Prospector''s Hammer', 'tool', 25, 1, null, 0, '{"w_finesse":0.06,"w_speed":-0.06}'),
  ('hatchet', 'tool_axe', 1, 'Hatchet', 'tool', 5, 1, null, 0, '{"w_speed":0.1,"w_yield":-0.06}'),
  ('splittingaxe', 'tool_axe', 2, 'Splitting Axe', 'tool', 15, 1, null, 0, '{"w_yield":0.09,"w_speed":-0.07}'),
  ('billhook', 'tool_axe', 3, 'Billhook', 'tool', 25, 1, null, 0, '{"w_steady":0.14,"w_speed":-0.04}'),
  ('grasshook', 'tool_sickle', 1, 'Grass Hook', 'tool', 5, 1, null, 0, '{"w_speed":0.1,"w_yield":-0.06}'),
  ('pruners', 'tool_sickle', 2, 'Pruning Shears', 'tool', 15, 1, null, 0, '{"w_steady":0.14,"w_speed":-0.04}'),
  ('herbknife', 'tool_sickle', 3, 'Herb Knife', 'tool', 25, 1, null, 0, '{"w_finesse":0.06,"w_speed":-0.06}'),
  ('guthook', 'tool_skinknife', 1, 'Gut Hook', 'tool', 5, 1, null, 0, '{"w_speed":0.1,"w_yield":-0.06}'),
  ('flenser', 'tool_skinknife', 2, 'Flensing Knife', 'tool', 15, 1, null, 0, '{"w_yield":0.09,"w_speed":-0.07}'),
  ('ulu', 'tool_skinknife', 3, 'Ulu', 'tool', 25, 1, null, 0, '{"w_finesse":0.06,"w_speed":-0.06}'),
  ('whiprod', 'tool_fishrod', 1, 'Whip Rod', 'carved', 5, 1, null, 0, '{"w_speed":0.1,"w_yield":-0.06}'),
  ('handnet', 'tool_fishrod', 2, 'Hand Net', 'carved', 15, 1, null, 0, '{"w_yield":0.09,"w_speed":-0.07}'),
  ('flyrod', 'tool_fishrod', 3, 'Fly Rod', 'carved', 25, 1, null, 0, '{"w_finesse":0.06,"w_speed":-0.06}'),
  ('handhammer', 'tool_hammer', 1, 'Hand Hammer', 'tool', 5, 1, null, 0, '{"w_speed":0.14,"w_finesse":-0.03}'),
  ('tongs', 'tool_hammer', 2, 'Smith''s Tongs', 'tool', 15, 1, null, 0, '{"w_steady":0.1,"w_speed":-0.06}'),
  ('planisher', 'tool_hammer', 3, 'Planishing Hammer', 'tool', 25, 1, null, 0, '{"w_finesse":0.05,"w_speed":-0.08}'),
  ('twomansaw', 'tool_saw', 1, 'Two-Man Saw', 'tool', 5, 1, null, 0, '{"w_speed":0.14,"w_finesse":-0.03}'),
  ('handplane', 'tool_saw', 2, 'Hand Plane', 'tool', 15, 1, null, 0, '{"w_thrift":0.05,"w_speed":-0.08}'),
  ('fretsaw', 'tool_saw', 3, 'Fretsaw', 'tool', 25, 1, null, 0, '{"w_finesse":0.05,"w_speed":-0.08}'),
  ('shears', 'tool_needle', 1, 'Tailor''s Shears', 'tool', 5, 1, null, 0, '{"w_speed":0.14,"w_finesse":-0.03}'),
  ('thimble', 'tool_needle', 2, 'Thimble', 'tool', 15, 1, null, 0, '{"w_steady":0.1,"w_speed":-0.06}'),
  ('spindle', 'tool_needle', 3, 'Spindle', 'tool', 25, 1, null, 0, '{"w_thrift":0.05,"w_speed":-0.08}'),
  ('hidescraper', 'tool_knife', 1, 'Hide Scraper', 'tool', 5, 1, null, 0, '{"w_speed":0.14,"w_finesse":-0.03}'),
  ('roundknife', 'tool_knife', 2, 'Round Knife', 'tool', 15, 1, null, 0, '{"w_thrift":0.05,"w_speed":-0.08}'),
  ('awl', 'tool_knife', 3, 'Awl', 'tool', 25, 1, null, 0, '{"w_finesse":0.05,"w_speed":-0.08}'),
  ('grindwheel', 'tool_chisel', 1, 'Grinding Wheel', 'tool', 5, 1, null, 0, '{"w_speed":0.14,"w_finesse":-0.03}'),
  ('tweezers', 'tool_chisel', 2, 'Tweezers', 'tool', 15, 1, null, 0, '{"w_steady":0.1,"w_speed":-0.06}'),
  ('loupe', 'tool_chisel', 3, 'Loupe', 'tool', 25, 1, null, 0, '{"w_finesse":0.05,"w_speed":-0.08}'),
  ('handmill', 'tool_mortar', 1, 'Hand Mill', 'tool', 5, 1, null, 0, '{"w_speed":0.14,"w_finesse":-0.03}'),
  ('scales', 'tool_mortar', 2, 'Scales', 'tool', 15, 1, null, 0, '{"w_thrift":0.05,"w_speed":-0.08}'),
  ('alembic', 'tool_mortar', 3, 'Alembic', 'tool', 25, 1, null, 0, '{"w_finesse":0.05,"w_speed":-0.08}'),
  ('skillet', 'tool_cookpot', 1, 'Skillet', 'tool', 5, 1, null, 0, '{"w_speed":0.14,"w_finesse":-0.03}'),
  ('chefknife', 'tool_cookpot', 2, 'Chef''s Knife', 'tool', 15, 1, null, 0, '{"w_thrift":0.05,"w_speed":-0.08}'),
  ('tastespoon', 'tool_cookpot', 3, 'Tasting Spoon', 'tool', 25, 1, null, 0, '{"w_finesse":0.05,"w_speed":-0.08}'),
  ('runeburin', 'tool_rod', 1, 'Rune Burin', 'tool', 5, 1, null, 0, '{"w_speed":0.14,"w_finesse":-0.03}'),
  ('tuningfork', 'tool_rod', 2, 'Tuning Fork', 'tool', 15, 1, null, 0, '{"w_steady":0.1,"w_speed":-0.06}'),
  ('dowsing', 'tool_rod', 3, 'Dowsing Fork', 'tool', 25, 1, null, 0, '{"w_finesse":0.05,"w_speed":-0.08}'),
  ('flaskbelt', 'belt', 1, 'Flask Belt', 'hide', 5, 1.3, 0.65, 0, '{}'),
  ('sash', 'belt', 2, 'Sash', 'hide', 15, 0.8, 0.8, 0, '{"dodge":0.012}'),
  ('moneybelt', 'belt', 3, 'Money Belt', 'hide', 25, 0.8, 0.8, 0, '{"gold_pct":0.06}'),
  ('knifebelt', 'belt', 4, 'Knife Belt', 'hide', 40, 0.8, 0.8, 0, '{"first_strike":0.06}'),
  ('toolbelt', 'belt', 5, 'Tool Belt', 'hide', 55, 0.8, 0.8, 0, '{"wa_speed":0.06}'),
  ('doublebag', 'pack', 1, 'Double Bag', 'hide', 5, 1.2, 0.7, 0, '{}'),
  ('packbasket', 'pack', 2, 'Pack Basket', 'hide', 15, 0.7, 1.35, 0, '{}'),
  ('scoutpack', 'pack', 3, 'Scout''s Pack', 'hide', 25, 0.8, 0.8, 0, '{"dodge":0.012}'),
  ('healerbag', 'pack', 4, 'Healer''s Bag', 'hide', 40, 0.8, 0.8, 0, '{"heal_pow":0.03}'),
  ('peddlerbox', 'pack', 5, 'Peddler''s Box', 'hide', 55, 0.8, 0.8, 0, '{"gold_pct":0.06}'),
  ('hammock', 'camp_bedroll', 1, 'Hammock', 'hide', 5, 0.8, null, 0, '{"c_dark":0.12}'),
  ('sheepskins', 'camp_bedroll', 2, 'Sheepskins', 'hide', 15, 1.25, null, 0, '{"c_dark":-0.08}'),
  ('yurt', 'camp_tent', 1, 'Yurt', 'hide', 5, 0.8, null, 0, '{"c_rest":0.1}'),
  ('leanto', 'camp_tent', 2, 'Lean-To', 'hide', 15, 0.75, null, 0, '{"c_ward":0.3}'),
  ('grill', 'camp_spit', 1, 'Grill', 'tool', 5, 0.8, null, 0, '{"c_fire":0.15}'),
  ('smoker', 'camp_spit', 2, 'Smoker', 'tool', 15, 0.8, null, 0, '{"c_ward":0.2}'),
  ('samovar', 'camp_cauldron', 1, 'Samovar', 'tool', 5, 0.8, null, 0, '{"c_rest":0.08}'),
  ('tripod', 'camp_cauldron', 2, 'Tripod Kettle', 'tool', 15, 1.2, null, 0, '{"c_fire":-0.12}'),
  ('breadoven', 'camp_oven', 1, 'Bread Oven', 'tool', 5, 1.2, null, 0, '{"c_fire":-0.12}'),
  ('brazier', 'camp_oven', 2, 'Brazier', 'tool', 15, 0.8, null, 0, '{"c_dark":0.1}'),
  ('scarecrow', 'camp_wards', 1, 'Scarecrow', 'carved', 5, 1.2, null, 0, '{"c_rest":-0.06}'),
  ('bellline', 'camp_wards', 2, 'Bell Line', 'carved', 15, 0.8, null, 0, '{"c_rest":0.08}'),
  ('flightarrows', 'arrows', 1, 'Flight Arrows', 'arrow', 5, 0.85, null, 0, '{"far:dmg":0.04}'),
  ('whistlers', 'arrows', 2, 'Whistling Arrows', 'arrow', 15, 0.85, null, 0, '{"early:dmg":0.07}'),
  ('blunts', 'arrows', 3, 'Blunt Arrows', 'arrow', 25, 0.85, null, 0, '{"broke:dmg":0.08}'),
  ('forkheads', 'arrows', 4, 'Forked Arrows', 'arrow', 40, 0.85, null, 0, '{"lo:dmg":0.07}'),
  ('hookheads', 'arrows', 5, 'Hooked Arrows', 'arrow', 55, 0.85, null, 0, '{"dot:dmg":0.05}')
on conflict (id) do update set family = excluded.family, no = excluded.no, name = excluded.name, mat = excluded.mat, need = excluded.need, k = excluded.k, k2 = excluded.k2, speed = excluded.speed, mods = excluded.mods;
-- <<< shapes

/** The tier of a template. Tools and camp gear are for everybody (level 1), so their tier stands in a column of its own. */
create or replace function public.tpl_tier(t public.item_templates) returns int language sql immutable set search_path to 'public' as $$
  select coalesce(t.tool_tier, public.level_tier(greatest(1, t.min_level)))
$$;
/** The number of an arrow pattern: two of them are of the fifth tier, so their names go by this. */
create or replace function public.arrow_no(p_id text) returns int language sql immutable set search_path to 'public' as $$
  select array_position(array['arrows_rough', 'arrows_broadhead', 'arrows_fire', 'arrows_barbed', 'arrows_frost', 'arrows_bodkin', 'arrows_storm', 'arrows_thorn', 'arrows_rime', 'arrows_dusk', 'arrows_moon',
    'arrows_sky', 'arrows_sun', 'arrows_heart', 'arrows_king', 'arrows_vael', 'arrows_marrow', 'arrows_gloom', 'arrows_world'], p_id)
$$;
revoke all on function public.tpl_tier(public.item_templates), public.arrow_no(text) from public, anon, authenticated;

select pg_temp.patch('public.shape_family(item_templates)', $a$(might|swift|sage|fang|ward|focus|idol|lens)_\d') end$a$, $b$(might|swift|sage|fang|ward|focus|idol|lens)_\d')
              when t.slot = 'tool' then 'tool_' || t.tool_kind when t.slot = 'camp' then 'camp_' || t.camp_kind when t.slot = 'arrows' then 'arrows'
              when t.id ~ '^craft_belt_\d' then 'belt' when t.id ~ '^craft_pack_\d' then 'pack' end$b$);
select pg_temp.patch('public.shape_numbers(item_templates, shapes)', $a$w.tier = public.level_tier(greatest(1, b.min_level)))$a$, $b$w.tier = case when b.slot = 'arrows' then public.arrow_no(b.id) else public.tpl_tier(b) end)$b$);
select pg_temp.patch('public.shape_numbers(item_templates, shapes)', $a$  return n;$a$, $b$  if b.slot in ('belt', 'backpack') then   /* v0385 */
    n.belt_uses := greatest(1, round(b.belt_uses * s.k))::int; n.belt_carry := round(b.belt_carry * coalesce(s.k2, s.k))::int;
    n.capacity := round(b.capacity * s.k)::int; n.res_capacity := round(b.res_capacity * coalesce(s.k2, s.k))::int;
    if b.slot = 'belt' then n.capacity := b.capacity; n.res_capacity := b.res_capacity; else n.belt_uses := b.belt_uses; n.belt_carry := b.belt_carry; end if;
  end if;
  return n;$b$);
select pg_temp.patch('public.shapes_refresh()', $a$spikes = n.spikes,$a$, $b$spikes = n.spikes, belt_uses = n.belt_uses, belt_carry = n.belt_carry, capacity = n.capacity, res_capacity = n.res_capacity,$b$);
-- A shape somebody has made is a template of its own: whoever picks a tool by its tier must not pick those.
select pg_temp.patch('public.tool_find(uuid, integer, integer)', $a$where slot = 'tool' and$a$, $b$where base_id is null and slot = 'tool' and$b$);
select pg_temp.patch('public.junk_refresh(text)', $a$where x.slot = 'tool' and$a$, $b$where x.base_id is null and x.slot = 'tool' and$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 2. Tools: the lines of a shape work like the rolled ones; what it takes is felt too
-- ---------------------------------------------------------------------------------------------------------------
/** What the shapes of the worn things give to a kind of work: the tool of that work itself, and the wa_* lines of a belt. A better make gives more and takes no more. */
create or replace function public.shape_work(cid uuid, p_kind text) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select coalesce(jsonb_object_agg(s.key, s.v), '{}'::jsonb) from (
    select 'w_' || split_part(e.key, '_', 2) as key, sum(e.value::numeric * case when e.value::numeric > 0 then public.quality_power(i.quality) else 1 end) v
      from public.inventory i join public.item_templates t on t.id = i.item_id cross join lateral jsonb_each_text(t.mods) e
     where i.character_id = cid and t.shape is not null and (i.equip_slot = 'tool_' || p_kind and e.key like 'w\_%' or i.equipped and t.slot = 'belt' and e.key like 'wa\_%')
     group by 1) s
$$;
revoke all on function public.shape_work(uuid, text) from public, anon, authenticated;
select pg_temp.patch('public.tool_work(uuid, text)', $a$    from (select 'w_' || split_part(x.key, '_', 2) as key, sum(x.value::numeric) as v
            from public.inventory i, jsonb_each_text(i.bonus) x
           where i.character_id = cid and jsonb_typeof(i.bonus) = 'object'
             and (i.equip_slot like 'tool\_%' or i.equip_slot in ('ring1', 'ring2', 'necklace', 'artifact'))
             and ((x.key like 'w\_%' and i.equip_slot = 'tool_' || k)
                  or x.key like 'wa\_%'
                  or (x.key like 'wg\_%' and public.work_family(k) = 'g')
                  or (x.key like 'wc\_%' and public.work_family(k) = 'c'))
           group by 1) e;$a$, $b$    from (select y.key, sum(y.v) as v from (
          select 'w_' || split_part(x.key, '_', 2) as key, x.value::numeric as v
            from public.inventory i, jsonb_each_text(i.bonus) x
           where i.character_id = cid and jsonb_typeof(i.bonus) = 'object'
             and (i.equip_slot like 'tool\_%' or i.equip_slot in ('ring1', 'ring2', 'necklace', 'artifact'))
             and ((x.key like 'w\_%' and i.equip_slot = 'tool_' || k)
                  or x.key like 'wa\_%'
                  or (x.key like 'wg\_%' and public.work_family(k) = 'g')
                  or (x.key like 'wc\_%' and public.work_family(k) = 'c'))
          union all select z.key, z.value::numeric from jsonb_each_text(public.shape_work(cid, k)) z   /* v0385 */
        ) y group by 1) e;$b$);
-- A line below zero: now and then a find is smaller, cooking takes longer and comes out plainer.
select pg_temp.patch('public.gather_finish_v0206(uuid)', $a$      n := least(n + floor(n * x_side + public.rnd())::int, free);  /* v0200 side */$a$, $b$      if x_extra < 0 then n := greatest(0, n - (public.rnd() < -x_extra)::int); end if;   /* v0385: a tool that costs yield */
      n := least(n + floor(n * x_side + public.rnd())::int, free);  /* v0200 side */$b$);
select pg_temp.patch('public.tool_stat(uuid, text, text)', $a$return greatest(0, (r ->> p_stat)::numeric);$a$, $b$return greatest(-0.5, (r ->> p_stat)::numeric);$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Natures: the wood of a tool's handle, the leather a belt or a backpack is lined with
-- ---------------------------------------------------------------------------------------------------------------
alter table public.tempers add column if not exists work jsonb;
-- How much of a rolled line of the same tier (work_base) each wood gives: one line, two or three.
update public.tempers t set work = v.work from (values
  ('plank_1', '{"w_speed": 0.8}'::jsonb), ('plank_2', '{"w_steady": 0.8}'), ('plank_3', '{"w_speed": 0.5, "w_steady": 0.5}'), ('plank_4', '{"w_finesse": 0.8}'), ('plank_5', '{"w_yield": 0.8}'), ('plank_6', '{"w_learn": 0.8}'),
  ('plank_7', '{"w_speed": 0.5, "w_yield": 0.5}'), ('plank_11', '{"w_speed": 0.5, "w_finesse": 0.5}'), ('plank_8', '{"w_finesse": 0.5, "w_learn": 0.5}'), ('plank_12', '{"w_speed": 0.5, "w_learn": 0.5}'), ('plank_9', '{"w_yield": 0.5, "w_finesse": 0.5}'),
  ('plank_13', '{"w_yield": 0.5, "w_learn": 0.5}'), ('plank_10', '{"w_steady": 0.5, "w_learn": 0.5}'), ('plank_14', '{"w_finesse": 0.5, "w_steady": 0.5}'), ('plank_15', '{"w_yield": 0.5, "w_steady": 0.5}'),
  ('plank_16', '{"w_speed": 0.37, "w_yield": 0.37, "w_finesse": 0.37}'), ('plank_17', '{"w_finesse": 0.37, "w_steady": 0.37, "w_learn": 0.37}'), ('plank_18', '{"w_speed": 0.37, "w_yield": 0.37, "w_steady": 0.37}')) v(id, work)
 where t.id = v.id and t.work is null;
select pg_temp.patch('public.temper_family(item_templates)', $a$when t.slot in ('ring', 'necklace', 'artifact') then 'cutgem'$a$, $b$when t.slot in ('ring', 'necklace', 'artifact') then 'cutgem'
    when t.slot = 'tool' then 'plank' when t.slot in ('belt', 'backpack') then 'leather'$b$);
select pg_temp.patch('public.temper_line(text, item_templates)', $a$  if t.slot = 'weapon' then$a$, $b$  if t.slot = 'tool' then   /* v0385 */
    return coalesce((select jsonb_object_agg(e.key, round(public.work_base(e.key, public.tpl_tier(t)) * e.value::numeric, 3)) from jsonb_each_text(m.work) e), '{}'::jsonb);
  end if;
  if t.slot = 'weapon' then$b$);
select pg_temp.patch('public.temper_line(text, item_templates)', $a$when t.slot in ('necklace', 'artifact') then 0.6 else 0.5 end$a$, $b$when t.slot in ('necklace', 'artifact') then 0.6 when t.slot in ('belt', 'backpack') then 0.35 else 0.5 end$b$);
select pg_temp.patch('public.temper_units(item_templates)', $a$public.level_tier(greatest(1, t.min_level))$a$, $b$public.tpl_tier(t)$b$);
select pg_temp.patch('public.temper_units(item_templates)', $a$when t.slot in ('ring', 'necklace', 'artifact') then 0.5$a$, $b$when t.slot in ('ring', 'necklace', 'artifact', 'tool') then 0.5$b$);
select pg_temp.patch('public.temper_fee(item_templates)', $a$public.level_tier(greatest(1, t.min_level))$a$, $b$public.tpl_tier(t)$b$);
select pg_temp.patch('public.temper_put(uuid, bigint, text)', $a$public.level_tier(greatest(1, t.min_level))$a$, $b$public.tpl_tier(t)$b$);
select pg_temp.patch('public.dismantle_yield(inventory, item_templates)', $a$tier int := public.level_tier(greatest(1, t.min_level));$a$, $b$tier int := public.tpl_tier(t);$b$);
select pg_temp.patch('public.dismantle_yield(inventory, item_templates)', $a$  elsif t.slot in ('shield', 'tool') then mat := 'ingot';$a$, $b$  elsif t.slot in ('shield', 'tool') then mat := 'ingot';
  elsif t.slot = 'camp' then mat := case when t.camp_kind in ('spit', 'cauldron', 'oven') then 'ingot' when t.camp_kind = 'wards' then 'plank' when t.camp_kind = 'tent' then 'cloth' else 'leather' end;   /* v0385 */$b$);
/** Weapons, shields, armor and jewelry take a heart; tools, belts and backpacks do not. */
create or replace function public.takes_heart(t public.item_templates) returns boolean language sql immutable set search_path to 'public' as $$
  select public.temper_family(t) is not null and t.slot not in ('tool', 'belt', 'backpack')
$$;
revoke all on function public.takes_heart(public.item_templates) from public, anon, authenticated;
select pg_temp.patch('public.heart_check(text, text, item_templates)', $a$public.temper_family(t) is null$a$, $b$not public.takes_heart(t)$b$);
select pg_temp.patch('public.heart_line(text, item_templates)', $a$public.temper_family(t) is null$a$, $b$not public.takes_heart(t)$b$);
select pg_temp.patch('public.heart_luck(bigint, text)', $a$public.temper_family(t) is null$a$, $b$not public.takes_heart(t)$b$);
-- The General Workshop fits handles and linings to finished tools, belts and backpacks; the three gear workshops and the Jewelry Workshop do the rest.
select pg_temp.patch('public.temper_item(bigint, text, text)', $a$p_station not in ('melee', 'ranged', 'arcane', 'jewelry') then$a$, $b$p_station not in ('melee', 'ranged', 'arcane', 'jewelry', 'general') then$b$);
select pg_temp.patch('public.temper_item(bigint, text, text)', $a$  m := public.temper_check(c.id, p_temper, t);$a$, $b$  if (p_station = 'general') is distinct from (t.slot in ('tool', 'belt', 'backpack')) and public.temper_family(t) is not null then
    raise exception 'No workshop has a pattern for that' using detail = public.err_ev('e_no_workshop_has_pattern', '[]'::jsonb);
  end if;
  m := public.temper_check(c.id, p_temper, t);$b$);
select pg_temp.patch('public.temper_item(bigint, text, text)', $a$if greatest(1, t.min_level) > shop.max_level then$a$, $b$if public.tier_level(public.tpl_tier(t)) > shop.max_level then$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Camp gear: k_<kind> is what is left of what the piece does, c_* works at the whole camp. Both stand beside the tiers in the gear of a camp.
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.camp_kit(cid uuid) returns jsonb language sql stable security definer set search_path to 'public' as $$
  with g as (select t.camp_kind, t.tool_tier, t.mods, s.k from public.inventory i join public.item_templates t on t.id = i.item_id left join public.shapes s on s.id = t.shape
              where i.character_id = cid and i.equip_slot like 'camp\_%' and t.slot = 'camp')
  select coalesce(jsonb_object_agg(x.key, x.v), '{}'::jsonb) from (
    select camp_kind as key, tool_tier::numeric v from g
    union all select 'k_' || camp_kind, k from g where k <> 1
    union all select e.key, sum(e.value::numeric) from g cross join lateral jsonb_each_text(g.mods) e where e.key like 'c\_%' group by 1) x
$$;
/** A number of the gear of a camp, or what stands for "nothing of the kind". */
create or replace function public.camp_num(gear jsonb, p_key text, p_else numeric default 0) returns numeric language sql immutable set search_path to 'public' as $$
  select coalesce((gear ->> p_key)::numeric, p_else)
$$;
revoke all on function public.camp_kit(uuid), public.camp_num(jsonb, text, numeric) from public, anon, authenticated;
select pg_temp.patch('public.camp_parts(integer, boolean, numeric, jsonb)', $a$greatest(0, 1 - public.ct('camp_tent_tier') * tent)$a$, $b$greatest(0, 1 - public.ct('camp_tent_tier') * tent * public.camp_num(gear, 'k_tent', 1)) * greatest(0, 1 - public.camp_num(gear, 'c_dark')) /* v0385 */$b$);
select pg_temp.patch('public.camp_parts(integer, boolean, numeric, jsonb)', $a$regen := regen * (public.ct('camp_bed_base') + public.ct('camp_bed_tier') * (bed - 1)); end if;$a$,
  $b$regen := regen * (1 + (public.ct('camp_bed_base') + public.ct('camp_bed_tier') * (bed - 1) - 1) * public.camp_num(gear, 'k_bedroll', 1)); end if;
  regen := regen * greatest(0.5, 1 + public.camp_num(gear, 'c_rest'));$b$);
select pg_temp.patch('public.camp_station_q(uuid, text, boolean)', $a$public.tier_pow((public.hero_camp_gear(c) ->> public.camp_station(p_method))::numeric))$a$,
  $b$public.tier_pow((public.hero_camp_gear(c) ->> public.camp_station(p_method))::numeric)) * public.camp_num(public.hero_camp_gear(c), 'k_' || public.camp_station(p_method), 1)$b$);
select pg_temp.patch('public.night_watch(uuid)', $a$public.tier_pow(coalesce((public.hero_camp_gear(c) ->> 'wards')::numeric, 0))); end if;$a$,
  $b$public.tier_pow(coalesce((public.hero_camp_gear(c) ->> 'wards')::numeric, 0)) * public.camp_num(public.hero_camp_gear(c), 'k_wards', 1)) * (1 + public.camp_num(public.hero_camp_gear(c), 'c_ward')); end if;$b$);
select pg_temp.patch('public.camp_make()', $a$make_interval(secs => n * public.ct('camp_wood_secs'))$a$, $b$make_interval(secs => n * public.ct('camp_wood_secs') * (1 + public.camp_num(public.camp_kit(c.id), 'c_fire')))$b$);
select pg_temp.patch('public.camp_feed(integer)', $a$  room := public.ct('camp_max_hours')$a$, $b$  per := per * (1 + public.camp_num(k.gear, 'c_fire'));   /* v0385 */
  room := public.ct('camp_max_hours')$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 5. Arrows: the head on the string gives its line in the fight, beside those of the gear
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.arrow_lines(cid uuid) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  if not exists (select 1 from public.inventory i join public.item_templates t on t.id = i.item_id where i.character_id = cid and i.equip_slot in ('hand1', 'hand2') and t.wtype = 'bow' and coalesce(i.durability, 1) > 0) then
    return '{}'::jsonb;
  end if;
  return coalesce((select t.mods from public.arrow_current(cid) a join public.item_templates t on t.id = a.item_id where t.shape is not null), '{}'::jsonb);
end $$;
revoke all on function public.arrow_lines(uuid) from public, anon, authenticated;
select pg_temp.patch('public.when_map(uuid)', $a$t.shape is not null and position(':' in e.key) > 0 /* v0380 */$a$, $b$t.shape is not null and position(':' in e.key) > 0 /* v0380 */
      union all
      select e.key, e.value::numeric from jsonb_each_text(public.arrow_lines(cid)) e /* v0385 */$b$);
select public.shapes_refresh();
-- ---- Ukrainian (written by scripts/l10n0293/gen.mjs) ----
-- Interface, patch notes and journal lines (96)
with t(k, uk, src) as (values
  ('Skinning Knife', 'Ніж для свіжування', 'Skinning Knife'),
  ('Fishing Rod', 'Вудка', 'Fishing Rod'),
  ('Smithing Hammer', 'Ковальський молот', 'Smithing Hammer'),
  ('Carpenter''s Saw', 'Теслярська пилка', 'Carpenter''s Saw'),
  ('Tailor''s Needle', 'Кравецька голка', 'Tailor''s Needle'),
  ('Tanner''s Knife', 'Чинбарський ніж', 'Tanner''s Knife'),
  ('Gem Chisel', 'Різець ювеліра', 'Gem Chisel'),
  ('Mortar and Pestle', 'Ступка з товкачиком', 'Mortar and Pestle'),
  ('Chef''s Pot', 'Казан кухаря', 'Chef''s Pot'),
  ('Enchanter''s Rod', 'Жезл зачарувальника', 'Enchanter''s Rod'),
  ('Roasting Spit', 'Рожен', 'Roasting Spit'),
  ('Camp Cauldron', 'Табірний казан', 'Camp Cauldron'),
  ('Camp Oven', 'Табірна піч', 'Camp Oven'),
  ('Ward Stakes', 'Обережні кілки', 'Ward Stakes'),
  ('{0}% more uses in a fight', 'на {0}% більше використань у бою', '{0}% more uses in a fight'),
  ('{0}% fewer uses in a fight', 'на {0}% менше використань у бою', '{0}% fewer uses in a fight'),
  ('carries {0}% more of each remedy', 'вміщує на {0}% більше кожних ліків', 'carries {0}% more of each remedy'),
  ('carries {0}% less of each remedy', 'вміщує на {0}% менше кожних ліків', 'carries {0}% less of each remedy'),
  ('{0}% more bag slots', 'на {0}% більше місць у сумці', '{0}% more bag slots'),
  ('{0}% fewer bag slots', 'на {0}% менше місць у сумці', '{0}% fewer bag slots'),
  ('{0}% more space for resources', 'на {0}% більше місця для ресурсів', '{0}% more space for resources'),
  ('{0}% less space for resources', 'на {0}% менше місця для ресурсів', '{0}% less space for resources'),
  ('its healing is {0}% stronger', 'лікування в таборі на {0}% сильніше', 'its healing is {0}% stronger'),
  ('its healing is {0}% weaker', 'лікування в таборі на {0}% слабше', 'its healing is {0}% weaker'),
  ('its shelter is {0}% better', 'прихисток на {0}% кращий', 'its shelter is {0}% better'),
  ('its shelter is {0}% worse', 'прихисток на {0}% гірший', 'its shelter is {0}% worse'),
  ('keeps the dark away {0}% better', 'тримає темряву осторонь на {0}% краще', 'keeps the dark away {0}% better'),
  ('keeps the dark away {0}% worse', 'тримає темряву осторонь на {0}% гірше', 'keeps the dark away {0}% worse'),
  ('its bonus to cooking is {0}% higher', 'перевага в куховарстві на {0}% більша', 'its bonus to cooking is {0}% higher'),
  ('its bonus to cooking is {0}% lower', 'перевага в куховарстві на {0}% менша', 'its bonus to cooking is {0}% lower'),
  ('{0}% more gloom at your camp', 'на {0}% більше мороку у вашому таборі', '{0}% more gloom at your camp'),
  ('{0}% less gloom at your camp', 'на {0}% менше мороку у вашому таборі', '{0}% less gloom at your camp'),
  ('{0}% more healing at your camp', 'на {0}% більше лікування у вашому таборі', '{0}% more healing at your camp'),
  ('{0}% less healing at your camp', 'на {0}% менше лікування у вашому таборі', '{0}% less healing at your camp'),
  ('the dark finds you at your camp {0}% later', 'темрява знаходить вас у таборі на {0}% пізніше', 'the dark finds you at your camp {0}% later'),
  ('the dark finds you at your camp {0}% sooner', 'темрява знаходить вас у таборі на {0}% раніше', 'the dark finds you at your camp {0}% sooner'),
  ('logs burn {0}% longer', 'дрова горять на {0}% довше', 'logs burn {0}% longer'),
  ('logs burn {0}% shorter', 'дрова горять на {0}% менше', 'logs burn {0}% shorter'),
  ('All shapes take the same materials. More skill opens more of them.', 'На всі форми йдуть однакові матеріали. Що вища навичка, то більше форм відкрито.', 'All shapes take the same materials. More skill opens more of them.'),
  ('Gathering tools', 'Інструменти збирачів', 'Gathering tools'),
  ('Crafting tools', 'Інструменти ремісників', 'Crafting tools'),
  ('Belts and backpacks', 'Пояси й наплічники', 'Belts and backpacks'),
  ('For {0} in places of the {1} tier', '{0}: місця рангу «{1}»', 'For {0} in places of the {1} tier'),
  ('Handle', 'Руків''я', 'Handle'),
  ('A plain handle', 'Просте руків''я', 'A plain handle'),
  ('Nothing special. It can get a better one later.', 'Нічого особливого. Краще руків''я можна приробити й пізніше.', 'Nothing special. It can get a better one later.'),
  ('With a plain handle: it does its work, no more.', 'Із простим руків''ям: робить свою справу, і все.', 'With a plain handle: it does its work, no more.'),
  ('Every wood has a nature of its own, and any tier fits any tool: old planks stay useful. A handle gives one, two or three work lines; they grow with the tier of the tool.', 'Кожна деревина має власну вдачу, і будь-який ранг пасує до будь-якого інструмента: старі дошки лишаються корисними. Руків''я дає один, два або три робочі рядки, і вони зростають із рангом інструмента.', 'Every wood has a nature of its own, and any tier fits any tool: old planks stay useful. A handle gives one, two or three work lines; they grow with the tier of the tool.'),
  ('Work speed makes the work faster. Yield can bring one more unit or piece. Finesse finds rarer things and makes better quality. Steady hand means fewer ambushes and fewer failed pieces. Learning gives more experience.', 'Швидкість роботи пришвидшує працю. Вихід може дати ще одну одиницю чи річ. Майстерність знаходить рідкісніше й робить якісніше. Тверда рука означає менше засідок і менше зіпсованих виробів. Навчання дає більше досвіду.', 'Work speed makes the work faster. Yield can bring one more unit or piece. Finesse finds rarer things and makes better quality. Steady hand means fewer ambushes and fewer failed pieces. Learning gives more experience.'),
  ('A handle takes 1 to 7 planks, by the tier of the tool. Only tools that come out use them. To work a wood you need the Woodworking its tier asks for.', 'На руків''я йде від 1 до 7 дощок, залежно від рангу інструмента. Їх витрачають лише інструменти, що вдалися. Щоб обробити деревину, треба Теслярство того рівня, якого вимагає її ранг.', 'A handle takes 1 to 7 planks, by the tier of the tool. Only tools that come out use them. To work a wood you need the Woodworking its tier asks for.'),
  ('A finished tool can get another handle later: open "Handle and lining" above.', 'Готовому інструменту можна змінити руків''я й пізніше: відкрийте «Руків''я й підкладка» вгорі.', 'A finished tool can get another handle later: open "Handle and lining" above.'),
  ('Lining', 'Підкладка', 'Lining'),
  ('No lining', 'Без підкладки', 'No lining'),
  ('A plain piece. It can be lined later.', 'Проста річ. Підкладку можна пришити й пізніше.', 'A plain piece. It can be lined later.'),
  ('Without a lining: a plain piece.', 'Без підкладки: проста річ.', 'Without a lining: a plain piece.'),
  ('Every leather has a nature of its own, and any tier goes into any belt or backpack: old leather stays useful. What it gives grows with the tier of the piece. It is about a third of what a chest piece gets.', 'Кожна шкіра має власну вдачу, і будь-який ранг пасує до будь-якого пояса чи наплічника: стара шкіра лишається корисною. Що дає підкладка, зростає з рангом речі. Це приблизно третина того, що отримує нагрудник.', 'Every leather has a nature of its own, and any tier goes into any belt or backpack: old leather stays useful. What it gives grows with the tier of the piece. It is about a third of what a chest piece gets.'),
  ('A lining takes 1 unit for every tier of the piece. Only pieces that come out use it. To work a leather you need the Leatherworking its tier asks for.', 'На підкладку йде 1 одиниця за кожен ранг речі. Її витрачають лише речі, що вдалися. Щоб обробити шкіру, треба Шкірництво того рівня, якого вимагає її ранг.', 'A lining takes 1 unit for every tier of the piece. Only pieces that come out use it. To work a leather you need the Leatherworking its tier asks for.'),
  ('A finished piece can get a lining later, or another one: open "Handle and lining" above.', 'Готовій речі можна дати підкладку й пізніше або замінити її: відкрийте «Руків''я й підкладка» вгорі.', 'A finished piece can get a lining later, or another one: open "Handle and lining" above.'),
  ('{0} Tap a recipe''s name to see everything about what it makes.', '{0} Торкніться назви рецепта, щоб побачити все про те, що він дає.', '{0} Tap a recipe''s name to see everything about what it makes.'),
  ('Handle and lining', 'Руків''я й підкладка', 'Handle and lining'),
  ('a plain handle', 'просте руків''я', 'a plain handle'),
  ('no lining', 'без підкладки', 'no lining'),
  ('Give it a new handle', 'Приробити нове руків''я', 'Give it a new handle'),
  ('Line it with leather', 'Підбити шкірою', 'Line it with leather'),
  ('The old handle goes; its wood does not come back.', 'Старе руків''я зникне, і його деревина не повернеться.', 'The old handle goes; its wood does not come back.'),
  ('The old lining goes; its leather does not come back.', 'Стара підкладка зникне, і її шкіра не повернеться.', 'The old lining goes; its leather does not come back.'),
  ('Pick a wood', 'Оберіть деревину', 'Pick a wood'),
  ('Pick a leather', 'Оберіть шкіру', 'Pick a leather'),
  ('You have no tool, belt or backpack to fit out.', 'У вас немає інструмента, пояса чи наплічника, який можна поліпшити.', 'You have no tool, belt or backpack to fit out.'),
  ('You have nothing that takes a temper or a heart. Weapons, shields and armor do; jewelry has its own workshop, and tools get a handle at the General Workshop.', 'У вас немає нічого, що можна загартувати чи наділити серцем. Для цього годяться зброя, щити й броня. Прикраси мають власну майстерню, а інструменти отримують руків''я в Загальній майстерні.', 'You have nothing that takes a temper or a heart. Weapons, shields and armor do; jewelry has its own workshop, and tools get a handle at the General Workshop.'),
  ('Each kind of gear comes in all 18 tiers, from Copper to Worldsteel. The Toolmaker in every city sells the Copper one; the General Workshop makes every tier (one tier above your best). Pack the best one: it leaves your bag and works at your camp. Its tier and its shape count, not its quality.', 'Кожен вид спорядження має всі 18 рангів, від «Мідь» до «Світова сталь». Мідне продає Інструментар у кожному місті; Загальна майстерня робить будь-який ранг (на один вищий за ваш найкращий). Спакуйте найкраще: воно покидає сумку й працює у вашому таборі. Важать ранг і форма, а не якість.', 'Each kind of gear comes in all 18 tiers, from Copper to Worldsteel. The Toolmaker in every city sells the Copper one; the General Workshop makes every tier (one tier above your best). Pack the best one: it leaves your bag and works at your camp. Its tier and its shape count, not its quality.'),
  ('Pack it into your Camp kit (one of each kind): it leaves your bag and works at your camp, for everyone at your fire. Quality does not count.', 'Покладіть це у свій Табірний набір (по одному кожного виду): річ виходить із сумки й працює у вашому таборі, для всіх біля вашого вогню. Якість не важить.', 'Pack it into your Camp kit (one of each kind): it leaves your bag and works at your camp, for everyone at your fire. Quality does not count.'),
  ('{0}Pack it into your Camp kit from the sky window (one of each kind): it leaves your bag and works at your own camp, for every guest at your fire too. Its tier and its shape count, not its quality.', '{0}Покладіть це у свій Табірний набір у вікні неба (по одному кожного виду): річ виходить із сумки й працює у вашому власному таборі, і для кожного гостя біля вашого вогню теж. Важать ранг і форма, а не якість.', '{0}Pack it into your Camp kit from the sky window (one of each kind): it leaves your bag and works at your own camp, for every guest at your fire too. Its tier and its shape count, not its quality.'),
  ('<strong>Camp gear.</strong> Pack one piece of each kind into your <strong>Camp kit</strong> (⛺ Pack in the bag, or the Camp tab of the Cooking & camp window, which also shows for each kind what you have, what the next tier does and where to get it): it leaves your bag and works at your own camp, for every guest at your fire too. Its tier and its shape count, not its quality. A <strong>Bedroll</strong> heals ×1.5 at your camp (×2 at the Heartstone tier); a <strong>Tent</strong> keeps the weather from adding gloom and takes 3% off the night per tier; a <strong>Roasting Spit</strong> (roast, fry), <strong>Camp Cauldron</strong> (boil, stew, brew) or <strong>Clay Oven</strong> (bake) makes those pots roll quality like in a Kitchen (55% of its bonus at the Copper tier, all of it from Heartstone on); <strong>Ward Stakes</strong> make the dark find you 7.5% less often per tier. The <strong>Hearth-Stone</strong> stops the gloom at your fire altogether. The Toolmaker sells the Copper one of each; the General Workshop makes all 18 (bedrolls by Tailoring, tents by Leatherworking, spits, cauldrons and ovens by Smithing, ward stakes by Woodworking). Hearth-Stones are found only in the last chest of a dungeon (10%, the first time you reach the bottom). <strong>Shapes</strong> of camp gear do a little less of their own work and something for the whole camp: a Hammock or a Brazier lets in less gloom, a Yurt or a Samovar heals more, a Grill makes the logs burn longer, a Lean-To or a Smoker keeps the dark away longer.', '<strong>Табірне спорядження.</strong> Покладіть по одній речі кожного виду у свій <strong>Табірний набір</strong> (⛺ Спакувати в сумці або на вкладці «Табір» у вікні «Кухня й табір», де для кожного виду видно, що у вас є, що дає наступний ранг і де його взяти): річ виходить із сумки й працює у вашому власному таборі, і для кожного гостя біля вашого вогню теж. Важать ранг і форма, а не якість. <strong>Спальник</strong> лікує в таборі ×1,5 (×2 на ранзі «Серцекамінь»); <strong>Намет</strong> не дає погоді додавати морок і знімає 3% нічного мороку за ранг; <strong>Рожен</strong> (смажити на вогні, на пательні), <strong>Табірний казан</strong> (варити, тушкувати, заварювати) чи <strong>Глиняна піч</strong> (пекти) дають цим казанам якість, як на Кухні (55% її переваги на ранзі «Мідь», уся від рангу «Серцекамінь»); <strong>Обережні кілки</strong> роблять так, що темрява знаходить вас на 7,5% рідше за ранг. <strong>Камінь вогнища</strong> зовсім зупиняє морок біля вашого вогню. Інструментар продає мідне спорядження кожного виду; Загальна майстерня робить усі 18 рангів (спальники — Кравецтво, намети — Шкірництво, рожни, казани й печі — Ковальство, обережні кілки — Теслярство). Камені вогнища трапляються лише в останній скрині підземелля (10%, коли ви вперше дістаєтеся дна). <strong>Форми</strong> табірного спорядження роблять свою роботу трохи гірше, зате дають щось усьому табору: гамак чи жаровня впускають менше мороку, юрта чи самовар лікують більше, на решітці для смаження дрова горять довше, курінь чи коптильня довше тримають темряву осторонь.', '<strong>Camp gear.</strong> Pack one piece of each kind into your <strong>Camp kit</strong> (⛺ Pack in the bag, or the Camp tab of the Cooking & camp window, which also shows for each kind what you have, what the next tier does and where to get it): it leaves your bag and works at your own camp, for every guest at your fire too. Its tier and its shape count, not its quality. A <strong>Bedroll</strong> heals ×1.5 at your camp (×2 at the Heartstone tier); a <strong>Tent</strong> keeps the weather from adding gloom and takes 3% off the night per tier; a <strong>Roasting Spit</strong> (roast, fry), <strong>Camp Cauldron</strong> (boil, stew, brew) or <strong>Clay Oven</strong> (bake) makes those pots roll quality like in a Kitchen (55% of its bonus at the Copper tier, all of it from Heartstone on); <strong>Ward Stakes</strong> make the dark find you 7.5% less often per tier. The <strong>Hearth-Stone</strong> stops the gloom at your fire altogether. The Toolmaker sells the Copper one of each; the General Workshop makes all 18 (bedrolls by Tailoring, tents by Leatherworking, spits, cauldrons and ovens by Smithing, ward stakes by Woodworking). Hearth-Stones are found only in the last chest of a dungeon (10%, the first time you reach the bottom). <strong>Shapes</strong> of camp gear do a little less of their own work and something for the whole camp: a Hammock or a Brazier lets in less gloom, a Yurt or a Samovar heals more, a Grill makes the logs burn longer, a Lean-To or a Smoker keeps the dark away longer.'),
  ('<strong>Shape and handle</strong>: a crafted tool comes in four shapes. A Light Pick is faster but brings less, a Mattock brings more but is slow, a Prospector''s Hammer finds more gems. The wood of its handle gives one to three work lines, like a temper does for a weapon. Power makes the plus of a shape stronger; what a shape takes stays the same.', '<strong>Форма й руків''я</strong>: інструмент із майстерні має чотири форми. Легке кайло швидше, але приносить менше, мотика приносить більше, але повільна, геологічний молоток знаходить більше самоцвітів. Деревина руків''я дає від одного до трьох робочих рядків, як гарт для зброї. Сила інструмента збільшує перевагу форми, а те, що форма забирає, лишається таким самим.', '<strong>Shape and handle</strong>: a crafted tool comes in four shapes. A Light Pick is faster but brings less, a Mattock brings more but is slow, a Prospector''s Hammer finds more gems. The wood of its handle gives one to three work lines, like a temper does for a weapon. Power makes the plus of a shape stronger; what a shape takes stays the same.'),
  ('Everything from the workshops that is worn or used can be made in <strong>several shapes</strong>: weapons, shields, armor, jewelry, tools, belts, backpacks, camp gear and arrows. A Steel Sword can be a Steel Sabre, a Steel Falchion or a Steel Broadsword, a Steel Helm can be a Steel Great Helm or a Steel Winged Helm, a Garnet Band of Might can be a Garnet Signet or a Garnet Bear Ring, a Silver Pickaxe a Silver Mattock. You pick the shape in the forge window, right under the kind of piece you make.', 'Усе, що в майстернях роблять для носіння чи роботи, має <strong>кілька форм</strong>: зброя, щити, броня, прикраси, інструменти, пояси, наплічники, табірне спорядження і стріли. Замість сталевого меча може вийти шабля, фальшіон або палаш зі сталі, замість сталевого шолома великий чи крилатий шолом, замість каблучки сили з гранатом печатка або каблучка-ведмідь, замість срібного кайла мотика. Форму обирають у вікні кузні, одразу під тим, що саме ви робите.', 'Everything from the workshops that is worn or used can be made in <strong>several shapes</strong>: weapons, shields, armor, jewelry, tools, belts, backpacks, camp gear and arrows. A Steel Sword can be a Steel Sabre, a Steel Falchion or a Steel Broadsword, a Steel Helm can be a Steel Great Helm or a Steel Winged Helm, a Garnet Band of Might can be a Garnet Signet or a Garnet Bear Ring, a Silver Pickaxe a Silver Mattock. You pick the shape in the forge window, right under the kind of piece you make.'),
  ('<strong>Each shape gives something and takes something.</strong> A sabre is quick but hits less hard, a broadsword the other way round. Shapes of armor give up some armor for something else, or take more armor and cost attack speed. Shapes of jewelry give up a fifth of the attributes for a line of their own. Shapes of tools trade one work line for another. A Flask Belt gives more uses in a fight and carries fewer of each remedy, a Double Bag has more slots and less space for resources; other belts and bags give up a fifth of both for a line. Arrows of a special shape hit a little weaker and are strong in one moment of a fight: from afar, in the first turns, against a foe whose Poise is broken. No shape is simply the best one: take the one that fits your hero.', '<strong>Кожна форма щось дає і щось забирає.</strong> Шабля швидка, але б''є слабше, палаш навпаки. Форми обладунку віддають частину броні за щось інше або дають більше броні й забирають швидкість атаки. Форми прикрас віддають п''яту частину характеристик за власну властивість. Форми інструментів міняють один робочий рядок на інший. Пояс із флягами дає більше використань у бою, але вміщує менше кожних ліків, бесаги мають більше місць, але менше простору для ресурсів; інші пояси й наплічники віддають п''яту частину того й іншого за власну властивість. Стріли особливої форми б''ють трохи слабше, але сильні в певну мить бою: здалеку, у перші ходи, проти ворога зі зламаною стійкою. Найкращої форми немає: беріть ту, що пасує вашому герою.', '<strong>Each shape gives something and takes something.</strong> A sabre is quick but hits less hard, a broadsword the other way round. Shapes of armor give up some armor for something else, or take more armor and cost attack speed. Shapes of jewelry give up a fifth of the attributes for a line of their own. Shapes of tools trade one work line for another. A Flask Belt gives more uses in a fight and carries fewer of each remedy, a Double Bag has more slots and less space for resources; other belts and bags give up a fifth of both for a line. Arrows of a special shape hit a little weaker and are strong in one moment of a fight: from afar, in the first turns, against a foe whose Poise is broken. No shape is simply the best one: take the one that fits your hero.'),
  ('<strong>What takes what</strong>: metal weapons, shields and heavy armor are tempered with metal; bows, crossbows, staves, wands, totems, quarterstaves, lutes, quills and decks of cards with wood; light and medium armor and grimoires with leather; robes with cloth. A ring, a necklace or an artifact takes a <strong>second stone</strong>: a cut gem, which works just like a temper. A <strong>tool</strong> gets a <strong>handle</strong> of any wood, with work lines instead of fighting ones, a belt or a backpack a <strong>lining</strong> of leather. Camp gear and arrows take none.', '<strong>Що чим гартують</strong>: металеву зброю, щити й важку броню — металом; луки, арбалети, посохи, палички, тотеми, бойові жердини, лютні, пера й колоди карт — деревиною; легку й середню броню та гримуари — шкірою; мантії — тканиною. Каблучка, намисто чи артефакт приймає <strong>другий камінь</strong>: огранований самоцвіт, який діє так само, як гарт. <strong>Інструмент</strong> отримує <strong>руків''я</strong> з будь-якої деревини, з робочими рядками замість бойових, а пояс чи наплічник шкіряну <strong>підкладку</strong>. Табірне спорядження і стріли нічого не приймають.', '<strong>What takes what</strong>: metal weapons, shields and heavy armor are tempered with metal; bows, crossbows, staves, wands, totems, quarterstaves, lutes, quills and decks of cards with wood; light and medium armor and grimoires with leather; robes with cloth. A ring, a necklace or an artifact takes a <strong>second stone</strong>: a cut gem, which works just like a temper. A <strong>tool</strong> gets a <strong>handle</strong> of any wood, with work lines instead of fighting ones, a belt or a backpack a <strong>lining</strong> of leather. Camp gear and arrows take none.'),
  ('<strong>When</strong>: while the piece is made, in the forge window, or later in the <strong>Temper and heart</strong> tab of the Melee, Ranged and Arcane Workshop. A piece from a shop or from a monster can be tempered too, and every one of the three benches takes every piece. For jewelry it is the <strong>Stone and heart</strong> tab of the Jewelry Workshop, for tools, belts and backpacks the <strong>Handle and lining</strong> tab of the General Workshop.', '<strong>Коли</strong>: поки річ робиться, у вікні кузні, або пізніше на вкладці <strong>«Гарт і серце»</strong> у майстернях зброї ближнього бою, дальнього бою й чародійства. Гартувати можна й річ із крамниці чи з монстра, і кожен із трьох верстатів бере будь-яку річ. Для прикрас є вкладка <strong>«Камінь і серце»</strong> в Ювелірній майстерні, для інструментів, поясів і наплічників вкладка <strong>«Руків''я й підкладка»</strong> в Загальній майстерні.', '<strong>When</strong>: while the piece is made, in the forge window, or later in the <strong>Temper and heart</strong> tab of the Melee, Ranged and Arcane Workshop. A piece from a shop or from a monster can be tempered too, and every one of the three benches takes every piece. For jewelry it is the <strong>Stone and heart</strong> tab of the Jewelry Workshop, for tools, belts and backpacks the <strong>Handle and lining</strong> tab of the General Workshop.'),
  ('<strong>Price</strong>: 2 units of the material for every tier of the piece for a weapon, a shield, chest or legs, 1 unit for the smaller pieces, belts and backpacks, half a unit (rounded up) for jewelry and tools. While you craft it costs no extra gold and only pieces that come out use it. A finished piece also costs a fee: a tenth of what an equal amount of its own tier''s metal is worth. In your own workshop there is no fee.', '<strong>Ціна</strong>: 2 одиниці матеріалу за кожен ранг речі для зброї, щита, нагрудника чи поножів, 1 одиниця для менших речей, поясів і наплічників, пів одиниці (з округленням угору) для прикрас та інструментів. Під час виготовлення золота понад плату не треба, і матеріал витрачають лише речі, що вдалися. Гарт готової речі має ще й плату: десяту частину вартості такої самої кількості металу її рангу. У власній майстерні плати немає.', '<strong>Price</strong>: 2 units of the material for every tier of the piece for a weapon, a shield, chest or legs, 1 unit for the smaller pieces, belts and backpacks, half a unit (rounded up) for jewelry and tools. While you craft it costs no extra gold and only pieces that come out use it. A finished piece also costs a fee: a tenth of what an equal amount of its own tier''s metal is worth. In your own workshop there is no fee.'),
  ('What a temper gives <strong>grows with the tier of the piece</strong>, not with its own. One-handed weapons get 60% of what two-handed ones do, small pieces of armor half of what chest and legs do, a ring two thirds of what a necklace or an artifact does, a belt or a backpack about a third of what a chest does.', 'Те, що дає гарт, <strong>зростає з рангом речі</strong>, а не з його власним. Одноручна зброя отримує 60% від дворучної, малі частини броні половину від нагрудника й поножів, каблучка дві третини від намиста чи артефакту, пояс чи наплічник приблизно третину від нагрудника.', 'What a temper gives <strong>grows with the tier of the piece</strong>, not with its own. One-handed weapons get 60% of what two-handed ones do, small pieces of armor half of what chest and legs do, a ring two thirds of what a necklace or an artifact does, a belt or a backpack about a third of what a chest does.'),
  ('What a two-handed weapon, a chest, a shield, a necklace, an artifact, a tool or a belt of the last tier gets. A Copper piece gets about a third of it.', 'Стільки отримує дворучна зброя, нагрудник, щит, намисто, артефакт, інструмент чи пояс останнього рангу. Мідна річ отримує приблизно третину цього.', 'What a two-handed weapon, a chest, a shield, a necklace, an artifact, a tool or a belt of the last tier gets. A Copper piece gets about a third of it.'),
  ('Handle of a tool', 'Руків''я інструмента', 'Handle of a tool'),
  ('Belt or backpack', 'Пояс чи наплічник', 'Belt or backpack'),
  ('Belts, backpacks and arrows', 'Пояси, наплічники та стріли', 'Belts, backpacks and arrows'),
  ('Everything that is worn or used is made in the', 'Усе, що носять або чим працюють, роблять у', 'Everything that is worn or used is made in the'),
  (': pick the piece, its shape, its body (the tier) and its temper, second stone, handle or lining, and see it before you make it. Materials and brews stand in a list with a Type and Tier filter.', ': оберіть річ, її форму, тіло (ранг) і гарт, другий камінь, руків''я чи підкладку та побачте її ще до виготовлення. Матеріали й відвари стоять у списку з фільтрами типу й рангу.', ': pick the piece, its shape, its body (the tier) and its temper, second stone, handle or lining, and see it before you make it. Materials and brews stand in a list with a Type and Tier filter.'),
  ('Mattocks, Money Belts and a Samovar', 'Мотики, череси й самовар', 'Mattocks, Money Belts and a Samovar'),
  ('Tools, belts, backpacks, camp gear and arrows have shapes now: 66 new ones, each with its own name and its own drawing. With that, everything the workshops make to wear or to use can be made in several shapes.', 'Інструменти, пояси, наплічники, табірне спорядження і стріли тепер мають форми: 66 нових, кожна з власною назвою і власним малюнком. Відтепер усе, що в майстернях роблять для носіння чи роботи, має кілька форм.', 'Tools, belts, backpacks, camp gear and arrows have shapes now: 66 new ones, each with its own name and its own drawing. With that, everything the workshops make to wear or to use can be made in several shapes.'),
  ('Tools: a Light Pick is faster but brings less, a Mattock brings more but is slow, a Prospector''s Hammer finds more gems. Every one of the 13 kinds of tools has three such shapes, from a Hatchet and a Fly Rod to an Alembic and a Tuning Fork.', 'Інструменти: легке кайло швидше, але приносить менше, мотика приносить більше, але повільна, геологічний молоток знаходить більше самоцвітів. Кожен із 13 видів інструментів має по три такі форми, від топірця й нахлистової вудки до перегінного куба й камертона.', 'Tools: a Light Pick is faster but brings less, a Mattock brings more but is slow, a Prospector''s Hammer finds more gems. Every one of the 13 kinds of tools has three such shapes, from a Hatchet and a Fly Rod to an Alembic and a Tuning Fork.'),
  ('A tool takes a handle: any wood, each of the 18 with a nature of its own. It gives one to three work lines, such as speed, yield or learning, so old planks stay useful.', 'Інструмент приймає руків''я: будь-яку деревину, і кожна з 18 має власну вдачу. Руків''я дає від одного до трьох робочих рядків, як-от швидкість, вихід чи навчання, тож старі дошки лишаються корисними.', 'A tool takes a handle: any wood, each of the 18 with a nature of its own. It gives one to three work lines, such as speed, yield or learning, so old planks stay useful.'),
  ('Belts and backpacks: a Flask Belt gives more uses in a fight, a Pack Basket has more space for resources, a Money Belt brings gold, a Tool Belt makes all your work faster. They take a lining: any leather, with its own nature.', 'Пояси й наплічники: пояс із флягами дає більше використань у бою, кошіль вміщує більше ресурсів, черес приносить золото, пояс майстра пришвидшує всю вашу роботу. Вони приймають підкладку: будь-яку шкіру з власною вдачею.', 'Belts and backpacks: a Flask Belt gives more uses in a fight, a Pack Basket has more space for resources, a Money Belt brings gold, a Tool Belt makes all your work faster. They take a lining: any leather, with its own nature.'),
  ('Camp gear: a Hammock, a Yurt, a Grill, a Samovar, a Bread Oven, a Scarecrow and six more. Many of them change the whole camp: how fast you heal, how long the logs burn, how late the dark finds you.', 'Табірне спорядження: гамак, юрта, решітка для смаження, самовар, хлібна піч, опудало і ще шість форм. Багато з них змінюють увесь табір: як швидко ви лікуєтеся, як довго горять дрова, як пізно вас знаходить темрява.', 'Camp gear: a Hammock, a Yurt, a Grill, a Samovar, a Bread Oven, a Scarecrow and six more. Many of them change the whole camp: how fast you heal, how long the logs burn, how late the dark finds you.'),
  ('Arrows: Flight Arrows are good from afar, Whistling Arrows in the first turns, Blunt Arrows against a foe whose Poise is broken, Forked and Hooked Arrows against the wounded and the bleeding. They hit less hard, and what they give works with a bow in your hands.', 'Стріли: польотні добрі здалеку, свистячі в перші ходи, тупі проти ворога зі зламаною стійкою, вилчасті й гачкуваті проти поранених і тих, хто стікає кров''ю. Вони б''ють слабше, а їхня властивість діє, коли у ваших руках лук.', 'Arrows: Flight Arrows are good from afar, Whistling Arrows in the first turns, Blunt Arrows against a foe whose Poise is broken, Forked and Hooked Arrows against the wounded and the bleeding. They hit less hard, and what they give works with a bow in your hands.'),
  ('The General Workshop has the same window as the other workshops: pick the piece, its shape, its tier and its handle or lining, and see it before you make it. For tools, belts and backpacks you already have there is the new tab Handle and lining.', 'Загальна майстерня має таке саме вікно, як інші майстерні: оберіть річ, її форму, ранг і руків''я чи підкладку та побачте її ще до виготовлення. Для інструментів, поясів і наплічників, які ви вже маєте, є нова вкладка «Руків''я й підкладка».', 'The General Workshop has the same window as the other workshops: pick the piece, its shape, its tier and its handle or lining, and see it before you make it. For tools, belts and backpacks you already have there is the new tab Handle and lining.'),
  ('Fixed: a tool or a piece of camp gear that you take apart gives back the material of its own tier. Until now even the best ones gave copper.', 'Виправлено: розібраний інструмент чи табірна річ повертає матеріал свого рангу. Досі навіть найкращі давали мідь.', 'Fixed: a tool or a piece of camp gear that you take apart gives back the material of its own tier. Until now even the best ones gave copper.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.38.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (78)
with t(k, uk, src) as (values
  ('Light Pick', 'Легке кайло', 'Light Pick'),
  ('Mattock', 'Мотика', 'Mattock'),
  ('Prospector''s Hammer', 'Геологічний молоток', 'Prospector''s Hammer'),
  ('Hatchet', 'Топірець', 'Hatchet'),
  ('Splitting Axe', 'Колун', 'Splitting Axe'),
  ('Billhook', 'Сікач', 'Billhook'),
  ('Grass Hook', 'Мала коса', 'Grass Hook'),
  ('Pruning Shears', 'Секатор', 'Pruning Shears'),
  ('Herb Knife', 'Ніж травника', 'Herb Knife'),
  ('Gut Hook', 'Білувальний гак', 'Gut Hook'),
  ('Flensing Knife', 'Білувальний ніж', 'Flensing Knife'),
  ('Ulu', 'Улу', 'Ulu'),
  ('Whip Rod', 'Махова вудка', 'Whip Rod'),
  ('Hand Net', 'Підсака', 'Hand Net'),
  ('Fly Rod', 'Нахлистова вудка', 'Fly Rod'),
  ('Hand Hammer', 'Ручник', 'Hand Hammer'),
  ('Smith''s Tongs', 'Ковальські кліщі', 'Smith''s Tongs'),
  ('Planishing Hammer', 'Рихтувальний молоток', 'Planishing Hammer'),
  ('Two-Man Saw', 'Дворучна пилка', 'Two-Man Saw'),
  ('Hand Plane', 'Рубанок', 'Hand Plane'),
  ('Fretsaw', 'Лобзик', 'Fretsaw'),
  ('Tailor''s Shears', 'Кравецькі ножиці', 'Tailor''s Shears'),
  ('Thimble', 'Наперсток', 'Thimble'),
  ('Spindle', 'Веретено', 'Spindle'),
  ('Hide Scraper', 'Скобель', 'Hide Scraper'),
  ('Round Knife', 'Півкруглий ніж', 'Round Knife'),
  ('Awl', 'Шило', 'Awl'),
  ('Grinding Wheel', 'Шліфувальне коло', 'Grinding Wheel'),
  ('Tweezers', 'Пінцет', 'Tweezers'),
  ('Loupe', 'Лупа', 'Loupe'),
  ('Hand Mill', 'Ручні жорна', 'Hand Mill'),
  ('Scales', 'Терези', 'Scales'),
  ('Alembic', 'Перегінний куб', 'Alembic'),
  ('Skillet', 'Пательня', 'Skillet'),
  ('Chef''s Knife', 'Кухарський ніж', 'Chef''s Knife'),
  ('Tasting Spoon', 'Куштувальна ложка', 'Tasting Spoon'),
  ('Rune Burin', 'Рунний різець', 'Rune Burin'),
  ('Tuning Fork', 'Камертон', 'Tuning Fork'),
  ('Dowsing Fork', 'Лоза шукача', 'Dowsing Fork'),
  ('Flask Belt', 'Пояс із флягами', 'Flask Belt'),
  ('Sash', 'Крайка', 'Sash'),
  ('Money Belt', 'Черес', 'Money Belt'),
  ('Knife Belt', 'Пояс із ножами', 'Knife Belt'),
  ('Tool Belt', 'Пояс майстра', 'Tool Belt'),
  ('Double Bag', 'Бесаги', 'Double Bag'),
  ('Pack Basket', 'Кошіль', 'Pack Basket'),
  ('Scout''s Pack', 'Наплічник розвідника', 'Scout''s Pack'),
  ('Healer''s Bag', 'Торба знахаря', 'Healer''s Bag'),
  ('Peddler''s Box', 'Короб коробейника', 'Peddler''s Box'),
  ('Hammock', 'Гамак', 'Hammock'),
  ('Sheepskins', 'Овчини', 'Sheepskins'),
  ('Yurt', 'Юрта', 'Yurt'),
  ('Lean-To', 'Курінь', 'Lean-To'),
  ('Grill', 'Решітка для смаження', 'Grill'),
  ('Smoker', 'Коптильня', 'Smoker'),
  ('Samovar', 'Самовар', 'Samovar'),
  ('Tripod Kettle', 'Казанок на тринозі', 'Tripod Kettle'),
  ('Bread Oven', 'Хлібна піч', 'Bread Oven'),
  ('Brazier', 'Жаровня', 'Brazier'),
  ('Scarecrow', 'Опудало', 'Scarecrow'),
  ('Bell Line', 'Мотузка з дзвіночками', 'Bell Line'),
  ('Flight Arrows', 'Польотні стріли', 'Flight Arrows'),
  ('Whistling Arrows', 'Свистячі стріли', 'Whistling Arrows'),
  ('Blunt Arrows', 'Тупі стріли', 'Blunt Arrows'),
  ('Forked Arrows', 'Вилчасті стріли', 'Forked Arrows'),
  ('Hooked Arrows', 'Гачкуваті стріли', 'Hooked Arrows'),
  ('Copper {0}', '{0} з міді', 'Copper {0}'),
  ('Silver {0}', '{0} зі срібла', 'Silver {0}'),
  ('Blackiron {0}', '{0} із чорного заліза', 'Blackiron {0}'),
  ('Starsilver {0}', '{0} із зоресрібла', 'Starsilver {0}'),
  ('Emberite {0}', '{0} з жариту', 'Emberite {0}'),
  ('Thornheart {0}', '{0} з терносерця', 'Thornheart {0}'),
  ('Skyforge {0}', '{0} з небесної сталі', 'Skyforge {0}'),
  ('Rough {0}', '{0} грубої роботи', 'Rough {0}'),
  ('Pitch {0}', '{0} зі смолою', 'Pitch {0}'),
  ('Rime {0}', '{0} з інеєм', 'Rime {0}'),
  ('Hardened {0}', '{0} з гартованої сталі', 'Hardened {0}'),
  ('Stormcrag {0}', '{0} з грозової скелі', 'Stormcrag {0}')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.38.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
