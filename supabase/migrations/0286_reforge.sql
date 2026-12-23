-- "Reforging": a piece you love goes one tier up and keeps what is on it: its rarity, quality, bonuses, enchantments, runes, temper and heart.
-- A piece made after a pattern becomes the next pattern (Iron Sword -> Silver Sword). A named piece keeps its name: it gets a template of its own for
-- the new level (id '<piece>~<level>', item_templates.base_id = the piece), made the first time somebody asks for it.
-- Re-runnable. How it works: docs/DEVELOPMENT.md, "Reforging".
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. Templates of reforged pieces
-- ---------------------------------------------------------------------------------------------------------------
alter table public.item_templates add column if not exists base_id text references public.item_templates(id) on delete cascade;
create index if not exists item_templates_base on public.item_templates (base_id) where base_id is not null;
/** The piece this one was before it was reforged for the first time. The Junk Dealer goes on paying for that one. */
alter table public.inventory add column if not exists reforged text;

/** The next pattern for this piece: for a piece made after a pattern the same pattern one tier up, for a named piece the plain pattern of its kind.
    Null when there is none (the last tier, tools, belts and what no workshop makes). */
create or replace function public.reforge_recipe(t public.item_templates) returns public.recipes language plpgsql stable security definer set search_path to 'public' as $$
declare r public.recipes; o public.recipes; k int := public.level_tier(greatest(1, t.min_level));
begin
  select * into o from public.recipes x where x.out_kind = 'item' and x.out_id = t.id and x.kind in ('weapon', 'armor', 'jewelry') limit 1;
  if o.id is not null then
    select * into r from public.recipes x where x.out_kind = 'item' and x.out_id = regexp_replace(t.id, '_\d+$', '_' || public.mat_no(o.tier + 1));
    return r;
  end if;
  if t.slot not in ('weapon', 'shield', 'head', 'shoulders', 'chest', 'hands', 'legs', 'feet', 'necklace', 'ring', 'artifact') then return null; end if;
  select x.* into r from public.recipes x join public.item_templates p on p.id = x.out_id
   where x.out_kind = 'item' and x.kind in ('weapon', 'armor', 'jewelry') and x.tier = k + 1 and p.slot = t.slot
     and coalesce(p.wtype, p.armor_type, '') = coalesce(t.wtype, t.armor_type, case when t.slot in ('head', 'hands') then 'light' else '' end)   -- a crown or old gloves without a kind go by the light patterns
   order by (p.spikes > 0) = (t.spikes > 0) desc, x.sort, x.id limit 1;
  return r;
end $$;
/** The level of a piece one tier up. A named piece keeps its place inside the tier: level 27 (tier 6 begins at 25) becomes 32. */
create or replace function public.reforge_level(p_level integer) returns integer language sql immutable set search_path to 'public' as $$
  select case when k >= 18 then null when k >= 14 then public.tier_level(k + 1)
              else public.tier_level(k + 1) + greatest(0, least(4, greatest(1, p_level) - public.tier_level(k))) end
    from (select public.level_tier(greatest(1, p_level)) k) x
$$;
/** The template of a named piece at another level. Made the first time it is needed, always from the piece itself, so nothing is rounded twice.
    Every number becomes that of a usual named piece of its kind at the new level (named_item_fit). A piece that was better or worse than usual stays so by
    up to a tenth: without that end, one lucky number of a level 1 dagger would grow into the best weapon of the world. Nothing on it ever goes down. */
create or replace function public.reforge_grow(p_was numeric, p_usual numeric, p_next numeric) returns numeric language sql immutable set search_path to 'public' as $$
  select case when p_usual > 0 and p_next > 0 then greatest(p_was, p_next * greatest(0.9, least(1.1, p_was / p_usual))) else p_was end
$$;
create or replace function public.reforged_template(p_item text, p_level integer) returns text language plpgsql security definer set search_path to 'public' as $$
declare b public.item_templates; n public.item_templates; f1 public.item_templates; f2 public.item_templates; pb public.item_templates; pn public.item_templates; nid text;
  k text; v numeric; a numeric; z numeric; m jsonb; q numeric; o jsonb := '{}'::jsonb; want int; got int; attrs constant text[] := array['str', 'dex', 'agi', 'intellect', 'spirit', 'vit', 'resolve'];
