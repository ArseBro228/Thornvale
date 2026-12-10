-- v0.13.2: auto-dismantle that always does its job, and says why when it doesn't. Safe to run again.
--
-- Arsen (2026-12-10): items from Auto-Battle that match the auto-dismantle rules must be taken apart
-- in the background, online or offline, and the summary must show clearly what was dismantled.
--
-- * A full bag no longer stops auto-dismantle: with auto-dismantle on, a drop is rolled even into a
--   full bag; if a rule takes it apart it never needs a slot, otherwise it is left behind as before.
-- * auto_salvage_check() = auto_salvage_rule() with a reason: {"rule": name} or {"keep": why}
--   (off, no rules, no rule matched, rarity, enchanted, better, empty slot, bonus lines...).
-- * battle_auto_salvage() records the fate of every drop for the Auto-Battle session
--   (dismantled / kept + why / left behind because the bag was full) and logs failures.
-- * auto_session_fight() stores that fate per item ("fate", "why", "rule").
-- Offline auto fights are played out on the server the moment the hero is back (or by any
-- sync), with exactly the same triggers, so they dismantle exactly like online ones.

create or replace function public.auto_salvage_check(cid uuid, i public.inventory, cfg jsonb default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare t public.item_templates; c public.characters; k jsonb; r jsonb; nb int; rar text; ix int := 0;
        worn numeric; ok boolean;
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
  if coalesce((k ->> 'better')::boolean, false) and cardinality(public.equip_slots_for(t.slot)) > 0 then
    select min(public.item_power(w, wt)) into worn
      from public.inventory w join public.item_templates wt on wt.id = w.item_id
     where w.character_id = cid and w.equip_slot = any (public.equip_slots_for(t.slot))
       and (wt.slot = t.slot or t.slot in ('weapon', 'shield'));
    -- an empty hand or ring slot also counts as "better"
    if (select count(*) from public.inventory w where w.character_id = cid and w.equip_slot = any (public.equip_slots_for(t.slot)))
         < cardinality(public.equip_slots_for(t.slot)) and t.slot not in ('weapon', 'shield') then return jsonb_build_object('keep', 'empty slot'); end if;
    if worn is null or public.item_power(i, t) > worn then return jsonb_build_object('keep', case when worn is null then 'empty slot' else 'better' end); end if;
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
end $$;


create or replace function public.auto_salvage_rule(cid uuid, i public.inventory, cfg jsonb default null) returns text
language sql stable security definer set search_path = public as $$
  select public.auto_salvage_check(cid, i, cfg) ->> 'rule'
$$;

-- battle_conclude: with auto-dismantle on, a full bag doesn't drop the loot before the rules see it.
create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;
select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
  'if loot.id is not null and public.bag_used(c.id) >= public.bag_capacity(c.id) then',
  'if loot.id is not null and public.bag_used(c.id) >= public.bag_capacity(c.id) and not coalesce((c.auto_salvage ->> ''on'')::boolean, false) then');

