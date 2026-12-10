-- v0.11.3: auto-dismantle (Arsen's update 7, point 3). Safe to run again.
--
-- Every hero keeps a set of rules in characters.auto_salvage:
--   { "on": bool,
--     "keep": { "enchanted": bool, "min_rarity": text, "better": bool, "bonus_keys": [text], "min_bonuses": int,
--               "spikes": bool },
--     "rules": [ { "name": text, "on": bool, "rarities": [text], "qualities": [text], "slots": [text],
--                  "armor": [text], "wtypes": [text], "lvl_min": int, "lvl_max": int, "below": int,
--                  "max_bonuses": int, "unusable": bool, "name_has": text } ] }
-- An item that drops from a monster is dismantled when auto-dismantle is on, at least one enabled
-- rule matches it (an empty list in a rule means "any") and no "keep" protection saves it.
-- Protections: keep enchanted items, keep at or above a rarity, keep items better than what you
-- wear in that slot, keep items with N or more bonus lines, keep items with chosen bonus kinds,
-- keep shields with Spikes. Locked items are never touched.
-- The same rules can be run over the bag on demand (auto_salvage_bag), with a preview first.

alter table public.characters add column if not exists auto_salvage jsonb not null
  default '{"on": false, "keep": {"enchanted": true, "min_rarity": "epic", "better": true}, "rules": []}'::jsonb;

create or replace function public.jtext(j jsonb) returns text[] language sql immutable as $$
  select case when jsonb_typeof(j) = 'array' then array(select jsonb_array_elements_text(j)) else '{}'::text[] end
$$;

-- A comparable "power" of an item for the "better than worn" protection.
create or replace function public.item_power(i public.inventory, t public.item_templates) returns numeric
language sql immutable as $$
  select round((coalesce(t.atk, 0) + coalesce(t.def, 0)) * coalesce(i.quality_mult, 1))
       + coalesce((i.bonus ->> 'atk')::numeric, 0) + coalesce((i.bonus ->> 'def')::numeric, 0)
       + coalesce(t.spell_power, 0) * coalesce(i.quality_mult, 1) * 200
       + coalesce(t.capacity, 0) * coalesce(i.quality_mult, 1) * 5
       + (coalesce(t.str, 0) + coalesce(t.agi, 0) + coalesce(t.intellect, 0) + coalesce(t.vit, 0)) * coalesce(i.quality_mult, 1) * 2
       + (select coalesce(sum(case when e.key in ('str', 'agi', 'intellect', 'vit') then e.value::numeric * 2 else 0 end), 0)
            from jsonb_each_text(case when jsonb_typeof(i.bonus) = 'object' then i.bonus else '{}' end) e)
$$;

-- Name of the first rule that would dismantle this item, or null to keep it.
create or replace function public.auto_salvage_rule(cid uuid, i public.inventory, cfg jsonb default null) returns text
language plpgsql stable security definer set search_path = public as $$
declare t public.item_templates; c public.characters; k jsonb; r jsonb; nb int; rar text; ix int := 0;
        worn numeric; ok boolean;
begin
  if i.id is null or i.locked or i.equipped or i.equip_slot is not null then return null; end if;
  select * into c from public.characters where id = cid;
  cfg := coalesce(cfg, c.auto_salvage);
  if jsonb_typeof(cfg -> 'rules') <> 'array' then return null; end if;
  select * into t from public.item_templates where id = i.item_id;
  if public.dismantle_yield(i, t) = '{}'::jsonb then return null; end if;
  rar := coalesce(i.rarity, t.rarity);
  nb := case when jsonb_typeof(i.bonus) = 'object' then (select count(*) from jsonb_object_keys(i.bonus))::int else 0 end;
  -- protections
  k := coalesce(cfg -> 'keep', '{}');
  if coalesce((k ->> 'enchanted')::boolean, true) and (i.enchanted or (jsonb_typeof(i.ench) = 'object' and i.ench <> '{}')) then return null; end if;
  if k ->> 'min_rarity' is not null and public.rarity_rank(rar) >= public.rarity_rank(k ->> 'min_rarity') then return null; end if;
  if (k ->> 'min_bonuses')::int > 0 and nb >= (k ->> 'min_bonuses')::int then return null; end if;
  if cardinality(public.jtext(k -> 'bonus_keys')) > 0 and jsonb_typeof(i.bonus) = 'object'
     and exists (select 1 from jsonb_object_keys(i.bonus) b where b = any (public.jtext(k -> 'bonus_keys'))) then return null; end if;
  if coalesce((k ->> 'spikes')::boolean, false) and t.slot = 'shield' and (coalesce(t.spikes, 0) > 0 or i.bonus ? 'spikes') then return null; end if;
  if coalesce((k ->> 'better')::boolean, false) and cardinality(public.equip_slots_for(t.slot)) > 0 then
    select min(public.item_power(w, wt)) into worn
      from public.inventory w join public.item_templates wt on wt.id = w.item_id
     where w.character_id = cid and w.equip_slot = any (public.equip_slots_for(t.slot))
       and (wt.slot = t.slot or t.slot in ('weapon', 'shield'));
    -- an empty hand or ring slot also counts as "better"
    if (select count(*) from public.inventory w where w.character_id = cid and w.equip_slot = any (public.equip_slots_for(t.slot)))
         < cardinality(public.equip_slots_for(t.slot)) and t.slot not in ('weapon', 'shield') then return null; end if;
    if worn is null or public.item_power(i, t) > worn then return null; end if;
  end if;
  -- rules
  for r in select * from jsonb_array_elements(cfg -> 'rules') loop
    ix := ix + 1;
    continue when not coalesce((r ->> 'on')::boolean, true);
    ok := true;
    if cardinality(public.jtext(r -> 'rarities')) > 0 and not (rar = any (public.jtext(r -> 'rarities'))) then ok := false; end if;
    if ok and cardinality(public.jtext(r -> 'qualities')) > 0 and not (coalesce(i.quality, 'normal') = any (public.jtext(r -> 'qualities'))) then ok := false; end if;
    if ok and cardinality(public.jtext(r -> 'slots')) > 0 and not (t.slot = any (public.jtext(r -> 'slots'))) then ok := false; end if;
    if ok and cardinality(public.jtext(r -> 'armor')) > 0 and not (coalesce(t.armor_type, '-') = any (public.jtext(r -> 'armor'))) then ok := false; end if;
    if ok and cardinality(public.jtext(r -> 'wtypes')) > 0 and not (coalesce(t.wtype, '-') = any (public.jtext(r -> 'wtypes'))) then ok := false; end if;
    if ok and (r ->> 'lvl_min') is not null and t.min_level < (r ->> 'lvl_min')::int then ok := false; end if;
    if ok and (r ->> 'lvl_max') is not null and t.min_level > (r ->> 'lvl_max')::int then ok := false; end if;
    if ok and (r ->> 'below') is not null and t.min_level > c.level - (r ->> 'below')::int then ok := false; end if;
    if ok and (r ->> 'max_bonuses') is not null and nb > (r ->> 'max_bonuses')::int then ok := false; end if;
    if ok and coalesce(nullif(trim(r ->> 'name_has'), ''), '') <> ''
       and position(lower(trim(r ->> 'name_has')) in lower(public.inv_name(i, t))) = 0 then ok := false; end if;
    if ok and coalesce((r ->> 'unusable')::boolean, false)
       and public.gear_req_error(cid, t) is null and t.slot not in ('tool') then ok := false; end if;
    if ok then return coalesce(nullif(trim(r ->> 'name'), ''), 'Rule ' || ix); end if;
  end loop;
  return null;
end $$;

-- Save the rules (light checks; at most 12 rules).
create or replace function public.set_auto_salvage(p_cfg jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  if c.id is null then raise exception 'No hero'; end if;
  if jsonb_typeof(p_cfg) <> 'object' then raise exception 'Bad settings'; end if;
  if jsonb_typeof(p_cfg -> 'rules') is distinct from 'array' then p_cfg := p_cfg || '{"rules": []}'; end if;
  if jsonb_array_length(p_cfg -> 'rules') > 12 then raise exception 'At most 12 rules'; end if;
  if length(p_cfg::text) > 20000 then raise exception 'Too many settings'; end if;
  update public.characters set auto_salvage = p_cfg where id = c.id;
  return p_cfg;
end $$;

-- Bag items the rules (saved or given) would dismantle now: [{id, rule}].
create or replace function public.auto_salvage_preview(p_cfg jsonb default null) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'rule', x.rule) order by x.id), '[]')
    from (select i.id, public.auto_salvage_rule(c.id, i, p_cfg) rule
            from public.my_character() c join public.inventory i on i.character_id = c.id
           where not i.equipped and not i.locked) x
   where x.rule is not null