begin
  select * into b from public.item_templates where id = p_item;
  if b.base_id is not null then select * into b from public.item_templates where id = b.base_id; end if;
  if b.id is null or p_level is null then return null; end if;
  nid := b.id || '~' || p_level;
  if exists (select 1 from public.item_templates where id = nid) then return nid; end if;
  n := jsonb_populate_record(b, jsonb_build_object('id', nid, 'base_id', b.id, 'made_value', 0));
  insert into public.item_templates select n.* on conflict (id) do nothing;
  if not found then return nid; end if;   -- somebody else made it this moment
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
  return nid;
end $$;

-- Players' devices keep a list of all pieces. A new template of a reforged piece must not make all of them load that list again: such a piece always
-- comes with its own data.
create or replace function public.content_note_ins() returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  if exists (select 1 from n where to_jsonb(n.*) ->> 'base_id' is null) then insert into public.content_changes (name) values (tg_table_name); end if;
  return null;
end $$;
create or replace function public.content_note_upd() returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  -- Compared as JSON, so any column type works; a row rewritten with the same values does not count.
  if exists (select to_jsonb(n.*) from n where to_jsonb(n.*) ->> 'base_id' is null except select to_jsonb(o.*) from o) then
    insert into public.content_changes (name) values (tg_table_name);
  end if;
  return null;
end $$;
-- Reforged templates are nobody's loot, no oddity of the Junk Dealer, no gear for a test hero, and their names are translated with the piece.
select pg_temp.patch('public.tr_content_rows()', $a$'Item: ' || id from public.item_templates$a$, $b$'Item: ' || id from public.item_templates where base_id is null$b$);
select pg_temp.patch('public.tr_content_rows()', $a$'Item flavor: ' || name from public.item_templates$a$, $b$'Item flavor: ' || name from public.item_templates where base_id is null$b$);
select pg_temp.patch('public.junk_refresh(text)', $a$where x.id like 'junk\_%' order$a$, $b$where x.base_id is null and x.id like 'junk\_%' order$b$);
select pg_temp.patch('public.junk_refresh(text)', 'where x.min_level <= 70 and', 'where x.base_id is null and x.min_level <= 70 and');
select pg_temp.patch('public.lab_setup_one(uuid, uuid, jsonb, integer, public.characters)', 'where t.slot = v_slot and t.min_level', 'where t.base_id is null and t.slot = v_slot and t.min_level');

-- ---------------------------------------------------------------------------------------------------------------
-- 2. What becomes of a piece, and what it costs
-- ---------------------------------------------------------------------------------------------------------------
/** The piece as it will be. Rolled and enchanted lines grow as far as their own rule says (attributes and armor with the level, most percentages not at
    all). Runes stay as they are, temper and heart are counted anew for the new tier. */