create or replace function public.battle_auto_salvage() returns trigger
language plpgsql security definer set search_path = public as $$
declare cfg jsonb; i public.inventory; t public.item_templates; chk jsonb; rule text; y jsonb; err text;
begin
  perform set_config('tv.loot_fate', '', true);
  if old.status <> 'active' or new.status <> 'won' or new.loot_item is null then return new; end if;
  select * into i from public.inventory
   where character_id = new.character_id and item_id = new.loot_item and acquired_at = now() and not equipped
   order by id desc limit 1;
  if i.id is null then return new; end if;
  select * into t from public.item_templates where id = i.item_id;
  select auto_salvage into cfg from public.characters where id = new.character_id;
  if not coalesce((cfg ->> 'on')::boolean, false) then
    chk := jsonb_build_object('keep', 'auto-dismantle is off');
  else
    chk := public.auto_salvage_check(new.character_id, i, cfg);
  end if;
  rule := chk ->> 'rule';
  if rule is not null then
    begin
      y := public.dismantle_core(new.character_id, i.id, true);
      perform set_config('tv.loot_fate', jsonb_build_object('fate', 'dismantled', 'rule', rule, 'yield', y, 'name', public.inv_name(i, t), 'rarity', coalesce(i.rarity, t.rarity))::text, true);
      if new.mode <> 'auto' then
        perform public.write_log(new.character_id, 'loot', format('Auto-dismantled %s (%s): %s.', public.inv_name(i, t), rule, public.res_text(y)));
      end if;
      return new;
    exception when others then
      err := sqlerrm;
      chk := jsonb_build_object('keep', 'could not dismantle: ' || err);
      perform public.write_log(new.character_id, 'info', format('Auto-dismantle could not take apart %s: %s', public.inv_name(i, t), err));
    end;
  end if;
  -- Kept. If it only got in because auto-dismantle is on and the bag was already full, leave it behind.
  if public.bag_used(new.character_id) > public.bag_capacity(new.character_id) then
    delete from public.inventory where id = i.id;
    perform public.write_log(new.character_id, 'info', format('Your bag is full, so you leave the %s behind.', public.inv_name(i, t)));
    perform set_config('tv.loot_fate', jsonb_build_object('fate', 'left', 'why', 'bag full', 'name', public.inv_name(i, t), 'rarity', i.rarity)::text, true);
  else
    perform set_config('tv.loot_fate', jsonb_build_object('fate', 'kept', 'why', chk ->> 'keep')::text, true);
  end if;
  return new;
end $$;
drop trigger if exists battle_auto_salvage on public.battles;
create trigger battle_auto_salvage after update of status on public.battles
  for each row execute function public.battle_auto_salvage();

-- The session keeps each drop's fate.
create or replace function public.auto_session_fight() returns trigger
language plpgsql security definer set search_path = public as $$
declare sid bigint; i public.inventory; t public.item_templates; it jsonb; f jsonb;
begin
  if new.mode <> 'auto' or old.status <> 'active' or new.status = 'active' then return null; end if;
  perform set_config('tv.auto_session', '', true);
  select id into sid from public.auto_sessions where character_id = new.character_id and ended_at is null order by id desc limit 1;
  if sid is null then return null; end if;
  if new.loot_item is not null then
    f := coalesce(nullif(current_setting('tv.loot_fate', true), ''), '{}')::jsonb;
    select * into t from public.item_templates where id = new.loot_item;
    select * into i from public.inventory
     where character_id = new.character_id and item_id = new.loot_item and acquired_at = now() and not equipped
     order by id desc limit 1;
    it := jsonb_build_object('id', new.loot_item,
                             'name', coalesce(f ->> 'name', case when i.id is null then t.name else public.inv_name(i, t) end),
                             'rarity', coalesce(i.rarity, f ->> 'rarity', t.rarity), 'slot', t.slot,
                             'salvaged', coalesce(f ->> 'fate', case when i.id is null then 'dismantled' else 'kept' end) = 'dismantled',
                             'fate', coalesce(f ->> 'fate', case when i.id is null then 'dismantled' else 'kept' end),
                             'why', f ->> 'why', 'rule', f ->> 'rule', 'yield', f -> 'yield', 'monster', new.monster_name);
  end if;
  perform set_config('tv.loot_fate', '', true);
  update public.auto_sessions set
    fights = fights + 1,
    won = won + (new.status = 'won')::int,
    lost = lost + (new.status = 'lost')::int,
    fled = fled + (new.status = 'fled')::int,
    ambushes = ambushes + new.ambush::int,
    xp = xp + greatest(coalesce(new.xp, 0), 0),
    gold = gold + greatest(coalesce(new.gold, 0), 0),
    gold_lost = gold_lost + greatest(-coalesce(new.gold, 0), 0),
    items = case when it is null then items when jsonb_array_length(items) >= 300 then items else items || jsonb_build_array(it) end
  where id = sid;
  return null;
end $$;

revoke execute on function public.auto_salvage_check(uuid, public.inventory, jsonb) from public, anon, authenticated;
revoke execute on function public.auto_salvage_rule(uuid, public.inventory, jsonb) from public, anon, authenticated;