$$;

-- Run the rules over the bag now.
create or replace function public.auto_salvage_bag() returns jsonb
language plpgsql security definer set search_path = public as $$
declare ids bigint[];
begin
  select array_agg((e ->> 'id')::bigint) into ids from jsonb_array_elements(public.auto_salvage_preview(null)) e;
  return public.dismantle_items(coalesce(ids, '{}'));
end $$;

-- Fresh loot: dismantle it on the spot when the rules say so.
create or replace function public.battle_auto_salvage() returns trigger
language plpgsql security definer set search_path = public as $$
declare cfg jsonb; i public.inventory; t public.item_templates; rule text; y jsonb;
begin
  if old.status <> 'active' or new.status <> 'won' or new.loot_item is null then return new; end if;
  select auto_salvage into cfg from public.characters where id = new.character_id;
  if not coalesce((cfg ->> 'on')::boolean, false) then return new; end if;
  select * into i from public.inventory
   where character_id = new.character_id and item_id = new.loot_item and acquired_at = now() and not equipped
   order by id desc limit 1;
  if i.id is null then return new; end if;
  rule := public.auto_salvage_rule(new.character_id, i, cfg);
  if rule is null then return new; end if;
  select * into t from public.item_templates where id = i.item_id;
  begin
    y := public.dismantle_core(new.character_id, i.id, true);
    if new.mode <> 'auto' then
      perform public.write_log(new.character_id, 'loot', format('Auto-dismantled %s (%s): %s.', public.inv_name(i, t), rule, public.res_text(y)));
    end if;
  exception when others then
    null; -- full Resource Bag and the like: keep the item
  end;
  return new;