create or replace function public.reforge_piece(i public.inventory, nt public.item_templates, p_keep boolean default true) returns public.inventory language plpgsql stable security definer set search_path to 'public' as $$
declare ot public.item_templates; b jsonb := '{}'::jsonb; en jsonb := '{}'::jsonb; tb jsonb; hb jsonb; k text; v numeric; f numeric; own numeric; e numeric; e2 numeric; l1 int; l2 int; whole boolean;
begin
  select * into ot from public.item_templates where id = i.item_id;
  l1 := greatest(1, ot.min_level); l2 := greatest(1, nt.min_level);
  tb := public.temper_line(i.temper, nt); hb := public.heart_line(i.heart, nt);
  for k, v in select key, value::numeric from jsonb_each_text(case when jsonb_typeof(i.bonus) = 'object' then i.bonus else '{}'::jsonb end) loop
    f := coalesce(public.ench_max(k, l2, 0) / nullif(public.ench_max(k, l1, 0), 0), 1);
    whole := k in ('atk', 'def', 'str', 'dex', 'agi', 'intellect', 'spirit', 'vit', 'resolve', 'mana');
    e := coalesce((i.ench ->> k)::numeric, 0);
    own := v - e - coalesce((i.rune_bonus ->> k)::numeric, 0) - coalesce((i.temper_bonus ->> k)::numeric, 0) - coalesce((i.heart_bonus ->> k)::numeric, 0);
    e2 := round(e * f, case when whole then 0 else 4 end);
    if e <> 0 then en := en || jsonb_build_object(k, e2); end if;
    own := case when abs(own) < 0.0005 then 0 else round(own * f, case when whole then 0 else 4 end) end;
    v := own + e2 + coalesce((i.rune_bonus ->> k)::numeric, 0);
    if abs(v) >= 0.00005 then b := b || jsonb_build_object(k, v); end if;
  end loop;
  for k, v in select key, value::numeric from jsonb_each_text(coalesce(tb, '{}'::jsonb)) union all select key, value::numeric from jsonb_each_text(coalesce(hb, '{}'::jsonb)) loop
    b := b || jsonb_build_object(k, round(coalesce((b ->> k)::numeric, 0) + v, 4));
  end loop;
  i.bonus := b; i.ench := coalesce(i.ench, '{}'::jsonb) || en;
  i.temper_bonus := nullif(tb, '{}'::jsonb); i.heart_bonus := nullif(hb, '{}'::jsonb);
  i.reforged := coalesce(i.reforged, i.item_id); i.item_id := nt.id;
  if not p_keep and i.upgrade > 0 then i.quality_mult := greatest(0.1, i.quality_mult - public.upgrade_step() * i.upgrade); i.upgrade := 0; end if;
  return i;
end $$;
/** What the smith would ask more for the same +N on the new tier. Without this, a cheap sword of level 1 would carry its +10 to level 90 for nothing. */
create or replace function public.reforge_smith(i public.inventory, ot public.item_templates, nt public.item_templates) returns bigint language plpgsql stable security definer set search_path to 'public' as $$
declare s numeric := 0; q numeric := i.quality_mult; u int := i.upgrade; x public.inventory := i;
begin
  if u < 1 then return 0; end if;
  if u > 60 then return 2000000000; end if;
  for k in 0 .. u - 1 loop
    x.upgrade := k; x.quality_mult := greatest(0.1, q - public.upgrade_step() * (u - k));
    s := s + greatest(0, public.upgrade_cost(x, nt) - public.upgrade_cost(x, ot));
  end loop;
  return least(2000000000, ceil(s))::bigint;
end $$;
/** One reforging, worked out: the pattern, the new template, the piece, the price. Raises the reason when it cannot be done. */
create or replace function public.reforge_plan(cid uuid, p_inv bigint, p_keep boolean default true) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare i public.inventory; x public.inventory; t public.item_templates; nt public.item_templates; r public.recipes; nid text;
begin
  select * into i from public.inventory where id = p_inv and character_id = cid;
  if i.id is null then raise exception 'That item is not in your bag' using detail = public.err_ev('e_that_item_not_in', '[]'::jsonb); end if;
  select * into t from public.item_templates where id = i.item_id;
  if public.level_tier(greatest(1, t.min_level)) >= 18 then raise exception '% is of the last tier already', t.name using detail = public.err_ev('e_reforge_top', jsonb_build_array(t.name)); end if;
  r := public.reforge_recipe(t);
  if r.id is null then raise exception 'No workshop can reforge %', t.name using detail = public.err_ev('e_reforge_none', jsonb_build_array(t.name)); end if;
  nid := case when exists (select 1 from public.recipes q where q.out_kind = 'item' and q.out_id = t.id and q.kind in ('weapon', 'armor', 'jewelry')) then r.out_id
              else public.reforged_template(t.id, public.reforge_level(t.min_level)) end;
  select * into nt from public.item_templates where id = nid;
  x := public.reforge_piece(i, nt, p_keep);
  return jsonb_build_object('recipe', r.id, 'inputs', (select jsonb_object_agg(key, value::int * 2) from jsonb_each_text(r.inputs)), 'gold', r.gold * 2,
    'smith', case when p_keep then public.reforge_smith(i, t, nt) else 0 end, 'prof', r.prof, 'need', coalesce(r.prof_level, 0), 'have', public.prof_level(cid, r.prof),
    'tier', public.level_tier(nt.min_level), 'station', r.station, 'item', to_jsonb(nt), 'name', public.inv_name(x, nt), 'piece', to_jsonb(x));
