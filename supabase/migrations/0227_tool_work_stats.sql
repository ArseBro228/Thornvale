-- v0.31.8: tools work for their trade (Arsen, 2026-12-21: "rarities and quality levels for tools ... are almost useless").
-- 1. Work stats: six bonuses that only help a profession, never a fight. They live in inventory.bonus as w_* keys:
--      w_speed    faster gathering / shorter timed crafts
--      w_yield    chance of one more unit / one more piece
--      w_finesse  rarer finds (gems, the next tier's resource) / better crafting quality
--      w_steady   fewer ambushes at wild sites / fewer failed crafts
--      w_thrift   (crafting tools only) chance to keep the materials of a piece
--      w_learn    more profession XP
--    Wider lines: wg_* help every gathering profession, wc_* every crafting one (Cooking too), wa_* every profession.
--    They count from any worn tool or worn ring, necklace or artifact; w_* count only for the tool's own profession.
-- 2. Rarity gives a tool work lines instead of combat lines (Uncommon 1, Rare 2, Epic 2 x1.25, Legendary 3 x1.4,
--    Mythical 4 x1.6; Junk and Common none). Rings, necklaces and artifacts may roll wa_speed / wa_yield / wa_learn
--    at 40% strength (Arsen: accessories roll work lines too).
-- 6. Work enchantments: tools can be enchanted now, with work lines only (never combat ones): their own profession's
--    lines at full strength, their family's at 60%, every profession's at 40%. Rings, necklaces and artifacts add the
--    family and every-profession lines to their pool, so a ring is enchanted for a fight or for work.
-- 3. Quality and Smith upgrades scale the tool: power = quality (Crude 0.85 .. Masterwork 1.3) x (1 + upgrades), where
--    each upgrade level adds 2% up to level 10 and 1% after that, with no cap. Power multiplies what the tier gives
--    (gathering speed and extra units, crafting gold back and extra pieces) and the crafting quality from the tool.
-- 4. Tools already owned: their combat lines become work lines (at least as many as their rarity now gives).
-- 5. Cooking gets its own tool: the Chef's Pot (tool_kind 'cookpot', tiers 1-10, made by smiths, sold beside the
--    hammers). tool_work(cid, 'cooking') gives the Cooking thread what the pot adds; cooking itself uses it there.
-- All numbers are first guesses. Re-runnable.

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn); n int;
begin
  if position(b in src) > 0 then return; end if;          -- already patched
  n := (length(src) - length(replace(src, a, ''))) / length(a);
  if n <> 1 then raise exception 'patch: % contains the anchor % times: %', fn, n, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- The Chef's Pot
-- ---------------------------------------------------------------------------------------------------------------
alter table public.item_templates drop constraint if exists item_templates_tool_kind_check;
alter table public.item_templates add constraint item_templates_tool_kind_check check (tool_kind = any (array['pick', 'axe', 'sickle', 'skinknife',
  'hammer', 'saw', 'knife', 'needle', 'mortar', 'chisel', 'rod', 'fishrod', 'cookpot']));
alter table public.inventory drop constraint if exists inventory_equip_slot_check;
alter table public.inventory add constraint inventory_equip_slot_check check (equip_slot = any (array['head', 'shoulders', 'chest', 'hands', 'legs',
  'feet', 'ring1', 'ring2', 'necklace', 'artifact', 'hand1', 'hand2', 'backpack', 'belt', 'mount', 'tool_pick', 'tool_axe', 'tool_sickle',
  'tool_skinknife', 'tool_hammer', 'tool_saw', 'tool_knife', 'tool_needle', 'tool_mortar', 'tool_chisel', 'tool_rod', 'tool_fishrod',
  'tool_cookpot']));

create or replace function public.prof_tool(p_prof text) returns text language sql immutable as $$
  select case p_prof when 'mining' then 'pick' when 'woodcutting' then 'axe' when 'herbalism' then 'sickle'
    when 'skinning' then 'skinknife' when 'smithing' then 'hammer' when 'woodworking' then 'saw' when 'leatherworking' then 'knife'
    when 'tailoring' then 'needle' when 'alchemy' then 'mortar' when 'gemcutting' then 'chisel' when 'enchanting' then 'rod'
    when 'fishing' then 'fishrod' when 'cooking' then 'cookpot' end
$$;
create or replace function public.tool_prof(p_kind text) returns text language sql immutable as $$
  select case p_kind when 'pick' then 'mining' when 'axe' then 'woodcutting' when 'sickle' then 'herbalism'
    when 'skinknife' then 'skinning' when 'hammer' then 'smithing' when 'saw' then 'woodworking' when 'knife' then 'leatherworking'
    when 'needle' then 'tailoring' when 'mortar' then 'alchemy' when 'chisel' then 'gemcutting' when 'rod' then 'enchanting'
    when 'fishrod' then 'fishing' when 'cookpot' then 'cooking' end
$$;

-- Copied from the smithing hammers (same tiers, levels, needs and value), forged by smiths from ingots.
insert into public.item_templates
select (jsonb_populate_record(t, jsonb_build_object(
          'id', 'tool_cookpot_' || t.tool_tier,
          'name', replace(t.name, ' Smithing Hammer', ' Chef''s Pot'),
          'tool_kind', 'cookpot', 'prof', 'cooking',
          'flavor', 'Heavy enough to hold heat, light enough to carry to the next fire. Every cook swears theirs is seasoned.'))).*
  from public.item_templates t
 where t.tool_kind = 'hammer' and t.id = 'tool_hammer_' || t.tool_tier
on conflict (id) do nothing;
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_tool_cookpot_' || r.tier, i.name, r.kind, r.out_kind, 'tool_cookpot_' || r.tier, r.out_qty,
       jsonb_build_object('ingot_' || r.tier, 3), r.gold, r.tier, r.sort + 1, 'smithing', r.prof_level, r.station
  from public.recipes r join public.item_templates i on i.id = 'tool_cookpot_' || r.tier
 where r.out_id = 'tool_hammer_' || r.tier
