-- 0120 (v0.17.4): auto-dismantle keeps only gear you could really use, and the Junk Dealer buys
-- as much as you like in one go (bag items, any amount of each material, and spare consumables).
-- Re-runnable.

-- 1. Auto-dismantle. "Keep items better than what I wear" kept almost every drop for many heroes:
--    plate for a robe wearer, a sword for a scythe wielder, gear whose stats you don't have yet,
--    and every copy of the same upgrade. Now only gear you could put on now, of the weapon kind you
--    already use, and only the best copy of it (two for rings).
create or replace function public.auto_salvage_check(cid uuid, i inventory, cfg jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare t public.item_templates; c public.characters; k jsonb; r jsonb; nb int; rar text; ix int := 0;
        worn numeric; ok boolean; pw numeric; spare int;
begin
  if i.id is null then return jsonb_build_object('keep', 'gone'); end if;
  if i.locked then return jsonb_build_object('keep', 'locked'); end if;
  if i.equipped or i.equip_slot is not null then return jsonb_build_object('keep', 'worn'); end if;
  select * into c from public.characters where id = cid;
  cfg := coalesce(cfg, c.auto_salvage);
  if jsonb_typeof(cfg -> 'rules') <> 'array' or jsonb_array_length(cfg -> 'rules') = 0 then return jsonb_build_object('keep', 'no rules'); end if;
  select * into t from public.item_templates where id = i.item_id;
  if public.dismantle_yield(i, t) = '{}'::jsonb then return jsonb_build_object('keep', 'cannot be dismantled'); end if;
  rar := coalesce(i.rarity, t.rarity);
  nb := case when jsonb_typeof(i.bonus) = 'object' then (select count(*) from jsonb_object_keys(i.bonus))::int else 0 end;
  -- protections
  k := coalesce(cfg -> 'keep', '{}');
  if coalesce((k ->> 'enchanted')::boolean, true) and (i.enchanted or (jsonb_typeof(i.ench) = 'object' and i.ench <> '{}')) then return jsonb_build_object('keep', 'enchanted'); end if;
  if k ->> 'min_rarity' is not null and public.rarity_rank(rar) >= public.rarity_rank(k ->> 'min_rarity') then return jsonb_build_object('keep', 'rarity'); end if;
  if (k ->> 'min_bonuses')::int > 0 and nb >= (k ->> 'min_bonuses')::int then return jsonb_build_object('keep', 'bonus lines'); end if;
  if cardinality(public.jtext(k -> 'bonus_keys')) > 0 and jsonb_typeof(i.bonus) = 'object'
     and exists (select 1 from jsonb_object_keys(i.bonus) b where b = any (public.jtext(k -> 'bonus_keys'))) then return jsonb_build_object('keep', 'bonus kind'); end if;
  if coalesce((k ->> 'spikes')::boolean, false) and t.slot = 'shield' and (coalesce(t.spikes, 0) > 0 or i.bonus ? 'spikes') then return jsonb_build_object('keep', 'spikes'); end if;
  -- v0174: "better than what I wear" only counts gear you could put on now (stats, armor and weapon
  -- skill), a weapon of the kind you already fight with, and only the best copy of it in your bag:
  -- the third pair of the same boots is spare.
  if coalesce((k ->> 'better')::boolean, false) and cardinality(public.equip_slots_for(t.slot)) > 0
     and public.gear_req_error(cid, t) is null
     and (t.slot <> 'weapon' or not exists (select 1 from public.inventory w join public.item_templates wt on wt.id = w.item_id
                                             where w.character_id = cid and w.equip_slot in ('hand1', 'hand2') and wt.slot = 'weapon')
          or exists (select 1 from public.inventory w join public.item_templates wt on wt.id = w.item_id
                      where w.character_id = cid and w.equip_slot in ('hand1', 'hand2') and wt.wtype is not distinct from t.wtype)) then
    pw := public.item_power(i, t);
    select min(public.item_power(w, wt)) into worn
      from public.inventory w join public.item_templates wt on wt.id = w.item_id
     where w.character_id = cid and w.equip_slot = any (public.equip_slots_for(t.slot))
       and (wt.slot = t.slot or t.slot in ('weapon', 'shield'));
    -- How many copies in the bag already beat (or tie and came first) this one, and could be worn.
    select count(*) into spare from (
      select 1 from public.inventory o join public.item_templates ot on ot.id = o.item_id
       where o.character_id = cid and o.id <> i.id and not o.equipped and o.equip_slot is null and ot.slot = t.slot
         and (t.slot <> 'weapon' or ot.wtype is not distinct from t.wtype)
         and (public.item_power(o, ot) > pw or (public.item_power(o, ot) = pw and o.id < i.id))
         and (worn is null or public.item_power(o, ot) > worn)
         and public.gear_req_error(cid, ot) is null
       limit 2) s;
    if spare < (case when t.slot = 'ring' then 2 else 1 end) then
      -- an empty hand or ring slot also counts as "better"
      if (select count(*) from public.inventory w where w.character_id = cid and w.equip_slot = any (public.equip_slots_for(t.slot)))
           < cardinality(public.equip_slots_for(t.slot)) and t.slot not in ('weapon', 'shield') then return jsonb_build_object('keep', 'empty slot'); end if;
      if worn is null or pw > worn then return jsonb_build_object('keep', case when worn is null then 'empty slot' else 'better' end); end if;
    end if;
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
    if ok then return jsonb_build_object('rule', coalesce(nullif(trim(r ->> 'name'), ''), 'Rule ' || ix)); end if;
  end loop;
  return jsonb_build_object('keep', 'no rule matched');
end $function$

;

-- 2. The Junk Dealer: one sale for everything picked. p_items = bag item ids, p_res = {material: qty},
--    p_cons = {consumable: qty}. Consumables go for a quarter of the Apothecary price (brewed ones,
--    which have no shop price, for their listed price too).
create or replace function public.junk_sell_bulk(p_items bigint[] default '{}', p_res jsonb default '{}', p_cons jsonb default '{}')
returns json language plpgsql security definer set search_path = public as $$
declare c public.characters := public.city_require('junk'); n_i int := 0; g_i bigint := 0; n_r int := 0; g_r bigint := 0;
        n_c int := 0; g_c bigint := 0; k text; q int; r public.resources; k2 public.consumables; have int;
begin
  if jsonb_typeof(coalesce(p_res, '{}')) <> 'object' or jsonb_typeof(coalesce(p_cons, '{}')) <> 'object' then
    raise exception 'Bad sale';
  end if;
  if coalesce(array_length(p_items, 1), 0) > 0 then
    select count(*), coalesce(sum(public.inv_value(i, t)), 0) into n_i, g_i
      from public.inventory i join public.item_templates t on t.id = i.item_id
     where i.character_id = c.id and i.id = any(p_items) and not i.equipped and i.equip_slot is null and not i.locked;
    delete from public.inventory
     where character_id = c.id and id = any(p_items) and not equipped and equip_slot is null and not locked;
  end if;
  for k, q in select key, least(2000000000, greatest(0, floor(value::numeric)))::int from jsonb_each_text(coalesce(p_res, '{}')) loop
    continue when q <= 0;
    select * into r from public.resources where id = k;
    if r.id is null then raise exception 'Unknown material'; end if;
    perform public.res_take(c.id, r.id, q);
    n_r := n_r + q; g_r := g_r + r.value::bigint * q;
  end loop;
  for k, q in select key, least(2000000000, greatest(0, floor(value::numeric)))::int from jsonb_each_text(coalesce(p_cons, '{}')) loop
    continue when q <= 0;
    select * into k2 from public.consumables where id = k;
    if k2.id is null then raise exception 'Unknown consumable'; end if;
    select qty into have from public.character_consumables where character_id = c.id and consumable_id = k for update;
    if coalesce(have, 0) < q then raise exception 'You only have % × %', coalesce(have, 0), k2.name; end if;
    update public.character_consumables set qty = qty - q where character_id = c.id and consumable_id = k;
    n_c := n_c + q; g_c := g_c + greatest(1, floor(k2.price * 0.25))::bigint * q;
  end loop;
  if n_i + n_r + n_c = 0 then raise exception 'Nothing to sell (worn and locked items are kept)'; end if;
  update public.characters set gold = least(2000000000, gold::bigint + g_i + g_r + g_c) where id = c.id;
  perform public.write_log(c.id, 'info', format('Sold to the Junk Dealer for %s gold: %s.', g_i + g_r + g_c,
    array_to_string(array_remove(array[
      case when n_i > 0 then format('%s item%s', n_i, case when n_i = 1 then '' else 's' end) end,
      case when n_r > 0 then format('%s material%s', n_r, case when n_r = 1 then '' else 's' end) end,
      case when n_c > 0 then format('%s consumable%s', n_c, case when n_c = 1 then '' else 's' end) end], null), ', ')));
  return json_build_object('items', n_i, 'materials', n_r, 'consumables', n_c, 'gold', g_i + g_r + g_c);
end $$;
revoke execute on function public.junk_sell_bulk(bigint[], jsonb, jsonb) from public, anon;
grant execute on function public.junk_sell_bulk(bigint[], jsonb, jsonb) to authenticated;