end $$;
revoke all on function public.reforge_recipe(public.item_templates), public.reforge_level(integer), public.reforge_grow(numeric, numeric, numeric), public.reforged_template(text, integer),
  public.reforge_piece(public.inventory, public.item_templates, boolean), public.reforge_smith(public.inventory, public.item_templates, public.item_templates),
  public.reforge_plan(uuid, bigint, boolean) from public, anon, authenticated;

/** What reforging this piece would give and cost, for the bench. */
create or replace function public.reforge_look(p_inv bigint, p_keep boolean default true) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_character(); j jsonb;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  j := public.reforge_plan(c.id, p_inv, p_keep);
  -- only what a player may see: a hidden curse stays hidden
  return j || jsonb_build_object('piece', (select jsonb_object_agg(k, j -> 'piece' -> k) from unnest(array['bonus', 'temper_bonus', 'heart_bonus', 'upgrade', 'quality_mult']) k));
end $$;
/** Reforges a piece of the bag. Weapons, shields and armor at any of the three gear workshops, jewelry at the Jewelry Workshop. It never fails. */
create or replace function public.reforge_item(p_inv bigint, p_station text, p_keep boolean default true) returns text language plpgsql security definer set search_path to 'public' as $$
declare c public.characters; i public.inventory; x public.inventory; t public.item_templates; r public.recipes; j jsonb; fee bigint; smith bigint; have bigint; k text; v int; was text; shop public.home_shop_grades; pn text;
begin
  if p_station is null or p_station not in ('melee', 'ranged', 'arcane', 'jewelry') then
    raise exception 'No workshop has a pattern for that' using detail = public.err_ev('e_no_workshop_has_pattern', '[]'::jsonb);
  end if;
  c := public.craft_require(p_station);
  perform public.city_gate_check(c.id);
  if exists (select 1 from public.battles where character_id = c.id and status = 'active') then
    raise exception 'Finish your fight first' using detail = public.err_ev('e_finish_fight_first', '[]'::jsonb);
  end if;
  select * into i from public.inventory where id = p_inv and character_id = c.id for update;
  if i.id is null then raise exception 'That item is not in your bag' using detail = public.err_ev('e_that_item_not_in', '[]'::jsonb); end if;
  select * into t from public.item_templates where id = i.item_id;
  was := public.inv_name(i, t);
  if i.equipped then raise exception 'Take % off first', t.name using detail = public.err_ev('e_reforge_worn', jsonb_build_array(t.name)); end if;
  if (t.slot in ('necklace', 'ring', 'artifact')) <> (p_station = 'jewelry') then
    raise exception 'No workshop has a pattern for that' using detail = public.err_ev('e_no_workshop_has_pattern', '[]'::jsonb);
  end if;
  j := public.reforge_plan(c.id, p_inv, p_keep);
  x := jsonb_populate_record(null::public.inventory, j -> 'piece');
  select * into r from public.recipes where id = j ->> 'recipe';
  if (j ->> 'have')::int < (j ->> 'need')::int then
    select name into pn from public.proficiencies where id = r.prof;
    raise exception 'To reforge % you need % % (you have %)', t.name, pn, j ->> 'need', j ->> 'have' using detail = public.err_ev('e_reforge_skill', jsonb_build_array(t.name, pn, (j ->> 'need')::int, (j ->> 'have')::int));
  end if;
  fee := (j ->> 'gold')::bigint; smith := (j ->> 'smith')::bigint;
  select * into shop from public.home_shop_grades where grade = public.own_shop_grade(c.id, p_station);
  if shop.grade is not null then
    if (j -> 'item' ->> 'min_level')::int > shop.max_level then
      raise exception 'Your workshop is not good enough for this pattern yet' using detail = public.err_ev('e_shop_grade', '[]'::jsonb);
    end if;
    fee := ceil(fee * public.shop_pct(c.id, p_station))::bigint;
  end if;
  for k, v in select key, value::int from jsonb_each_text(j -> 'inputs') loop
    select coalesce(sum(qty), 0) into have from public.character_resources where character_id = c.id and resource_id = k;
    if have < v then
      raise exception 'You need % × % (you have %)', v, (select name from public.resources where id = k), have using detail = public.err_ev('e_need_have', jsonb_build_array(v, (select name from public.resources where id = k), have));
    end if;
  end loop;
  if c.gold < fee + smith then raise exception 'The workshop asks % gold for the work. You have %', fee + smith, c.gold using detail = public.err_ev('e_workshop_asks_gold_for', jsonb_build_array(fee + smith, c.gold)); end if;
  for k, v in select key, value::int from jsonb_each_text(j -> 'inputs') loop perform public.res_take(c.id, k, v); end loop;
  update public.characters set gold = gold - fee - smith where id = c.id;
  perform public.shop_earn(c.id, p_station, fee);
  perform public.city_tax(c.id, fee, 'craft_tax');
  update public.inventory set item_id = x.item_id, bonus = x.bonus, ench = x.ench, temper_bonus = x.temper_bonus, heart_bonus = x.heart_bonus, reforged = x.reforged,
         upgrade = x.upgrade, quality_mult = x.quality_mult where id = i.id;
  perform public.prof_gain(c.id, r.prof, 6 * r.tier);   -- twice what making one teaches
  perform public.write_log(c.id, 'loot', format('You reforge %s. It is %s now, of tier %s.', was, j ->> 'name', j ->> 'tier'));
  return j ->> 'name';