on conflict (id) do nothing;
insert into public.shop_stock (npc, item_id, price, sort)
select s.npc, replace(s.item_id, 'hammer', 'cookpot'), s.price, s.sort + 1 from public.shop_stock s where s.item_id like 'tool\_hammer\_%'
on conflict do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- Work lines
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.work_keys() returns text[] language sql immutable as $$
  select array['w_speed', 'w_yield', 'w_finesse', 'w_steady', 'w_thrift', 'w_learn']
$$;
-- What a tool of this kind can roll. Gathering tools have nothing to save, so no Thrift.
create or replace function public.work_pool(p_kind text) returns text[] language sql immutable as $$
  select case when p_kind in ('pick', 'axe', 'sickle', 'skinknife', 'fishrod')
              then array['w_speed', 'w_yield', 'w_finesse', 'w_steady', 'w_learn']
              else array['w_speed', 'w_yield', 'w_finesse', 'w_steady', 'w_thrift', 'w_learn'] end
$$;
create or replace function public.work_lines(p_rarity text) returns int language sql immutable as $$
  select case p_rarity when 'uncommon' then 1 when 'rare' then 2 when 'epic' then 2 when 'legendary' then 3 when 'mythical' then 4 else 0 end
$$;
create or replace function public.work_line_mult(p_rarity text) returns numeric language sql immutable as $$
  select case p_rarity when 'epic' then 1.25 when 'legendary' then 1.4 when 'mythical' then 1.6 else 1 end
$$;
-- The middle of a line's roll at a tier; a roll lands between 60% and 140% of it.
create or replace function public.work_base(p_key text, p_tier int) returns numeric language sql immutable as $$
  select case p_key when 'w_speed' then 0.03 + 0.007 * t when 'w_yield' then 0.02 + 0.005 * t
                    when 'w_finesse' then 0.02 + 0.004 * t when 'w_steady' then 0.04 + 0.006 * t
                    when 'w_thrift' then 0.02 + 0.004 * t when 'w_learn' then 0.03 + 0.006 * t else 0 end
    from (select greatest(1, coalesce(p_tier, 1)) as t) s
$$;
create or replace function public.work_roll(p_key text, p_tier int) returns numeric language plpgsql as $$
begin
  return round(public.work_base(p_key, p_tier) * (0.6 + 0.8 * public.rnd()::numeric), 4);
end $$;
revoke all on function public.work_roll(text, int) from public, anon, authenticated;

-- Each Smith upgrade level: +2% up to level 10, +1% after. No cap.
create or replace function public.tool_up_bonus(p_up int) returns numeric language sql immutable as $$
  select 0.02 * least(greatest(coalesce(p_up, 0), 0), 10) + 0.01 * greatest(coalesce(p_up, 0) - 10, 0)
$$;
create or replace function public.quality_power(p_quality text) returns numeric language sql immutable as $$
  select case p_quality when 'crude' then 0.85 when 'fine' then 1.1 when 'superior' then 1.2 when 'masterwork' then 1.3 else 1 end
$$;

create or replace function public.work_family(p_kind text) returns text language sql immutable as $$
  select case when p_kind in ('pick', 'axe', 'sickle', 'skinknife', 'fishrod') then 'g' when p_kind is null then null else 'c' end
$$;
create or replace function public.tier_level(p_tier int) returns int language sql immutable as $$
  select (array[1, 5, 10, 15, 20, 25, 30, 42, 52, 62])[least(10, greatest(1, coalesce(p_tier, 1)))]
$$;

