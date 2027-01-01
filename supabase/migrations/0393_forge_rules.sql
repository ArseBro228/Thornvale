-- v0.45.7 (Arsen): the maker of an exclusive piece says whether it may be reforged and whether the smith may upgrade it.
-- Without a word it is as it was: no reforging, upgrades like any piece. item_templates.forge carries 'reforge' (true) and 'upgrade' (false).
-- A reforged exclusive piece is a template of its own, 'forge~<n>~<level>' (a tool 'forge~<n>~t<tier>'), made from the design, and forge.of
-- names the design: whatever looks for the copies of a design looks for forge_ids(). Re-runnable. docs/DEVELOPMENT.md, "The Free Forge".
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. A design and the templates its reforged copies have
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.forge_ids(p_item text) returns text[] language sql stable security definer set search_path to 'public' as $$
  select array[p_item] || array(select t.id from public.item_templates t where t.forge ->> 'of' = p_item)
$$;
create or replace function public.forge_copies(p_item text) returns table(hero uuid, place text) language sql stable security definer set search_path to 'public' as $$
  with d as (select public.forge_ids(p_item) ids)
  select i.character_id, case when i.equipped then 'worn' else 'bag' end from public.inventory i, d where i.item_id = any(d.ids)
  union all select b.owner_id, 'stored' from public.bank_items b, d where b.item ->> 'item_id' = any(d.ids)
  union all select h.owner_id, 'stored' from public.home_items x join public.homes h on h.id = x.home_id, d where x.item ->> 'item_id' = any(d.ids)
  union all select g.character_id, 'stored' from public.pending_goods g, d where g.kind = 'item' and g.item ->> 'item_id' = any(d.ids)
  union all select l.seller_id, 'auction' from public.auction_listings l, d where l.item_id = any(d.ids) and l.status = 'open'
  union all select m.to_id, 'post' from d, public.mail m cross join lateral jsonb_array_elements(m.items) e
             where m.collected_at is null and e ->> 'item_id' = any(d.ids)
  union all select g.dropped_by, 'ground' from public.ground_items g, d where g.item_id = any(d.ids) and g.expires_at > now()
$$;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. A piece at another level (the numbers of reforged_template(), now used by both kinds)
-- ---------------------------------------------------------------------------------------------------------------
/** Gives the row nid, a fresh copy of b, the numbers of that piece at another item level. Nothing on it ever goes down. */
create or replace function public.grow_template(b public.item_templates, nid text, p_level integer) returns void language plpgsql security definer set search_path to 'public' as $$
declare n public.item_templates; f1 public.item_templates; f2 public.item_templates; pb public.item_templates; pn public.item_templates;
  k text; v numeric; a numeric; z numeric; m jsonb; q numeric; o jsonb := '{}'::jsonb; want int; got int; attrs constant text[] := array['str', 'dex', 'agi', 'intellect', 'spirit', 'vit', 'resolve'];