end $$;
revoke all on function public.reforge_look(bigint, boolean), public.reforge_item(bigint, text, boolean) from public, anon;
grant execute on function public.reforge_look(bigint, boolean), public.reforge_item(bigint, text, boolean) to authenticated;
insert into public.play_rules (fn, kind) values ('reforge_item', 'act'), ('reforge_look', 'read') on conflict (fn) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- 3. What others see and pay
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch(f, $a$'heart', i.heart, 'heart_bonus', i.heart_bonus,$a$, $b$'reforged', (select o.name from public.item_templates o where o.id = i.reforged), 'heart', i.heart, 'heart_bonus', i.heart_bonus,$b$)
  from unnest(array['public.get_my_state_core()', 'public.admin_hero(uuid)', 'public.auction_entry(public.auction_listings)', 'public.trade_item_json(public.inventory)']::regprocedure[]) f;
-- The hero's own bag never said how far the smith has taken a piece (only the name did); the bench asks for it, and item cards show it.
select pg_temp.patch('public.get_my_state_core()', $a$'reforged', (select o.name$a$, $b$'upgrade', i.upgrade, 'reforged', (select o.name$b$);
-- The Junk Dealer pays for a reforged piece what he paid before: otherwise every rare find would be a machine that turns materials into gold.
do $$ begin
  if not exists (select 1 from pg_proc where pronamespace = 'public'::regnamespace and proname = 'junk_pay_plain') then
    execute replace(pg_get_functiondef('public.junk_pay(public.inventory, public.item_templates)'::regprocedure), 'FUNCTION public.junk_pay(', 'FUNCTION public.junk_pay_plain(');
  end if;
end $$;
create or replace function public.junk_pay(i public.inventory, t public.item_templates) returns integer language sql stable as $$
  select case when i.reforged is null then public.junk_pay_plain(i, t)
              else public.junk_pay_plain(i, coalesce((select o from public.item_templates o where o.id = i.reforged), t)) end
$$;
revoke all on function public.junk_pay_plain(public.inventory, public.item_templates) from public, anon, authenticated;
-- The orders of the town take a reforged piece last.
select pg_temp.patch('public.town_order_pick(public.town_orders)', 'or i.heart is not null)', 'or i.heart is not null or i.reforged is not null)');
-- ---- Ukrainian (written by scripts/l10n0286/gen.mjs) ----
-- Interface, patch notes and journal lines (36)
with t(k, uk, src) as (values
  ('Reforge', 'Перекування', 'Reforge'),
  ('Reforging takes a piece one tier up. It never fails, and everything on the piece stays: rarity, quality, bonuses, enchantments, runes, temper and heart.', 'Перекування піднімає річ на один ранг. Воно завжди вдається, і все на речі лишається: рідкість, якість, бонуси, зачарування, руни, гарт і серце.', 'Reforging takes a piece one tier up. It never fails, and everything on the piece stays: rarity, quality, bonuses, enchantments, runes, temper and heart.'),
  ('Everything that could be reforged here is worn. Take a piece off first.', 'Усе, що тут можна перекувати, зараз на вас. Спершу зніміть річ.', 'Everything that could be reforged here is worn. Take a piece off first.'),
  ('There is nothing in your bag that could be reforged here.', 'У вашій сумці немає нічого, що можна було б тут перекувати.', 'There is nothing in your bag that could be reforged here.'),
  ('What you wear is not listed. Take a piece off to reforge it.', 'Того, що на вас, у списку немає. Зніміть річ, щоб перекувати її.', 'What you wear is not listed. Take a piece off to reforge it.'),
  ('Looking at the piece…', 'Оглядаємо річ…', 'Looking at the piece…'),
  ('Before and after', 'До і після', 'Before and after'),
  ('After', 'Після', 'After'),
  ('Item level', 'Рівень предмета', 'Item level'),
  ('Stays as it is:', 'Лишається як є:', 'Stays as it is:'),
  ('You can''t wear it yet: it asks for {0}.', 'Ви ще не зможете це носити: потрібно {0}.', 'You can''t wear it yet: it asks for {0}.'),
  ('Keep the +{0} of the smith', 'Зберегти +{0} від коваля', 'Keep the +{0} of the smith'),
  (': {0} gold of the price', ': {0} золота з ціни', ': {0} gold of the price'),
  ('Reforge it', 'Перекувати', 'Reforge it'),
  ('Reforged: {0}.', 'Перековано: {0}.', 'Reforged: {0}.'),
  ('reforged', 'перековано', 'reforged'),
  ('reforged from {0}', 'перековано з «{0}»', 'reforged from {0}'),
  ('⚒ Reforging: a piece you love grows with you', '⚒ Перекування: улюблена річ росте разом із вами', '⚒ Reforging: a piece you love grows with you'),
  ('Reforging takes a piece <strong>one tier up</strong>. It never fails, and you can do it again and again, up to the last tier. You find it in the <strong>Reforge</strong> tab: weapons, shields and armor at the Melee, Ranged and Arcane Workshop, rings, necklaces and artifacts at the Jewelry Workshop.', 'Перекування піднімає річ <strong>на один ранг</strong>. Воно завжди вдається, і робити це можна знову й знову, аж до останнього рангу. Шукайте вкладку <strong>«Перекування»</strong>: зброя, щити й броня в майстернях зброї ближнього бою, дальнього бою й чародійства, персні, намиста й артефакти в ювелірній майстерні.', 'Reforging takes a piece <strong>one tier up</strong>. It never fails, and you can do it again and again, up to the last tier. You find it in the <strong>Reforge</strong> tab: weapons, shields and armor at the Melee, Ranged and Arcane Workshop, rings, necklaces and artifacts at the Jewelry Workshop.'),
  ('<strong>What stays:</strong> rarity, quality, bonuses, enchantments, runes, the temper, the heart, the name of the maker and the +N of the smith. Attributes and armor on it grow with the new level, most percentages stay as they are. A temper and a heart grow with the tier, as always.', '<strong>Що лишається:</strong> рідкість, якість, бонуси, зачарування, руни, гарт, серце, ім''я майстра і +N від коваля. Характеристики й броня на речі ростуть із новим рівнем, більшість відсотків не змінюється. Гарт і серце ростуть із рангом, як завжди.', '<strong>What stays:</strong> rarity, quality, bonuses, enchantments, runes, the temper, the heart, the name of the maker and the +N of the smith. Attributes and armor on it grow with the new level, most percentages stay as they are. A temper and a heart grow with the tier, as always.'),
  ('<strong>What it becomes:</strong> a piece made after a pattern becomes the next pattern, so an Iron Sword turns into a Silver Sword. A piece with a name of its own keeps the name and becomes as strong as a piece of the new level.', '<strong>Чим вона стає:</strong> річ, зроблена за кресленням, стає річчю за наступним кресленням: залізний меч перетворюється на срібний. Річ із власною назвою зберігає назву й стає такою сильною, як річ нового рівня.', '<strong>What it becomes:</strong> a piece made after a pattern becomes the next pattern, so an Iron Sword turns into a Silver Sword. A piece with a name of its own keeps the name and becomes as strong as a piece of the new level.'),
  ('<strong>Price:</strong> twice the materials and twice the gold of the pattern it goes by, of the new tier. If the smith has improved the piece, you also pay what the same +N would cost more on the new tier. You can leave the +N behind and save that gold.', '<strong>Ціна:</strong> удвічі більше матеріалів і вдвічі більше золота, ніж за відповідним кресленням нового рангу. Якщо коваль уже покращив річ, ви також доплачуєте різницю: на новому ранзі такий самий +N коштує дорожче. Від +N можна відмовитися й заощадити це золото.', '<strong>Price:</strong> twice the materials and twice the gold of the pattern it goes by, of the new tier. If the smith has improved the piece, you also pay what the same +N would cost more on the new tier. You can leave the +N behind and save that gold.'),
  ('<strong>Skill:</strong> the same trade and level as for making a piece of the new tier. It teaches twice as much as making one.', '<strong>Навичка:</strong> те саме ремесло й той самий рівень, що й для виготовлення речі нового рангу. Досвіду дає вдвічі більше, ніж виготовлення.', '<strong>Skill:</strong> the same trade and level as for making a piece of the new tier. It teaches twice as much as making one.'),
  ('<strong>To wear it</strong> you need the level and the attributes of the new tier. The table shows this before you pay. A worn piece has to come off first.', '<strong>Щоб носити її</strong>, потрібні рівень і характеристики нового рангу. Таблиця покаже це до оплати. Річ, яка на вас, спершу треба зняти.', '<strong>To wear it</strong> you need the level and the attributes of the new tier. The table shows this before you pay. A worn piece has to come off first.'),
  ('<strong>Selling:</strong> the Junk Dealer pays for a reforged piece what he paid before. Other players decide for themselves.', '<strong>Продаж:</strong> Лахмітник платить за перековану річ стільки ж, скільки й раніше. Інші гравці вирішують самі.', '<strong>Selling:</strong> the Junk Dealer pays for a reforged piece what he paid before. Other players decide for themselves.'),
  ('Tools, belts, backpacks and mounts cannot be reforged. In your own workshop there is no fee for the work, but it takes a workshop good enough for the new tier.', 'Інструменти, пояси, рюкзаки й їздових тварин перекувати не можна. У власній майстерні за роботу не платять, але вона має бути достатньо доброю для нового рангу.', 'Tools, belts, backpacks and mounts cannot be reforged. In your own workshop there is no fee for the work, but it takes a workshop good enough for the new tier.'),
  ('Reforging', 'Перекування', 'Reforging'),
  ('Reforging: take a piece you love one tier up. It keeps its rarity, quality, bonuses, enchantments, runes, temper, heart and the +N of the smith. It never fails, and you can do it again up to the last tier.', 'Перекування: підніміть улюблену річ на один ранг. Вона зберігає рідкість, якість, бонуси, зачарування, руни, гарт, серце і +N від коваля. Це завжди вдається, і повторювати можна аж до останнього рангу.', 'Reforging: take a piece you love one tier up. It keeps its rarity, quality, bonuses, enchantments, runes, temper, heart and the +N of the smith. It never fails, and you can do it again up to the last tier.'),
  ('A piece made after a pattern becomes the next pattern: an Iron Sword turns into a Silver Sword. A piece with a name of its own keeps its name and becomes as strong as a piece of the new level.', 'Річ, зроблена за кресленням, стає річчю за наступним кресленням: залізний меч перетворюється на срібний. Річ із власною назвою зберігає її й стає такою сильною, як річ нового рівня.', 'A piece made after a pattern becomes the next pattern: an Iron Sword turns into a Silver Sword. A piece with a name of its own keeps its name and becomes as strong as a piece of the new level.'),
  ('You find it in the new Reforge tab. Weapons, shields and armor go to the Melee, Ranged or Arcane Workshop, rings, necklaces and artifacts to the Jewelry Workshop.', 'Шукайте нову вкладку «Перекування». Зброю, щити й броню несіть до майстерень зброї ближнього бою, дальнього бою чи чародійства, персні, намиста й артефакти до ювелірної майстерні.', 'You find it in the new Reforge tab. Weapons, shields and armor go to the Melee, Ranged or Arcane Workshop, rings, necklaces and artifacts to the Jewelry Workshop.'),
  ('It costs twice the materials and twice the gold of making a piece of the new tier, and asks for the same skill. For a piece the smith has improved you also pay what the +N would cost more, or you leave the +N behind.', 'Це коштує вдвічі більше матеріалів і вдвічі більше золота, ніж виготовити річ нового рангу, і потребує тієї самої навички. За річ, яку покращив коваль, ви також доплачуєте різницю в ціні +N або відмовляєтеся від нього.', 'It costs twice the materials and twice the gold of making a piece of the new tier, and asks for the same skill. For a piece the smith has improved you also pay what the +N would cost more, or you leave the +N behind.'),
  ('The page shows every number before and after, what stays as it is, and whether you can wear the new piece.', 'Сторінка показує кожне число до і після, що лишається як є і чи зможете ви носити нову річ.', 'The page shows every number before and after, what stays as it is, and whether you can wear the new piece.'),
  ('The Junk Dealer pays for a reforged piece what he paid before. It is made to be worn, not to be sold to him.', 'Лахмітник платить за перековану річ стільки ж, скільки й раніше. Її роблять, щоб носити, а не щоб продавати йому.', 'The Junk Dealer pays for a reforged piece what he paid before. It is made to be worn, not to be sold to him.'),
  ('Comparing two pieces now shows every bonus, also Dexterity, Spirit, Resolve, resistances, tempers and hearts. Before, some lines were missing.', 'Порівняння двох речей тепер показує кожен бонус, також вправність, дух, рішучість, опори, гарт і серце. Раніше деяких рядків бракувало.', 'Comparing two pieces now shows every bonus, also Dexterity, Spirit, Resolve, resistances, tempers and hearts. Before, some lines were missing.'),
  ('Item cards in your bag now show how far the smith has improved a piece.', 'Картки речей у вашій сумці тепер показують, наскільки коваль покращив річ.', 'Item cards in your bag now show how far the smith has improved a piece.'),
  ('You reforge {0}. It is {1} now, of tier {2}.', 'Ви перекували «{0}». Тепер це «{1}», ранг {2}.', 'You reforge {0}. It is {1} now, of tier {2}.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.37.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (4)
with t(k, uk, src) as (values
  ('e_reforge_none', 'Жодна майстерня не може перекувати «{0}»', 'No workshop can reforge {0}'),
  ('e_reforge_skill', 'Щоб перекувати «{0}», треба {1} {2} (у вас {3})', 'To reforge {0} you need {1} {2} (you have {3})'),
  ('e_reforge_top', '«{0}»: це вже останній ранг', '{0} is of the last tier already'),
  ('e_reforge_worn', 'Спершу зніміть «{0}»', 'Take {0} off first')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.37.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