-- What a hero's worn tool (and work lines on worn jewelry) bring to a profession. Every key is always there (0 when
-- nothing helps), so callers can use it before they have a tool. speed..learn are fractions (+0.05 = +5%).
create or replace function public.tool_work(cid uuid, p_prof text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare k text := public.prof_tool(p_prof); t record; w jsonb := '{}'; q numeric := 1; up int := 0;
begin
  if k is null then
    return jsonb_build_object('kind', null, 'tier', 0, 'quality', 1, 'up', 0, 'up_bonus', 0, 'power', 1,
      'speed', 0, 'yield', 0, 'finesse', 0, 'steady', 0, 'thrift', 0, 'learn', 0);
  end if;
  select i.quality, coalesce(i.upgrade, 0) as up, tp.tool_tier, tp.name into t
    from public.inventory i join public.item_templates tp on tp.id = i.item_id
   where i.character_id = cid and i.equip_slot = 'tool_' || k limit 1;
  if found then q := public.quality_power(t.quality); up := t.up; end if;
  -- w_* of this profession's tool; wg_* / wc_* (its family) and wa_* from every worn tool and piece of jewelry.
  select coalesce(jsonb_object_agg(e.key, e.v), '{}') into w
    from (select 'w_' || split_part(x.key, '_', 2) as key, sum(x.value::numeric) as v
            from public.inventory i, jsonb_each_text(i.bonus) x
           where i.character_id = cid and jsonb_typeof(i.bonus) = 'object'
             and (i.equip_slot like 'tool\_%' or i.equip_slot in ('ring1', 'ring2', 'necklace', 'artifact'))
             and ((x.key like 'w\_%' and i.equip_slot = 'tool_' || k)
                  or x.key like 'wa\_%'
                  or (x.key like 'wg\_%' and public.work_family(k) = 'g')
                  or (x.key like 'wc\_%' and public.work_family(k) = 'c'))
           group by 1) e;
  return jsonb_build_object('kind', k, 'name', t.name, 'tier', coalesce(t.tool_tier, 0), 'quality', q, 'up', up,
    'up_bonus', public.tool_up_bonus(up), 'power', round(q * (1 + public.tool_up_bonus(up)), 4),
    'speed', coalesce((w ->> 'w_speed')::numeric, 0), 'yield', coalesce((w ->> 'w_yield')::numeric, 0),
    'finesse', coalesce((w ->> 'w_finesse')::numeric, 0), 'steady', coalesce((w ->> 'w_steady')::numeric, 0),
    'thrift', coalesce((w ->> 'w_thrift')::numeric, 0), 'learn', coalesce((w ->> 'w_learn')::numeric, 0));
end $$;
revoke all on function public.tool_work(uuid, text) from public, anon, authenticated;

-- One number of it; 0 for professions without a tool (weapon and armor skills), cheap for those.
create or replace function public.tool_work_n(cid uuid, p_prof text, p_key text) returns numeric
language plpgsql stable security definer set search_path = public as $$
begin
  if p_prof is null or public.prof_tool(p_prof) is null then return 0; end if;
  return coalesce((public.tool_work(cid, p_prof) ->> p_key)::numeric, 0);
end $$;
revoke all on function public.tool_work_n(uuid, text, text) from public, anon, authenticated;

-- My own tools, for the Hero screen and the item details (stage 2 shows them).
create or replace function public.my_tool_work(p_prof text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  return public.tool_work(c.id, p_prof);
end $$;
revoke all on function public.my_tool_work(text) from public, anon;
grant execute on function public.my_tool_work(text) to authenticated;

-- Rarity rolls work lines on tools (and the three wide ones on jewelry).
select pg_temp.patch('public.roll_item(uuid, text)'::regprocedure,
  '|| public.minion_affixes(t) || public.minion_affixes(t) /* v0176 */;',
  '|| public.minion_affixes(t) || public.minion_affixes(t) /* v0176 */;
  if t.slot = ''tool'' then  /* v0318 work lines */
    pool := public.work_pool(t.tool_kind); n := public.work_lines(rar) + ench::int; vm := public.work_line_mult(rar);
  elsif public.gear_kind(t.slot) = ''jewel'' then
    pool := pool || array[''wa_speed'', ''wa_yield'', ''wa_learn''];
  end if;');
select pg_temp.patch('public.roll_item(uuid, text)'::regprocedure,
  '      else 1 + floor(public.rnd() * (1 + lvl / 4.0)) end;',
  '      when ''w_speed'' then public.work_roll(k, t.tool_tier)  /* v0318 */
      when ''w_yield'' then public.work_roll(k, t.tool_tier)
      when ''w_finesse'' then public.work_roll(k, t.tool_tier)
      when ''w_steady'' then public.work_roll(k, t.tool_tier)
      when ''w_thrift'' then public.work_roll(k, t.tool_tier)
      when ''w_learn'' then public.work_roll(k, t.tool_tier)
      when ''wa_speed'' then public.work_roll(''w_speed'', public.level_tier(lvl)) * 0.4
      when ''wa_yield'' then public.work_roll(''w_yield'', public.level_tier(lvl)) * 0.4
      when ''wa_learn'' then public.work_roll(''w_learn'', public.level_tier(lvl)) * 0.4
      else 1 + floor(public.rnd() * (1 + lvl / 4.0)) end;');

-- ---------------------------------------------------------------------------------------------------------------
-- Gathering
-- ---------------------------------------------------------------------------------------------------------------
-- Time: the tool's power scales the speed its tier gives, and Speed lines add on top.
select pg_temp.patch('public.gather_time_for(uuid, text, integer, integer, integer)'::regprocedure,
  '/ (1 + public.train_bonus(cid, ''gather_speed'', p_prof)), 1))',
  '/ (1 + public.train_bonus(cid, ''gather_speed'', p_prof) + public.gather_work_speed(cid, p_prof, p_tool)), 1))  /* v0318 */');

create or replace function public.gather_work_speed(cid uuid, p_prof text, p_tool int) returns numeric
language plpgsql stable security definer set search_path = public as $$
declare w jsonb := public.tool_work(cid, p_prof);
begin
  return (w ->> 'speed')::numeric + 0.10 * greatest(0, coalesce(p_tool, 0)) * ((w ->> 'power')::numeric - 1);
end $$;
revoke all on function public.gather_work_speed(uuid, text, int) from public, anon, authenticated;

-- Extra units: the tier's chance scaled by power, plus Yield lines.
create or replace function public.gather_work_extra(cid uuid, p_prof text, p_tool int) returns numeric
language plpgsql stable security definer set search_path = public as $$
declare w jsonb := public.tool_work(cid, p_prof);
begin
  return (w ->> 'yield')::numeric + public.gather_tool_extra(p_tool) * ((w ->> 'power')::numeric - 1);
end $$;
revoke all on function public.gather_work_extra(uuid, text, int) from public, anon, authenticated;

select pg_temp.patch('public.gather_finish_v0206(uuid)'::regprocedure,
  'x_lode numeric; rare int := 0;',
  'x_lode numeric; rare int := 0; x_fin numeric := 0; x_stdy numeric := 0;  /* v0318 */');
select pg_temp.patch('public.gather_finish_v0206(uuid)'::regprocedure,
  '  end if;  /* v02219: once per run */',
  '  end if;  /* v02219: once per run */
  x_extra := x_extra + public.gather_work_extra(cid, pr, tt);  /* v0318 tool work */
  x_fin := public.tool_work_n(cid, pr, ''finesse''); x_rare := x_rare + 0.5 * x_fin;
  x_stdy := public.soft_up(public.tool_work_n(cid, pr, ''steady''), 0.6); x_wary := 1 - (1 - x_wary) * (1 - x_stdy);');
select pg_temp.patch('public.gather_finish_v0206(uuid)'::regprocedure,
  'public.rnd() < public.gather_gem_chance(tt) then',
  'public.rnd() < public.gather_gem_chance(tt) + x_fin then');

select pg_temp.patch('public.gather_info(uuid, text, integer)'::regprocedure,
  '+ public.gather_tool_extra(tt) + public.train_bonus(cid, ''gather_extra'', public.gather_prof(p_gather));',
  '+ public.gather_tool_extra(tt) + public.train_bonus(cid, ''gather_extra'', public.gather_prof(p_gather))
         + public.gather_work_extra(cid, public.gather_prof(p_gather), tt);  /* v0318 */');
select pg_temp.patch('public.gather_info(uuid, text, integer)'::regprocedure,
  '''xp_cap'', public.gather_xp_cap(p_tier));',
  '''xp_cap'', public.gather_xp_cap(p_tier)) || jsonb_build_object(''work'', public.tool_work(cid, public.gather_prof(p_gather)));  /* v0318 */');

-- ---------------------------------------------------------------------------------------------------------------
-- Crafting
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.craft_quality_parts(cid uuid, p_prof text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare w jsonb := public.tool_work(cid, p_prof); tr numeric := public.train_bonus(cid, 'craft_quality', p_prof);
  tt int := (w ->> 'tier')::int; tool numeric; up numeric; fin numeric := (w ->> 'finesse')::numeric;
begin
  tool := round(0.04 * tt * (w ->> 'quality')::numeric, 4);
  up := (w ->> 'up_bonus')::numeric;
  return jsonb_build_object('level', public.prof_level(cid, p_prof), 'train', tr, 'tool_tier', tt, 'tool', tool,
    'upgrade_lv', (w ->> 'up')::int, 'upgrade', up, 'finesse', fin, 'base', least(1.5, tr + tool + up + fin));
end $$;
revoke all on function public.craft_quality_parts(uuid, text) from public, anon, authenticated;

select pg_temp.patch('public.craft(text, integer)'::regprocedure,
  '+ public.side_fx(c.id, ''craft_speed'')',
  '+ public.side_fx(c.id, ''craft_speed'') + public.tool_work_n(c.id, r.prof, ''speed'') /* v0318 */');
select pg_temp.patch('public.craft_untaxed(text, integer)'::regprocedure,
  'public.train_bonus(c.id, ''craft_safe'', r.prof)',
  'public.train_bonus(c.id, ''craft_safe'', r.prof) + public.tool_work_n(c.id, r.prof, ''steady'') /* v0318 */');

-- Gold back and extra pieces scale with power and Yield; Thrift keeps a piece's materials.
create or replace function public.craft_now(p_recipe text, p_times integer default 1) returns integer
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); r public.recipes; tier int; made int; extra int := 0; back bigint; n int;
  w jsonb; pw numeric; kept int := 0; k text; v int;  /* v0318 */
begin
  select * into r from public.recipes where id = p_recipe;
  tier := case when r.id is null then 0 else public.tool_tier(c.id, public.prof_tool(r.prof)) end;
  made := public.craft_v0110(p_recipe, p_times);
  if r.id is null or made <= 0 then return made; end if;
  w := public.tool_work(c.id, r.prof); pw := (w ->> 'power')::numeric;
  n := greatest(1, least(public.craft_batch_max(), coalesce(p_times, 1)));
  if (w ->> 'thrift')::numeric > 0 and r.inputs is not null then
    select count(*) into kept from generate_series(1, n) where public.rnd() < public.soft_up((w ->> 'thrift')::numeric, 0.5);
    if kept > 0 then
      for k, v in select key, value::int from jsonb_each_text(r.inputs) loop
        perform public.res_add(c.id, k, v * kept);
      end loop;
      update public.characters set craft_last = coalesce(craft_last, '{}'::jsonb) || jsonb_build_object('kept', kept) where id = c.id;
    end if;
  end if;
  if tier > 0 or (w ->> 'yield')::numeric > 0 then
    back := floor(r.gold::bigint * n * 0.04 * tier * pw);
    if back > 0 then update public.characters set gold = gold + back where id = c.id; end if;
    if r.out_kind in ('resource', 'consumable') then
      select count(*) into extra from generate_series(1, n) where public.rnd() < 0.03 * tier * pw + (w ->> 'yield')::numeric;
      if extra > 0 then
        if r.out_kind = 'resource' then perform public.res_add(c.id, r.out_id, extra);
        else
          insert into public.character_consumables (character_id, consumable_id, qty) values (c.id, r.out_id, extra)
          on conflict (character_id, consumable_id) do update set qty = character_consumables.qty + extra;
        end if;
        made := made + extra;
      end if;
    end if;
    if tier > 0 then
      perform public.write_log(c.id, 'loot', format('Your %s saved you %s gold.',
        (select t.name from public.inventory i join public.item_templates t on t.id = i.item_id
          where i.character_id = c.id and i.equip_slot = 'tool_' || public.prof_tool(r.prof) limit 1),
        back) || case when extra > 0 then format(' It made %s extra.', extra) else '' end);
    end if;
  end if;
  return made;
end $$;

-- Learning lines: more XP in the tool's profession.
select pg_temp.patch('public.prof_gain(uuid, text, integer)'::regprocedure,
  '(1 + public.train_bonus(cid, ''prof_xp'', p_prof))',
  '(1 + public.train_bonus(cid, ''prof_xp'', p_prof) + public.tool_work_n(cid, p_prof, ''learn''))  /* v0318 */');

-- ---------------------------------------------------------------------------------------------------------------
-- Work enchantments
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.work_ench_wide(p_family text) returns text[] language sql immutable as $$
  select case p_family when 'g' then array['wg_speed', 'wg_yield', 'wg_finesse', 'wg_steady', 'wg_learn']
                       else array['wc_speed', 'wc_yield', 'wc_finesse', 'wc_steady', 'wc_thrift', 'wc_learn'] end
         || array['wa_speed', 'wa_yield', 'wa_finesse', 'wa_steady', 'wa_learn']
$$;
create or replace function public.ench_slots() returns text[] language sql immutable as $$
  select array['weapon', 'shield', 'chest', 'head', 'legs', 'feet', 'hands', 'shoulders', 'ring', 'necklace', 'artifact', 'belt', 'tool']
$$;
-- Tools: their own work lines, their family's and every profession's; never a combat line.
-- Jewelry: its combat pool plus the family and every-profession work lines.
create or replace function public.ench_pool_tpl(t public.item_templates) returns text[] language sql immutable as $$
  select case
    when t.slot = 'tool' then public.work_pool(t.tool_kind) || public.work_ench_wide(public.work_family(t.tool_kind))
    else public.ench_pool(t.slot)
      || case when t.slot = 'weapon' and (t.wtype in ('scythe', 'totem') or coalesce(t.mods, '{}') ?| public.minion_keys())
              then public.minion_keys()
              when t.slot in ('ring', 'necklace', 'artifact') then array['summon_dmg', 'summon_hp', 'ally_dmg', 'ally_hp']
                || array['wg_speed', 'wg_yield', 'wg_finesse', 'wg_steady', 'wg_learn', 'wc_speed', 'wc_yield', 'wc_finesse',
                         'wc_steady', 'wc_thrift', 'wc_learn', 'wa_speed', 'wa_yield', 'wa_finesse', 'wa_steady', 'wa_learn']
              else '{}'::text[] end end
$$;
-- The level an enchant reads: a tool's tier stands in for its level (tools are all level 1).
create or replace function public.ench_lvl(t public.item_templates) returns int language sql immutable as $$
  select case when t.slot = 'tool' then public.tier_level(t.tool_tier) else greatest(1, t.min_level) end
$$;
-- Work lines' best roll: the top of a rarity roll at that tier at Enchanting 100 (x0.7 x2), one profession at full
-- strength, a family at 60%, every profession at 40%.
select pg_temp.patch('public.ench_max(text, integer, integer)'::regprocedure,
  '      when p_stat like ''res\_%'' then 0.03 + 0.0015 * p_lvl',
  '      when p_stat like ''res\_%'' then 0.03 + 0.0015 * p_lvl
      when p_stat like ''w\_%'' then 0.7 * public.work_base(p_stat, public.level_tier(p_lvl))  /* v0318 */
      when p_stat like ''wg\_%'' or p_stat like ''wc\_%'' then 0.42 * public.work_base(''w_'' || split_part(p_stat, ''_'', 2), public.level_tier(p_lvl))
      when p_stat like ''wa\_%'' then 0.28 * public.work_base(''w_'' || split_part(p_stat, ''_'', 2), public.level_tier(p_lvl))');
select pg_temp.patch('public.ench_item(uuid, bigint)'::regprocedure,
  'greatest(1, t.min_level) lvl, public.level_tier(greatest(1, t.min_level)) tier',
  'public.ench_lvl(t) lvl, public.level_tier(public.ench_lvl(t)) tier  /* v0318 */');
do $$
declare src text := pg_get_functiondef('public.enchant_info()'::regprocedure);
begin
  if position('ench_lvl(t)' in src) = 0 then
    execute replace(src, 'greatest(1, t.min_level)', 'public.ench_lvl(t)');
  end if;
end $$;

-- Admins can give items with work lines (uncapped, like every admin line).
select pg_temp.patch('public.admin_give_item(uuid, text, integer, boolean, text, text, boolean, jsonb)'::regprocedure,
  '''res_arcane'',''res_magic''];',
  '''res_arcane'',''res_magic'', ''w_speed'', ''w_yield'', ''w_finesse'', ''w_steady'', ''w_thrift'', ''w_learn''];  /* v0318 */');

-- ---------------------------------------------------------------------------------------------------------------
-- Tools already owned: combat lines become work lines (at least as many as the rarity gives now).
-- ---------------------------------------------------------------------------------------------------------------
do $$
declare i record; keep jsonb; n int; k text; pool text[]; tries int;
begin
  for i in select inv.id, inv.bonus, inv.rarity, t.tool_kind, t.tool_tier
             from public.inventory inv join public.item_templates t on t.id = inv.item_id
            where t.slot = 'tool' and jsonb_typeof(inv.bonus) = 'object'
              and exists (select 1 from jsonb_object_keys(inv.bonus) x where x not like 'w\_%') loop
    select coalesce(jsonb_object_agg(x.key, x.value), '{}') into keep from jsonb_each(i.bonus) x where x.key like 'w\_%';
    n := greatest((select count(*) from jsonb_object_keys(i.bonus))::int, public.work_lines(i.rarity));
    pool := public.work_pool(i.tool_kind); tries := 0;
    while (select count(*) from jsonb_object_keys(keep)) < least(n, cardinality(pool)) and tries < 60 loop
      tries := tries + 1;
      k := pool[1 + floor(public.rnd() * cardinality(pool))::int];
      continue when keep ? k;
      keep := keep || jsonb_build_object(k, round(public.work_roll(k, i.tool_tier) * public.work_line_mult(i.rarity), 4));
    end loop;
    update public.inventory set bonus = keep where id = i.id;
  end loop;
end $$;

-- ---- Ukrainian (written by scripts/l10n0227/gen.mjs) ----
-- Interface, patch notes and journal lines (65)
with t(k, uk, src) as (values
  ('🛠 How tools work', '🛠 Як працюють інструменти', '🛠 How tools work'),
  ('<strong>Tier</strong> sets what a tool does: in gathering, +10% speed and a 12% chance of one more unit per tier (and better odds in places of its tier); in a workshop, 4% gold back and a 3% chance of one extra material or brew per tier, plus +4% crafting quality per tier.', '<strong>Ранг</strong> визначає, що робить інструмент: у збиранні — +10% швидкості та 12% шансу на ще одну одиницю за ранг (і кращі шанси в місцях його рангу); у майстерні — 4% золота назад і 3% шансу на додатковий матеріал чи зілля за ранг, а також +4% якості виробу за ранг.', '<strong>Tier</strong> sets what a tool does: in gathering, +10% speed and a 12% chance of one more unit per tier (and better odds in places of its tier); in a workshop, 4% gold back and a 3% chance of one extra material or brew per tier, plus +4% crafting quality per tier.'),
  ('<strong>Quality</strong> sets the tool''s <strong>power</strong>: Crude ×0.85, Normal ×1, Fine ×1.1, Superior ×1.2, Masterwork ×1.3. <strong>Smith upgrades</strong> add +2% power a level up to +10 and +1% a level after that, with no cap. Power multiplies everything the tier gives, so a Masterwork tool works like one a tier higher.', '<strong>Якість</strong> визначає <strong>силу</strong> інструмента: Грубий ×0,85, Звичайний ×1, Добрий ×1,1, Чудовий ×1,2, Шедевр ×1,3. <strong>Покращення в коваля</strong> додають +2% сили за рівень до +10 і +1% за рівень після того, без межі. Сила множить усе, що дає ранг, тож інструмент-шедевр працює як інструмент рангом вище.', '<strong>Quality</strong> sets the tool''s <strong>power</strong>: Crude ×0.85, Normal ×1, Fine ×1.1, Superior ×1.2, Masterwork ×1.3. <strong>Smith upgrades</strong> add +2% power a level up to +10 and +1% a level after that, with no cap. Power multiplies everything the tier gives, so a Masterwork tool works like one a tier higher.'),
  ('<strong>Rarity</strong> gives a tool <strong>work lines</strong>, never combat stats: Uncommon 1, Rare 2, Epic 2 (stronger), Legendary 3, Mythical 4. Junk and Common tools have none.', '<strong>Рідкісність</strong> дає інструменту <strong>робочі рядки</strong>, а не бойові характеристики: Незвичайний — 1, Рідкісний — 2, Епічний — 2 (сильніші), Легендарний — 3, Міфічний — 4. Мотлох і Звичайні інструменти їх не мають.', '<strong>Rarity</strong> gives a tool <strong>work lines</strong>, never combat stats: Uncommon 1, Rare 2, Epic 2 (stronger), Legendary 3, Mythical 4. Junk and Common tools have none.'),
  ('<strong>Work lines:</strong> Work speed (faster gathering and crafting), Yield (one more unit or piece), Finesse (gems and the next tier''s material when gathering, better quality when crafting), Steady hand (fewer ambushes at wild sites, fewer failed crafts), Thrift (crafting tools only: the materials of a piece are kept) and Learning (more experience in the tool''s profession).', '<strong>Робочі рядки:</strong> Швидкість роботи (швидше збирання й ремесло), Вихід (ще одна одиниця чи штука), Майстерність (самоцвіти й матеріал наступного рангу під час збирання, краща якість у ремеслі), Тверда рука (менше засідок у диких місцях, менше зіпсованих виробів), Ощадливість (лише ремісничі інструменти: матеріали штуки зберігаються) і Навчання (більше досвіду в професії інструмента).', '<strong>Work lines:</strong> Work speed (faster gathering and crafting), Yield (one more unit or piece), Finesse (gems and the next tier''s material when gathering, better quality when crafting), Steady hand (fewer ambushes at wild sites, fewer failed crafts), Thrift (crafting tools only: the materials of a piece are kept) and Learning (more experience in the tool''s profession).'),
  ('<strong>Rings, necklaces and artifacts</strong> can roll small Work speed, Yield and Learning lines that help every profession at once.', '<strong>Каблучки, намиста й артефакти</strong> можуть отримати невеликі рядки Швидкості роботи, Виходу й Навчання, що допомагають одразу всім професіям.', '<strong>Rings, necklaces and artifacts</strong> can roll small Work speed, Yield and Learning lines that help every profession at once.'),
  ('<strong>Work enchantments:</strong> tools can be enchanted at the Enhancement Center, with work lines only (never combat ones). A line for the tool''s own profession is the strongest; a line for every gathering or every crafting profession works at 60%, and one for every profession at 40%, but those help from any tool or jewelry you wear. Rings, necklaces and artifacts can take the wide work lines too, instead of combat ones. A tool enchants as an item of its tier''s level.', '<strong>Робочі зачарування:</strong> інструменти можна зачарувати в Центрі посилення, лише робочими рядками (ніколи бойовими). Рядок для власної професії інструмента найсильніший; рядок для всіх професій збирання чи всіх ремесел діє на 60%, а для всіх професій — на 40%, зате вони допомагають із будь-якого вдягненого інструмента чи прикраси. Каблучки, намиста й артефакти теж можуть отримати широкі робочі рядки замість бойових. Інструмент зачаровується як предмет рівня свого рангу.', '<strong>Work enchantments:</strong> tools can be enchanted at the Enhancement Center, with work lines only (never combat ones). A line for the tool''s own profession is the strongest; a line for every gathering or every crafting profession works at 60%, and one for every profession at 40%, but those help from any tool or jewelry you wear. Rings, necklaces and artifacts can take the wide work lines too, instead of combat ones. A tool enchants as an item of its tier''s level.'),
  ('Each profession has its own tool slot, Cooking too: the <strong>Chef''s Pot</strong>, forged by smiths and sold beside the smithing hammers.', 'Кожна професія має власний слот інструмента, і кулінарія теж: <strong>Казан кухаря</strong>, який кують ковалі й продають поруч із ковальськими молотами.', 'Each profession has its own tool slot, Cooking too: the <strong>Chef''s Pot</strong>, forged by smiths and sold beside the smithing hammers.'),
  ('Power ×{0}:', 'Сила ×{0}:', 'Power ×{0}:'),
  ('{0} quality', 'якість: {0}', '{0} quality'),
  (', +{0} upgrades (+{1}%)', ', +{0} покращень (+{1}%)', ', +{0} upgrades (+{1}%)'),
  ('. Power multiplies what the tier gives; rarity adds work lines.', '. Сила множить те, що дає ранг; рідкісність додає робочі рядки.', '. Power multiplies what the tier gives; rarity adds work lines.'),
  ('Worn in its own tool slot, it is your pot at every kitchen and campfire. Its work lines and power help your Cooking.', 'Вдягається у власний слот інструмента й служить тобі казаном на кожній кухні та при кожному багатті. Його робочі рядки й сила допомагають у кулінарії.', 'Worn in its own tool slot, it is your pot at every kitchen and campfire. Its work lines and power help your Cooking.'),
  ('Chef''s pots', 'Казани кухаря', 'Chef''s pots'),
  ('Chef''s pot', 'Казан кухаря', 'Chef''s pot'),
  ('Tools that work', 'Інструменти, що працюють', 'Tools that work'),
  ('Tools work for their trade now. A tool''s quality and Smith upgrades give it power (Crude ×0.85 up to Masterwork ×1.3, +2% a level for the first 10 upgrades and +1% a level after, with no cap), and power multiplies everything its tier gives: gathering speed, extra units, gold back and extra pieces at a workshop, crafting quality.', 'Інструменти тепер працюють на своє ремесло. Якість інструмента й покращення в коваля дають йому силу (від Грубого ×0,85 до Шедевра ×1,3, +2% за рівень перших 10 покращень і +1% за рівень після, без межі), а сила множить усе, що дає його ранг: швидкість збирання, додаткові одиниці, золото назад і додаткові штуки в майстерні, якість виробу.', 'Tools work for their trade now. A tool''s quality and Smith upgrades give it power (Crude ×0.85 up to Masterwork ×1.3, +2% a level for the first 10 upgrades and +1% a level after, with no cap), and power multiplies everything its tier gives: gathering speed, extra units, gold back and extra pieces at a workshop, crafting quality.'),
  ('Rarity gives a tool work lines instead of combat stats: Uncommon 1, Rare 2, Epic 2 (stronger), Legendary 3, Mythical 4. Work speed, Yield, Finesse (gems and the next tier''s material, better crafting quality), Steady hand (fewer ambushes at wild sites, fewer failed crafts), Thrift (crafting tools keep a piece''s materials) and Learning (more profession experience).', 'Рідкісність дає інструменту робочі рядки замість бойових характеристик: Незвичайний — 1, Рідкісний — 2, Епічний — 2 (сильніші), Легендарний — 3, Міфічний — 4. Швидкість роботи, Вихід, Майстерність (самоцвіти й матеріал наступного рангу, краща якість виробу), Тверда рука (менше засідок у диких місцях, менше зіпсованих виробів), Ощадливість (ремісничі інструменти зберігають матеріали штуки) і Навчання (більше досвіду професії).', 'Rarity gives a tool work lines instead of combat stats: Uncommon 1, Rare 2, Epic 2 (stronger), Legendary 3, Mythical 4. Work speed, Yield, Finesse (gems and the next tier''s material, better crafting quality), Steady hand (fewer ambushes at wild sites, fewer failed crafts), Thrift (crafting tools keep a piece''s materials) and Learning (more profession experience).'),
  ('Tools you already own: their combat stats have become work lines, at least as many as their rarity gives now.', 'Інструменти, які вже маєш: їхні бойові характеристики стали робочими рядками — щонайменше стільки, скільки тепер дає їхня рідкісність.', 'Tools you already own: their combat stats have become work lines, at least as many as their rarity gives now.'),
  ('Work enchantments: tools can be enchanted at the Enhancement Center, with work lines only. A line for the tool''s own profession is the strongest; lines for every gathering profession, every crafting profession or every profession are weaker but help from any tool or jewelry you wear. Rings, necklaces and artifacts can be enchanted for work too, and now and then roll small work lines that help every profession.', 'Робочі зачарування: інструменти можна зачарувати в Центрі посилення, лише робочими рядками. Рядок для власної професії інструмента найсильніший; рядки для всіх професій збирання, усіх ремесел чи всіх професій слабші, зате допомагають із будь-якого вдягненого інструмента чи прикраси. Каблучки, намиста й артефакти теж можна зачарувати для роботи, і часом вони отримують невеликі робочі рядки, що допомагають усім професіям.', 'Work enchantments: tools can be enchanted at the Enhancement Center, with work lines only. A line for the tool''s own profession is the strongest; lines for every gathering profession, every crafting profession or every profession are weaker but help from any tool or jewelry you wear. Rings, necklaces and artifacts can be enchanted for work too, and now and then roll small work lines that help every profession.'),
  ('Cooking has its own tool: the Chef''s Pot, in ten tiers, forged by smiths and sold beside the smithing hammers.', 'Кулінарія має власний інструмент: Казан кухаря, десяти рангів, який кують ковалі й продають поруч із ковальськими молотами.', 'Cooking has its own tool: the Chef''s Pot, in ten tiers, forged by smiths and sold beside the smithing hammers.'),
  ('The guide has a new part, How tools work, and item details show a tool''s power.', 'У довіднику з’явився розділ «Як працюють інструменти», а в описі предмета видно силу інструмента.', 'The guide has a new part, How tools work, and item details show a tool''s power.'),
  ('Work speed', 'Швидкість роботи', 'Work speed'),
  ('+{0} work speed in this tool''s profession', '+{0} швидкості роботи в професії цього інструмента', '+{0} work speed in this tool''s profession'),
  ('+{0} chance of one more unit or piece in this tool''s profession', '+{0} шансу на ще одну одиницю чи штуку в професії цього інструмента', '+{0} chance of one more unit or piece in this tool''s profession'),
  ('Finesse', 'Майстерність', 'Finesse'),
  ('+{0} finesse (rarer finds, better crafting quality)', '+{0} майстерності (рідкісніші знахідки, краща якість виробу)', '+{0} finesse (rarer finds, better crafting quality)'),
  ('Steady hand', 'Тверда рука', 'Steady hand'),
  ('+{0} steady hand (fewer ambushes at wild sites, fewer failed crafts)', '+{0} твердої руки (менше засідок у диких місцях, менше зіпсованих виробів)', '+{0} steady hand (fewer ambushes at wild sites, fewer failed crafts)'),
  ('Thrift', 'Ощадливість', 'Thrift'),
  ('+{0} chance to keep the materials of a piece', '+{0} шансу зберегти матеріали штуки', '+{0} chance to keep the materials of a piece'),
  ('Learning', 'Навчання', 'Learning'),
  ('+{0} experience in this tool''s profession', '+{0} досвіду в професії цього інструмента', '+{0} experience in this tool''s profession'),
  ('Work speed (gathering)', 'Швидкість роботи (збирання)', 'Work speed (gathering)'),
  ('+{0} work speed in every gathering profession', '+{0} швидкості роботи в усіх професіях збирання', '+{0} work speed in every gathering profession'),
  ('Yield (gathering)', 'Вихід (збирання)', 'Yield (gathering)'),
  ('+{0} chance of one more unit or piece in every gathering profession', '+{0} шансу на ще одну одиницю чи штуку в усіх професіях збирання', '+{0} chance of one more unit or piece in every gathering profession'),
  ('Finesse (gathering)', 'Майстерність (збирання)', 'Finesse (gathering)'),
  ('+{0} finesse in every gathering profession', '+{0} майстерності в усіх професіях збирання', '+{0} finesse in every gathering profession'),
  ('Steady hand (gathering)', 'Тверда рука (збирання)', 'Steady hand (gathering)'),
  ('+{0} steady hand in every gathering profession', '+{0} твердої руки в усіх професіях збирання', '+{0} steady hand in every gathering profession'),
  ('Learning (gathering)', 'Навчання (збирання)', 'Learning (gathering)'),
  ('+{0} profession experience in every gathering profession', '+{0} досвіду професії в усіх професіях збирання', '+{0} profession experience in every gathering profession'),
  ('Work speed (crafting)', 'Швидкість роботи (ремесла)', 'Work speed (crafting)'),
  ('+{0} work speed in every crafting profession', '+{0} швидкості роботи в усіх ремеслах', '+{0} work speed in every crafting profession'),
  ('Yield (crafting)', 'Вихід (ремесла)', 'Yield (crafting)'),
  ('+{0} chance of one more unit or piece in every crafting profession', '+{0} шансу на ще одну одиницю чи штуку в усіх ремеслах', '+{0} chance of one more unit or piece in every crafting profession'),
  ('Finesse (crafting)', 'Майстерність (ремесла)', 'Finesse (crafting)'),
  ('+{0} finesse in every crafting profession', '+{0} майстерності в усіх ремеслах', '+{0} finesse in every crafting profession'),
  ('Steady hand (crafting)', 'Тверда рука (ремесла)', 'Steady hand (crafting)'),
  ('+{0} steady hand in every crafting profession', '+{0} твердої руки в усіх ремеслах', '+{0} steady hand in every crafting profession'),
  ('Thrift (crafting)', 'Ощадливість (ремесла)', 'Thrift (crafting)'),
  ('+{0} chance to keep the materials of a piece in every crafting profession', '+{0} шансу зберегти матеріали штуки в усіх ремеслах', '+{0} chance to keep the materials of a piece in every crafting profession'),
  ('Learning (crafting)', 'Навчання (ремесла)', 'Learning (crafting)'),
  ('+{0} profession experience in every crafting profession', '+{0} досвіду професії в усіх ремеслах', '+{0} profession experience in every crafting profession'),
  ('Work speed (all trades)', 'Швидкість роботи (усі професії)', 'Work speed (all trades)'),
  ('+{0} work speed in every profession', '+{0} швидкості роботи в усіх професіях', '+{0} work speed in every profession'),
  ('Yield (all trades)', 'Вихід (усі професії)', 'Yield (all trades)'),
  ('+{0} chance of one more unit or piece in every profession', '+{0} шансу на ще одну одиницю чи штуку в усіх професіях', '+{0} chance of one more unit or piece in every profession'),
  ('Finesse (all trades)', 'Майстерність (усі професії)', 'Finesse (all trades)'),
  ('+{0} finesse in every profession', '+{0} майстерності в усіх професіях', '+{0} finesse in every profession'),
  ('Steady hand (all trades)', 'Тверда рука (усі професії)', 'Steady hand (all trades)'),
  ('+{0} steady hand in every profession', '+{0} твердої руки в усіх професіях', '+{0} steady hand in every profession'),
  ('Learning (all trades)', 'Навчання (усі професії)', 'Learning (all trades)'),
  ('+{0} profession experience in every profession', '+{0} досвіду професії в усіх професіях', '+{0} profession experience in every profession')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.31.8 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (11)
with t(k, uk, src) as (values
  ('Copper Chef''s Pot', 'Мідний казан кухаря', 'Copper Chef''s Pot'),
  ('Iron Chef''s Pot', 'Залізний казан кухаря', 'Iron Chef''s Pot'),
  ('Silver Chef''s Pot', 'Срібний казан кухаря', 'Silver Chef''s Pot'),
  ('Blackiron Chef''s Pot', 'Чорнозалізний казан кухаря', 'Blackiron Chef''s Pot'),
  ('Starsilver Chef''s Pot', 'Зорясрібний казан кухаря', 'Starsilver Chef''s Pot'),
  ('Emberite Chef''s Pot', 'Жаритовий казан кухаря', 'Emberite Chef''s Pot'),
  ('Thornheart Chef''s Pot', 'Терносерцевий казан кухаря', 'Thornheart Chef''s Pot'),
  ('Duskiron Chef''s Pot', 'Казан кухаря із сутінкового заліза', 'Duskiron Chef''s Pot'),
  ('Skyforge Chef''s Pot', 'Казан кухаря з небесної сталі', 'Skyforge Chef''s Pot'),
  ('Heartstone Chef''s Pot', 'Казан кухаря із серцекаменю', 'Heartstone Chef''s Pot'),
  ('Heavy enough to hold heat, light enough to carry to the next fire. Every cook swears theirs is seasoned.', 'Досить важкий, щоб тримати жар, і досить легкий, щоб донести до наступного багаття. Кожен кухар клянеться, що його казан — найкраще обпалений.', 'Heavy enough to hold heat, light enough to carry to the next fire. Every cook swears theirs is seasoned.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.31.8 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