begin
  select * into n from public.item_templates where id = nid;
  perform public.named_item_fit(nid); select * into f1 from public.item_templates where id = nid;
  update public.item_templates set min_level = p_level where id = nid;
  perform public.named_item_fit(nid); select * into f2 from public.item_templates where id = nid;

  n.min_level := p_level;
  n.atk := round(public.reforge_grow(b.atk, f1.atk, f2.atk))::int;
  n.def := round(public.reforge_grow(b.def, f1.def, f2.def))::int;
  n.spell_power := round(public.reforge_grow(b.spell_power, f1.spell_power, f2.spell_power), 3);
  n.value := round(public.reforge_grow(b.value, f1.value, f2.value))::int;
  -- attributes: the sum grows, the largest shares get the points first; what the piece takes away (below zero) stays
  select coalesce(sum(greatest(0, (to_jsonb(f1) ->> x)::int)), 0), coalesce(sum(greatest(0, (to_jsonb(f2) ->> x)::int)), 0), coalesce(sum(greatest(0, (to_jsonb(b) ->> x)::int)), 0)
    into a, z, v from unnest(attrs) x;
  if v > 0 then
    want := round(public.reforge_grow(v, a, z))::int; q := want / v;
    select coalesce(jsonb_object_agg(x, floor((to_jsonb(b) ->> x)::int * q)::int), '{}'::jsonb), coalesce(sum(floor((to_jsonb(b) ->> x)::int * q)), 0) into o, got
      from unnest(attrs) x where (to_jsonb(b) ->> x)::int > 0;
    for k in select x from unnest(attrs) x where (to_jsonb(b) ->> x)::int > 0 order by (to_jsonb(b) ->> x)::int * q - floor((to_jsonb(b) ->> x)::int * q) desc, (to_jsonb(b) ->> x)::int desc, x limit greatest(0, want - got) loop
      o := o || jsonb_build_object(k, (o ->> k)::int + 1);
    end loop;
  end if;
  -- what it asks for grows as on the plain pieces, or with the level where the plain ones ask for nothing
  a := f1.req_str + f1.req_agi + f1.req_int + f1.req_dex; z := f2.req_str + f2.req_agi + f2.req_int + f2.req_dex;
  q := greatest(1, case when a > 0 and z > 0 then z / a else p_level::numeric / greatest(1, b.min_level) end);
  o := o || jsonb_build_object('req_str', round(b.req_str * q)::int, 'req_agi', round(b.req_agi * q)::int, 'req_int', round(b.req_int * q)::int, 'req_dex', round(b.req_dex * q)::int);
  if b.prof is not null then o := o || jsonb_build_object('prof_level', greatest(b.prof_level, public.prof_need(public.level_tier(p_level)))); end if;
  -- spikes and the bonuses of the kind (a scythe's servants) grow as they do on the plain pieces
  select p.* into pb from public.item_templates p join public.recipes r on r.out_kind = 'item' and r.out_id = p.id
   where p.slot = b.slot and coalesce(p.wtype, p.armor_type, '') = coalesce(b.wtype, b.armor_type, '') and r.tier = public.level_tier(greatest(1, b.min_level)) and (p.spikes > 0) = (b.spikes > 0) order by r.sort, r.id limit 1;
  select p.* into pn from public.item_templates p join public.recipes r on r.out_kind = 'item' and r.out_id = p.id
   where p.slot = b.slot and coalesce(p.wtype, p.armor_type, '') = coalesce(b.wtype, b.armor_type, '') and r.tier = public.level_tier(p_level) and (p.spikes > 0) = (b.spikes > 0) order by r.sort, r.id limit 1;
  if pb.spikes > 0 and pn.spikes > pb.spikes then o := o || jsonb_build_object('spikes', round(b.spikes * pn.spikes / pb.spikes, 3)); end if;
  m := b.mods;
  for k, v in select key, value::numeric from jsonb_each_text(m) loop
    a := (pb.mods ->> k)::numeric; z := (pn.mods ->> k)::numeric;
    if a > 0 and z > a then m := m || jsonb_build_object(k, round(v * z / a, 4)); end if;
  end loop;
  n := jsonb_populate_record(n, o || jsonb_build_object('mods', m));
  update public.item_templates x set min_level = n.min_level, atk = n.atk, def = n.def, spell_power = n.spell_power, value = n.value, str = n.str, dex = n.dex, agi = n.agi,
         intellect = n.intellect, spirit = n.spirit, vit = n.vit, resolve = n.resolve, req_str = n.req_str, req_agi = n.req_agi, req_int = n.req_int, req_dex = n.req_dex,
         prof_level = n.prof_level, spikes = n.spikes, mods = n.mods where x.id = nid;
end $$;
create or replace function public.reforged_template(p_item text, p_level integer) returns text language plpgsql security definer set search_path to 'public' as $$
declare b public.item_templates; n public.item_templates; nid text;
begin
  select * into b from public.item_templates where id = p_item;
  if b.base_id is not null then select * into b from public.item_templates where id = b.base_id; end if;
  if b.id is null or p_level is null then return null; end if;
  nid := b.id || '~' || p_level;
  if exists (select 1 from public.item_templates where id = nid) then return nid; end if;
  n := jsonb_populate_record(b, jsonb_build_object('id', nid, 'base_id', b.id, 'made_value', 0));
  insert into public.item_templates select n.* on conflict (id) do nothing;
  if not found then return nid; end if;   -- somebody else made it this moment
  perform public.grow_template(b, nid, p_level);
  return nid;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Reforging an exclusive piece
-- ---------------------------------------------------------------------------------------------------------------
/** Makes (or makes anew) the template of design d one or more tiers up: p_level is an item level, for a tool a tool tier. */
create or replace function public.forge_grow(d public.item_templates, nid text, p_level integer) returns void language plpgsql security definer set search_path to 'public' as $$
declare n public.item_templates; pb public.item_templates; pn public.item_templates; k int;
begin
  n := jsonb_populate_record(d, jsonb_build_object('id', nid, 'made_value', 0, 'forge', d.forge || jsonb_build_object('of', d.id)));
  if exists (select 1 from public.item_templates where id = nid) then
    update public.item_templates set (name, flavor, rarity, min_level, value, spell_power, speed, mount_speed, capacity, res_capacity,
        belt_uses, belt_carry, prof_level, atk, def, str, agi, intellect, vit, dex, spirit, resolve, req_str, req_agi, req_int, req_dex, tool_tier, holds, perk, mods, forge, spikes)
      = (n.name, n.flavor, n.rarity, n.min_level, n.value, n.spell_power, n.speed, n.mount_speed, n.capacity, n.res_capacity,
        n.belt_uses, n.belt_carry, n.prof_level, n.atk, n.def, n.str, n.agi, n.intellect, n.vit, n.dex, n.spirit, n.resolve, n.req_str, n.req_agi, n.req_int, n.req_dex, n.tool_tier, n.holds, n.perk, n.mods, n.forge, n.spikes)
     where id = nid;
  else
    insert into public.item_templates select n.* on conflict (id) do nothing;
    if not found then return; end if;   -- somebody else made it this moment
  end if;
  if d.slot <> 'tool' then
    perform public.grow_template(n, nid, greatest(p_level, d.min_level));
    return;
  end if;
  -- A tool goes by its tier: what the next pattern of its kind asks and is worth.
  k := greatest(p_level, coalesce(d.tool_tier, 1));
  select p.* into pb from public.item_templates p join public.recipes r on r.out_kind = 'item' and r.out_id = p.id
   where r.kind = 'tool' and p.tool_kind = d.tool_kind and p.tool_tier = coalesce(d.tool_tier, 1) order by r.sort, r.id limit 1;
  select p.* into pn from public.item_templates p join public.recipes r on r.out_kind = 'item' and r.out_id = p.id
   where r.kind = 'tool' and p.tool_kind = d.tool_kind and p.tool_tier = k order by r.sort, r.id limit 1;
  update public.item_templates set tool_tier = k, value = round(public.reforge_grow(d.value, pb.value, pn.value))::int,
      prof_level = greatest(d.prof_level, coalesce(pn.prof_level, 0)), req_str = greatest(d.req_str, coalesce(pn.req_str, 0)),
      req_dex = greatest(d.req_dex, coalesce(pn.req_dex, 0)), req_agi = greatest(d.req_agi, coalesce(pn.req_agi, 0)),
      req_int = greatest(d.req_int, coalesce(pn.req_int, 0))
   where id = nid;
end $$;
/** An exclusive piece one tier up, always made from the design and not from the last step, so that nothing is rounded twice. */
create or replace function public.forge_reforged(t public.item_templates) returns text language plpgsql security definer set search_path to 'public' as $$
declare d public.item_templates; nid text; lvl int;
begin
  select * into d from public.item_templates where id = coalesce(t.forge ->> 'of', t.id);
  lvl := case when t.slot = 'tool' then public.tpl_tier(t) + 1 else public.reforge_level(t.min_level) end;
  if d.id is null or lvl is null then return null; end if;
  nid := d.id || case when t.slot = 'tool' then '~t' else '~' end || lvl;
  if not exists (select 1 from public.item_templates where id = nid) then perform public.forge_grow(d, nid, lvl); end if;
  return nid;
end $$;
select pg_temp.patch('public.reforge_recipe(public.item_templates)', 'if t.forge is not null then return null; end if;   /* v0443 */',
  'if t.forge is not null and coalesce(t.forge ->> ''reforge'', '''') <> ''true'' then return null; end if;   /* v0443, v0457: its maker says */');
select pg_temp.patch('public.reforge_plan(uuid, bigint, boolean)', 'nid := case when exists (select 1 from public.recipes q',
  'nid := case when t.forge is not null then public.forge_reforged(t) when exists (select 1 from public.recipes q');

-- ---------------------------------------------------------------------------------------------------------------
-- 4. The smith
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.upgrade_item_core(bigint)', '  cost := public.upgrade_cost(i, t);',
  '  if t.forge ->> ''upgrade'' = ''false'' then raise exception ''This exclusive piece cannot be upgraded'' using detail = public.err_ev(''e_forge_no_upgrade'', ''[]''::jsonb); end if;   /* v0457 */
  cost := public.upgrade_cost(i, t);');

-- ---------------------------------------------------------------------------------------------------------------
-- 5. The forge: saving, taking back and deleting reach the reforged ones too
-- ---------------------------------------------------------------------------------------------------------------
/** The level a piece's lines are sized by: its item level, for a tool that of its tier (as in reforge_piece). */
create or replace function public.forge_level(t public.item_templates) returns integer language sql immutable set search_path to 'public' as $$
  select case when t.slot = 'tool' then public.tier_level(public.tpl_tier(t)) else greatest(1, t.min_level) end
$$;
/** A design's lines as reforge_piece() grows them from one level to another. */
create or replace function public.forge_scaled(p_lines jsonb, p_from integer, p_to integer) returns jsonb language sql immutable set search_path to 'public' as $$
  select coalesce(jsonb_object_agg(x.k, case when abs(x.v) < 0.0005 then 0
      else round(x.v * x.f, case when x.k in ('atk', 'def', 'str', 'dex', 'agi', 'intellect', 'spirit', 'vit', 'resolve', 'mana') then 0 else 4 end) end), '{}'::jsonb)
    from (select key k, value::numeric v, coalesce(public.ench_max(key, p_to, 0) / nullif(public.ench_max(key, p_from, 0), 0), 1) f
            from jsonb_each_text(coalesce(p_lines, '{}'::jsonb))) x
$$;
/** Gives the copies that lie under one template the design as it is now: in the bags, then the ones put away in a bank or a house. */
create or replace function public.forge_refresh(p_item text, p_was jsonb, p_new jsonb, p_old jsonb, p_look jsonb, t public.item_templates,
  p_unbreakable boolean, p_quality text, p_bound boolean) returns void language plpgsql security definer set search_path to 'public' as $$
begin
  update public.inventory i set
      (bonus, temper, temper_bonus, heart, heart_bonus) = (select x.n -> 'bonus', x.n ->> 'temper', nullif(x.n -> 'temper_bonus', 'null'::jsonb), x.n ->> 'heart', nullif(x.n -> 'heart_bonus', 'null'::jsonb)
        from (select public.forge_recopy(to_jsonb(i), p_was, p_new, p_old, p_look, t) n) x),
      rarity = t.rarity,
      quality = p_quality,
      locked = i.locked or p_bound,
      durability = case when p_unbreakable then null
                        when i.max_durability is null and public.gear_kind(t.slot) in ('weapon', 'armor') then 60 else i.durability end,
      max_durability = case when p_unbreakable then null
                            when i.max_durability is null and public.gear_kind(t.slot) in ('weapon', 'armor') then 60 else i.max_durability end
   where i.item_id = p_item;
  update public.bank_items b set item = b.item || public.forge_recopy(b.item, p_was, p_new, p_old, p_look, t) || jsonb_build_object('rarity', t.rarity, 'quality', p_quality,
      'locked', coalesce((b.item ->> 'locked')::boolean, false) or p_bound) || case when p_unbreakable then jsonb_build_object('durability', null, 'max_durability', null) else '{}'::jsonb end
   where b.item ->> 'item_id' = p_item;
  update public.home_items b set item = b.item || public.forge_recopy(b.item, p_was, p_new, p_old, p_look, t) || jsonb_build_object('rarity', t.rarity, 'quality', p_quality,
      'locked', coalesce((b.item ->> 'locked')::boolean, false) or p_bound) || case when p_unbreakable then jsonb_build_object('durability', null, 'max_durability', null) else '{}'::jsonb end
   where b.item ->> 'item_id' = p_item;
  update public.pending_goods b set item = b.item || public.forge_recopy(b.item, p_was, p_new, p_old, p_look, t) || jsonb_build_object('rarity', t.rarity, 'quality', p_quality,
      'locked', coalesce((b.item ->> 'locked')::boolean, false) or p_bound) || case when p_unbreakable then jsonb_build_object('durability', null, 'max_durability', null) else '{}'::jsonb end
   where b.kind = 'item' and b.item ->> 'item_id' = p_item;
end $$;
create or replace function public.admin_forge_save(p_design jsonb, p_id bigint default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  who text; d public.forge_designs; base public.item_templates; t public.item_templates; was public.forge_designs;
  nm text; fl text; rar text; k text; v numeric; lines jsonb := '{}'; look jsonb; bound boolean; tid text; nid bigint;
  o jsonb; worn uuid[]; q text; prev public.item_templates; main public.item_templates; v2 public.item_templates; nv public.item_templates;
begin
  who := public.admin_check();
  if jsonb_typeof(p_design) is distinct from 'object' then
    raise exception 'No such design' using detail = public.err_ev('e_forge_gone', '[]'::jsonb);
  end if;
  if p_id is not null then
    select * into was from public.forge_designs where id = p_id for update;
    if was.id is null then raise exception 'No such design' using detail = public.err_ev('e_forge_gone', '[]'::jsonb); end if;
  end if;
  select * into base from public.item_templates where id = coalesce(was.base_id, p_design ->> 'base');
  if base.id is null or base.base_id is not null or not (base.slot = any(public.forge_slots())) then
    raise exception 'Choose a weapon, armor, jewel, belt, bag, horse or tool to build on' using detail = public.err_ev('e_forge_base', '[]'::jsonb);
  end if;

  nm := btrim(regexp_replace(coalesce(p_design ->> 'name', ''), '[[:cntrl:]<>]', '', 'g'));
  if char_length(nm) not between 2 and 60 then raise exception 'Name it: 2 to 60 characters' using detail = public.err_ev('e_forge_name', '[]'::jsonb); end if;
  fl := nullif(btrim(regexp_replace(coalesce(p_design ->> 'flavor', ''), '[[:cntrl:]<>]', ' ', 'g')), '');
  if char_length(fl) > 300 then raise exception 'The description is too long (300 characters)' using detail = public.err_ev('e_forge_flavor', '[]'::jsonb); end if;
  rar := coalesce(p_design ->> 'rarity', 'mythical');
  if rar not in ('trash','common','uncommon','rare','epic','legendary','mythical') then
    raise exception 'Unknown rarity' using detail = public.err_ev('e_unknown_rarity', '[]'::jsonb);
  end if;

  for k in select jsonb_object_keys(case when jsonb_typeof(p_design -> 'bonus') = 'object' then p_design -> 'bonus' else '{}'::jsonb end) loop
    if not (k = any(public.forge_keys())) then raise exception 'Unknown bonus %', k using detail = public.err_ev('e_unknown_bonus', jsonb_build_array(k)); end if;
    if jsonb_typeof(p_design -> 'bonus' -> k) <> 'number' then raise exception 'Bonus % must be a number', k using detail = public.err_ev('e_bonus_must_be_number', jsonb_build_array(k)); end if;
    v := (p_design -> 'bonus' ->> k)::numeric;
    if abs(v) > public.bonus_limit(k) then
      raise exception 'Bonus % must be between -% and %', k, public.bonus_limit_text(k), public.bonus_limit_text(k)
        using detail = public.err_ev('e_bonus_must_be_between', jsonb_build_array(k, public.bonus_limit_text(k), public.bonus_limit_text(k)));
    end if;
    if v <> 0 then lines := lines || jsonb_build_object(k, v); end if;
  end loop;

  bound := coalesce((p_design ->> 'bound') <> 'false', true);
  look := jsonb_build_object('bound', bound)
    -- What may be done with the piece later. Only what differs from the usual is kept: no reforging, upgrades at the smith.
    || case when p_design ->> 'reforge' = 'true' then '{"reforge": true}'::jsonb else '{}'::jsonb end
    || case when p_design ->> 'upgrade' = 'false' then '{"upgrade": false}'::jsonb else '{}'::jsonb end;
  if coalesce(p_design ->> 'look', '') <> '' then
    if p_design ->> 'look' !~ '^[a-z0-9_]{1,40}$' then raise exception 'Unknown look' using detail = public.err_ev('e_forge_look', '[]'::jsonb); end if;
    look := look || jsonb_build_object('look', p_design ->> 'look');
  end if;
  foreach k in array array['color', 'trim', 'glow'] loop
    if coalesce(p_design ->> k, '') <> '' then
      if p_design ->> k !~ '^#[0-9a-f]{6}$' then raise exception 'Unknown look' using detail = public.err_ev('e_forge_look', '[]'::jsonb); end if;
      look := look || jsonb_build_object(k, p_design ->> k);
    end if;
  end loop;

  q := coalesce(p_design ->> 'quality', 'normal');
  if q not in ('crude','normal','fine','superior','masterwork') then raise exception 'Unknown quality' using detail = public.err_ev('e_unknown_quality', '[]'::jsonb); end if;
  if q <> 'normal' then look := look || jsonb_build_object('quality', q); end if;
  -- Which numbers were typed by hand and which lines were rolled: the form reads them back, so that a change of rarity keeps the first.
  foreach k in array array['typed', 'rolled'] loop
    continue when jsonb_typeof(p_design -> k) is distinct from 'array';
    look := look || jsonb_build_object(k, coalesce((select jsonb_agg(x.word) from (
      select e.word from jsonb_array_elements_text(p_design -> k) e(word) where e.word ~ '^[a-z_:]{1,30}$' limit 60) x), '[]'::jsonb));
  end loop;

  -- The workshop's own choices: a shape, a temper (a second stone, a handle, a lining) and a heart.
  if coalesce(p_design ->> 'shape', '') <> '' then
    if not exists (select 1 from public.shapes x where x.id = p_design ->> 'shape' and x.family = public.shape_family(base)) then
      raise exception 'There is no such shape for %', base.name using detail = public.err_ev('e_shape_none', jsonb_build_array(base.name));
    end if;
    look := look || jsonb_build_object('shape', p_design ->> 'shape');
  end if;
  if coalesce(p_design ->> 'temper', '') <> '' then
    if not exists (select 1 from public.tempers x where x.id = p_design ->> 'temper' and x.family = public.temper_family(base)) then
      raise exception '% takes no temper', base.name using detail = public.err_ev('e_temper_none', jsonb_build_array(base.name));
    end if;
    look := look || jsonb_build_object('temper', p_design ->> 'temper');
  end if;
  if coalesce(p_design ->> 'heart', '') <> '' then
    if not coalesce(public.takes_heart(base), false) or not exists (select 1 from public.hearts x where x.id = p_design ->> 'heart') then
      raise exception '% takes no heart', base.name using detail = public.err_ev('e_heart_none', jsonb_build_array(base.name));
    end if;
    look := look || jsonb_build_object('heart', p_design ->> 'heart');
  end if;

  if was.id is null then
    nid := nextval(pg_get_serial_sequence('public.forge_designs', 'id'));
    tid := 'forge~' || nid;
  else
    tid := was.template_id;
  end if;

  -- The new row: the base piece, with everything the admin chose laid over it. The extra lines ride on each copy, so
  -- the base's own fixed lines are dropped (the panel starts a design with them among its lines).
  o := jsonb_build_object('id', tid, 'base_id', base.id, 'shape', null, 'made_value', 0, 'mods', '{}'::jsonb, 'forge', look,
    'name', nm, 'flavor', fl, 'rarity', rar,
    'min_level', public.forge_num(p_design, 'min_level', 1, 90, base.min_level),
    'spikes', public.forge_num(p_design, 'spikes', -100, 100, base.spikes, false),
    'value', public.forge_num(p_design, 'value', 0, 100000000, base.value),
    'spell_power', public.forge_num(p_design, 'spell_power', -1000, 1000, base.spell_power, false),
    'speed', public.forge_num(p_design, 'speed', -1000, 1000, base.speed, false),
    'mount_speed', public.forge_num(p_design, 'mount_speed', 0, 100, base.mount_speed, false),
    'capacity', public.forge_num(p_design, 'capacity', 0, 10000, base.capacity),
    'res_capacity', public.forge_num(p_design, 'res_capacity', 0, 1000000, base.res_capacity),
    'belt_uses', public.forge_num(p_design, 'belt_uses', 0, 1000, base.belt_uses),
    'belt_carry', public.forge_num(p_design, 'belt_carry', 0, 10000, base.belt_carry),
    'prof_level', public.forge_num(p_design, 'prof_level', 0, 1000, 0));
  -- Quivers, bolt pouches and shot bags: how much they hold, and what they add to the shot.
  if base.slot = 'holder' then
    o := o || jsonb_build_object('holds', public.forge_num(p_design, 'holds', 0, 1000000, coalesce(base.holds, 500)),
      'perk', public.forge_num(p_design, 'perk', 0, 5, coalesce(base.perk, 0), false));
  end if;
  foreach k in array array['atk','def','str','agi','intellect','vit','dex','spirit','resolve'] loop
    o := o || jsonb_build_object(k, public.forge_num(p_design, k, -10000000, 10000000, (to_jsonb(base) ->> k)::numeric));
  end loop;
  foreach k in array array['req_str','req_agi','req_int','req_dex'] loop
    o := o || jsonb_build_object(k, public.forge_num(p_design, k, 0, 10000000, 0));
  end loop;
  if base.slot = 'tool' then o := o || jsonb_build_object('tool_tier', public.forge_num(p_design, 'tool_tier', 1, 18, coalesce(base.tool_tier, 1))); end if;
  t := jsonb_populate_record(base, o);

  if was.id is null then
    insert into public.item_templates select (t).*;
    insert into public.forge_designs (id, template_id, base_id, bonus, unbreakable, max_copies, created_by)
    values (nid, tid, base.id, lines, coalesce((p_design ->> 'unbreakable') <> 'false', true),
            public.forge_num(p_design, 'max_copies', 1, 1000000, null), who)
    returning * into d;
  else
    -- Who wears it keeps the health they have now, also when the change lowers their maximum.
    worn := array(select distinct i.character_id from public.inventory i where i.item_id = any(public.forge_ids(tid)) and i.equipped);
    perform public.heroes_lock(array(select distinct c.hero from public.forge_copies(tid) c where c.hero is not null));
    perform public.set_hp(x, public.current_hp(x)) from unnest(worn) x;
    select * into prev from public.item_templates where id = tid;

    update public.item_templates set (name, flavor, rarity, min_level, value, spell_power, speed, mount_speed, capacity, res_capacity,
        belt_uses, belt_carry, prof_level, atk, def, str, agi, intellect, vit, dex, spirit, resolve, req_str, req_agi, req_int, req_dex, tool_tier, holds, perk, mods, forge, spikes)
      = (t.name, t.flavor, t.rarity, t.min_level, t.value, t.spell_power, t.speed, t.mount_speed, t.capacity, t.res_capacity,
        t.belt_uses, t.belt_carry, t.prof_level, t.atk, t.def, t.str, t.agi, t.intellect, t.vit, t.dex, t.spirit, t.resolve, t.req_str, t.req_agi, t.req_int, t.req_dex, t.tool_tier, t.holds, t.perk, t.mods, t.forge, t.spikes)
     where id = tid;
    update public.forge_designs set bonus = lines, unbreakable = coalesce((p_design ->> 'unbreakable') <> 'false', true),
        max_copies = public.forge_num(p_design, 'max_copies', 1, 1000000, null), updated_at = now()
     where id = was.id returning * into d;

    perform public.forge_refresh(tid, was.bonus, d.bonus, prev.forge, look, t, d.unbreakable, q, bound);
    -- The reforged ones: made anew from the design at their own level, with the design's lines grown as the reforging grew them.
    select * into main from public.item_templates where id = tid;
    for v2 in select * from public.item_templates x where x.forge ->> 'of' = tid order by x.id loop
      perform public.forge_grow(main, v2.id, case when v2.slot = 'tool' then v2.tool_tier else v2.min_level end);
      select * into nv from public.item_templates where id = v2.id;
      perform public.forge_refresh(v2.id, public.forge_scaled(was.bonus, public.forge_level(prev), public.forge_level(v2)),
        public.forge_scaled(d.bonus, public.forge_level(main), public.forge_level(nv)), v2.forge, nv.forge, nv, d.unbreakable, q, bound);
    end loop;
  end if;

  perform public.admin_note_world(who, 'Free Forge', case when was.id is null then 'forge_new' else 'forge_edit' end, format('%s (%s %s)', t.name, t.rarity, t.slot));
  return public.forge_json(d);
end $$;

select pg_temp.patch('public.admin_forge_take(bigint, uuid)', 'item_id = t.id', 'item_id = any(public.forge_ids(t.id))');
select pg_temp.patch('public.admin_forge_take(bigint, uuid)', 'item ->> ''item_id'' = t.id', 'item ->> ''item_id'' = any(public.forge_ids(t.id))');
select pg_temp.patch('public.admin_forge_take(bigint, uuid)', 'e ->> ''item_id'' <> t.id', 'e ->> ''item_id'' <> all(public.forge_ids(t.id))');
select pg_temp.patch('public.admin_forge_take(bigint, uuid)', 'items @> jsonb_build_array(jsonb_build_object(''item_id'', t.id))',
  'exists (select 1 from jsonb_array_elements(items) g where g ->> ''item_id'' = any(public.forge_ids(t.id)))');
select pg_temp.patch('public.admin_forge_delete(bigint)', 'delete from public.item_templates where id = d.template_id;',
  'delete from public.item_templates where id = any(public.forge_ids(d.template_id));');

revoke all on function public.forge_ids(text), public.grow_template(public.item_templates, text, integer), public.forge_grow(public.item_templates, text, integer),
  public.forge_reforged(public.item_templates), public.forge_level(public.item_templates), public.forge_scaled(jsonb, integer, integer),
  public.forge_refresh(text, jsonb, jsonb, jsonb, jsonb, public.item_templates, boolean, text, boolean) from public, anon, authenticated;
-- ---- Ukrainian (written by npm run l10n -- 0393) ----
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

-- Interface, patch notes and journal lines (11)
with t(k, uk, src) as (values
  ('Can be reforged: a workshop takes it a tier up, for materials and gold', 'Можна перекувати: майстерня піднімає її на ранг вище за матеріали й золото', 'Can be reforged: a workshop takes it a tier up, for materials and gold'),
  ('It is of the last tier already, so there is nothing to reforge it into.', 'Вона вже останнього рангу, тож перековувати її нема в що.', 'It is of the last tier already, so there is nothing to reforge it into.'),
  ('Can be upgraded at the smith (+1, +2 and on)', 'Можна покращувати в коваля (+1, +2 і далі)', 'Can be upgraded at the smith (+1, +2 and on)'),
  ('It can be reforged and upgraded.', 'Її можна перекувати й покращити.', 'It can be reforged and upgraded.'),
  ('It can be reforged, not upgraded.', 'Її можна перекувати, але не покращити.', 'It can be reforged, not upgraded.'),
  ('It can be upgraded, not reforged.', 'Її можна покращити, але не перекувати.', 'It can be upgraded, not reforged.'),
  ('It cannot be reforged or upgraded.', 'Її не можна ні перекувати, ні покращити.', 'It cannot be reforged or upgraded.'),
  ('It cannot be upgraded.', 'Її не можна покращити.', 'It cannot be upgraded.'),
  ('An exclusive piece of the keepers can be reforged only if its card says so.', 'Ексклюзивну річ Хранителів можна перекувати, лише якщо так написано на її картці.', 'An exclusive piece of the keepers can be reforged only if its card says so.'),
  ('The Keepers Decide', 'Вирішують Хранителі', 'The Keepers Decide'),
  ('The keepers now choose for each exclusive piece whether it can be reforged and whether the smith can upgrade it. Its card says which.', 'Тепер Хранителі для кожної ексклюзивної речі вирішують, чи можна її перекувати і чи може коваль її покращити. Це написано на її картці.', 'The keepers now choose for each exclusive piece whether it can be reforged and whether the smith can upgrade it. Its card says which.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0393 migration'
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

-- Error codes (1)
with t(k, uk, src) as (values
  ('e_forge_no_upgrade', 'Цю ексклюзивну річ не можна покращити', 'This exclusive piece cannot be upgraded')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, pg_temp.names(l.code, t.uk), t.src, '0393 migration'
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