end $$;
drop trigger if exists battle_auto_salvage on public.battles;
create trigger battle_auto_salvage after update of status on public.battles
  for each row execute function public.battle_auto_salvage();

-- get_my_state carries the rules.
create or replace function public.get_my_state() returns json
language plpgsql stable security definer set search_path = public as $$
declare s jsonb; cid uuid;
begin
  s := public.get_my_state_v0110()::jsonb;
  if s is null then return null; end if;
  cid := (s -> 'character' ->> 'id')::uuid;
  if jsonb_typeof(s -> 'inventory') = 'array' then
    s := jsonb_set(s, '{inventory}', (
      select coalesce(jsonb_agg(case when i.id is not null and not i.equipped
                                     then e || jsonb_build_object('salvage', public.dismantle_yield(i, t))
                                     else e end order by x.ord), '[]'::jsonb)
        from jsonb_array_elements(s -> 'inventory') with ordinality x(e, ord)
        left join public.inventory i on i.id = (x.e ->> 'id')::bigint
        left join public.item_templates t on t.id = i.item_id));
  end if;
  s := s || jsonb_build_object('auto_salvage', (select auto_salvage from public.characters where id = cid));
  return s::json;
end $$;

revoke execute on function public.auto_salvage_rule(uuid, public.inventory, jsonb), public.battle_auto_salvage() from public, anon, authenticated;
grant execute on function public.set_auto_salvage(jsonb), public.auto_salvage_preview(jsonb), public.auto_salvage_bag() to authenticated;
