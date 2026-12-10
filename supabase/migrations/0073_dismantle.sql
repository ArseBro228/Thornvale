-- v0.11.2: dismantle items anywhere, straight from the bag (Arsen's update 7, point 2).
-- The materials go into the Resource Bag. Numbers are guesses to tune. Safe to run again.
--
-- What an item gives (tier = the item level's tier, 1-7):
-- * Metal weapons, shields, heavy armor, tools: ingots. Bows, staves, wands: planks.
--   Light armor, belts, backpacks: leather. Medium armor: ingots and leather. Robes, grimoires:
--   herbs (cloth fibre) and leather. Rings and necklaces: gems. Artifacts: essence.
-- * Amount: 1, +1 for big pieces (two-handed weapons, chest, legs), +1 per two rarity steps above
--   Junk, +1 for superior or masterwork quality, +1 per three upgrade levels.
-- * Rare and better items also give magical essence (more for rarer), epic and better a cut gem.
--   Every enchantment on the item gives one more essence.
-- * Horses, skill tomes and arrows cannot be dismantled. Locked and worn items are never touched.
-- * Dismantling trains the matching crafting proficiency a little.

-- jsonb {resource_id: qty} an inventory row breaks down into ({} = cannot be dismantled).
create or replace function public.dismantle_yield(i public.inventory, t public.item_templates) returns jsonb
language plpgsql stable set search_path = public as $$
declare tier int := public.level_tier(greatest(1, t.min_level)); rr int := public.rarity_rank(coalesce(i.rarity, t.rarity));
        n int; mat text; mat2 text; out jsonb := '{}'; big boolean; e int;
begin
  if t.slot in ('mount', 'tome', 'arrows') then return '{}'; end if;
  big := t.slot in ('chest', 'legs') or (t.slot = 'weapon' and (select hands from public.weapon_types where id = t.wtype) = 2);
  n := 1 + big::int + rr / 2 + (coalesce(i.quality, 'normal') in ('superior', 'masterwork'))::int + coalesce(i.upgrade, 0) / 3;
  if t.slot = 'weapon' then
    if t.wtype in ('bow', 'qstaff', 'staff', 'wand') then mat := 'plank';
    elsif t.wtype = 'grimoire' then mat := 'leather'; mat2 := 'herb';
    else mat := 'ingot'; end if;
  elsif t.slot in ('shield', 'tool') then mat := 'ingot';
  elsif t.slot in ('belt', 'backpack') then mat := 'leather';
  elsif t.slot in ('ring', 'necklace') then mat := 'gem';
  elsif t.slot = 'artifact' then mat := 'essence';
  elsif t.armor_type = 'heavy' then mat := 'ingot';
  elsif t.armor_type = 'medium' then mat := 'ingot'; mat2 := 'leather';
  elsif t.armor_type = 'robe' then mat := 'herb'; mat2 := 'leather';
  else mat := 'leather'; end if;
  if mat2 is not null then
    out := jsonb_build_object(mat || '_' || tier, greatest(1, (n + 1) / 2), mat2 || '_' || tier, greatest(1, n / 2));
  else
    out := jsonb_build_object(mat || '_' || tier, n);
  end if;
  e := greatest(0, rr - 2) + (case when jsonb_typeof(i.ench) = 'object' then (select count(*) from jsonb_object_keys(i.ench)) else 0 end)::int
       + coalesce(i.enchanted, false)::int;
  if e > 0 then out := public.res_add(out, 'essence_' || tier, e); end if;
  if rr >= 4 then out := public.res_add(out, 'cutgem_' || tier, rr - 3); end if;
  return (select jsonb_object_agg(key, value::numeric::int) from jsonb_each_text(out));
end $$;

-- Breaks one item down for a hero. Returns what it gave; raises when it cannot.
create or replace function public.dismantle_core(cid uuid, p_inv bigint, p_quiet boolean default false) returns jsonb
language plpgsql security definer set search_path = public as $$
declare i public.inventory; t public.item_templates; y jsonb; k text; v int; tier int; pr text;
begin
  select * into i from public.inventory where id = p_inv and character_id = cid;
  if i.id is null then raise exception 'That item is not in your bag'; end if;
  select * into t from public.item_templates where id = i.item_id;
  if i.equipped or i.equip_slot is not null then raise exception 'Take off % first', t.name; end if;
  if i.locked then raise exception '% is locked', t.name; end if;
  y := public.dismantle_yield(i, t);
  if y = '{}'::jsonb then raise exception '% cannot be dismantled', t.name; end if;
  if public.res_used(cid) + (select sum(value::int) from jsonb_each_text(y)) > public.res_cap() then
    raise exception 'Your Resource Bag is full';
  end if;
  for k, v in select key, value::int from jsonb_each_text(y) loop
    perform public.res_add(cid, k, v);
  end loop;
  delete from public.inventory where id = i.id;
  tier := public.level_tier(greatest(1, t.min_level));
  for pr in select distinct case split_part(key, '_', 1) when 'ingot' then 'smithing' when 'plank' then 'woodworking'
                                  when 'leather' then 'leatherworking' when 'herb' then 'tailoring' when 'gem' then 'gemcutting'
                                  when 'cutgem' then 'gemcutting' when 'essence' then 'enchanting' end
              from jsonb_each_text(y) loop
    perform public.prof_gain(cid, pr, tier);
  end loop;
  if not p_quiet then
    perform public.write_log(cid, 'info', format('You take %s apart: %s.', public.inv_name(i, t), public.res_text(y)));
  end if;
  return y;
end $$;

-- "2 × Iron Ingot, 1 × Faint Essence"
create or replace function public.res_text(y jsonb) returns text language sql stable set search_path = public as $$
  select coalesce(string_agg(format('%s × %s', e.value, coalesce(r.name, e.key)), ', ' order by r.sort, e.key), 'nothing')
    from jsonb_each_text(y) e left join public.resources r on r.id = e.key
$$;

-- Dismantle several items at once (works anywhere, also on the road; not in a fight).
create or replace function public.dismantle_items(p_ids bigint[]) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); id_ bigint; y jsonb; total jsonb := '{}'; k text; v int; n int := 0;
begin
  if exists (select 1 from public.battles where character_id = c.id and status = 'active') then
    raise exception 'Not in the middle of a fight';
  end if;
  foreach id_ in array coalesce(p_ids, '{}') loop
    y := public.dismantle_core(c.id, id_, true);
    n := n + 1;
    for k, v in select key, value::int from jsonb_each_text(y) loop total := public.res_add(total, k, v); end loop;
  end loop;
  if n > 0 then
    total := (select jsonb_object_agg(key, value::numeric::int) from jsonb_each_text(total));
    perform public.write_log(c.id, 'info', format('You take %s item%s apart: %s.', n, case when n = 1 then '' else 's' end, public.res_text(total)));
  end if;
  return jsonb_build_object('items', n, 'got', total);
end $$;

create or replace function public.dismantle_item(p_inv bigint) returns jsonb
language sql security definer set search_path = public as $$
  select public.dismantle_items(array[p_inv])
$$;

revoke execute on function public.dismantle_core(uuid, bigint, boolean) from public, anon, authenticated;
grant execute on function public.dismantle_items(bigint[]) to authenticated;
grant execute on function public.dismantle_item(bigint) to authenticated;

-- get_my_state: each bag item carries what dismantling it would give ('salvage').
do $$
begin
  if not exists (select 1 from pg_proc where proname = 'get_my_state_v0110') then
    alter function public.get_my_state() rename to get_my_state_v0110;
  end if;
end $$;
create or replace function public.get_my_state() returns json
language plpgsql stable security definer set search_path = public as $$
declare s jsonb;
begin
  s := public.get_my_state_v0110()::jsonb;
  if s is null then return null; end if;
  if jsonb_typeof(s -> 'inventory') = 'array' then
    s := jsonb_set(s, '{inventory}', (
      select coalesce(jsonb_agg(case when i.id is not null and not i.equipped
                                     then e || jsonb_build_object('salvage', public.dismantle_yield(i, t))
                                     else e end order by x.ord), '[]'::jsonb)
        from jsonb_array_elements(s -> 'inventory') with ordinality x(e, ord)
        left join public.inventory i on i.id = (x.e ->> 'id')::bigint
        left join public.item_templates t on t.id = i.item_id));
  end if;
  return s::json;
end $$;
revoke execute on function public.get_my_state_v0110() from public, anon, authenticated;
grant execute on function public.get_my_state() to authenticated;
