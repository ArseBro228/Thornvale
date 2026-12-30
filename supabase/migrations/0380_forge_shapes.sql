-- v0.44.5: the Free Forge makes a piece the way the anvil does: in any shape of its kind (with the shape's name, plus and
-- minus), with a temper (a second stone for jewelry, a handle for a tool, a lining for a belt or a bag) and with a heart.
-- The temper and the heart lie on each copy, as on a crafted piece. Nothing that was made changes.

-- A copy's lines after a change of its design. The design's own lines are swapped; a temper or a heart follows the design
-- if the copy still has what the design gave it, else it is the hero's own and stays; either is counted anew, for the
-- level the piece has now.
create or replace function public.forge_recopy(c jsonb, p_was jsonb, p_new jsonb, p_old jsonb, p_look jsonb, t public.item_templates)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  b jsonb; tm text; ht text; tl jsonb; hl jsonb;
begin
  b := public.forge_rebonus(c -> 'bonus', p_was, p_new);
  tm := case when c ->> 'temper' is not distinct from p_old ->> 'temper' then p_look ->> 'temper' else c ->> 'temper' end;
  ht := case when c ->> 'heart' is not distinct from p_old ->> 'heart' then p_look ->> 'heart' else c ->> 'heart' end;
  tl := coalesce(public.temper_line(tm, t), '{}'::jsonb);
  hl := coalesce(public.heart_line(ht, t), '{}'::jsonb);
  b := public.forge_rebonus(b, case when jsonb_typeof(c -> 'temper_bonus') = 'object' then c -> 'temper_bonus' else '{}'::jsonb end, tl);
  b := public.forge_rebonus(b, case when jsonb_typeof(c -> 'heart_bonus') = 'object' then c -> 'heart_bonus' else '{}'::jsonb end, hl);
  return jsonb_build_object('bonus', b, 'temper', tm, 'temper_bonus', nullif(tl, '{}'::jsonb), 'heart', ht, 'heart_bonus', nullif(hl, '{}'::jsonb));
end $$;

-- The forge may ask for a shape now.
drop function if exists public.admin_forge_defaults(text, text, integer, text, integer);

create or replace function public.admin_forge_defaults(p_base text, p_rarity text default null, p_level integer default null,
  p_quality text default 'normal', p_tool_tier integer default null,
  p_shape text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  base public.item_templates; t public.item_templates; s public.shapes; rar text; lvl int; qm numeric; m numeric; o jsonb; k text; nums jsonb := '{}'; fixed jsonb;
begin
  perform public.admin_check();
  select * into base from public.item_templates where id = p_base;
  if base.id is null or base.base_id is not null or not (base.slot = any(public.forge_slots())) then
    raise exception 'Choose a weapon, armor, jewel, belt, bag, horse or tool to build on' using detail = public.err_ev('e_forge_base', '[]'::jsonb);
  end if;
  rar := coalesce(p_rarity, base.rarity);
  if rar not in ('trash','common','uncommon','rare','epic','legendary','mythical') then
    raise exception 'Unknown rarity' using detail = public.err_ev('e_unknown_rarity', '[]'::jsonb);
  end if;
  qm := case coalesce(p_quality, 'normal') when 'crude' then 0.85 when 'normal' then 1 when 'fine' then 1.1 when 'superior' then 1.2 when 'masterwork' then 1.3 end;
  if qm is null then raise exception 'Unknown quality' using detail = public.err_ev('e_unknown_quality', '[]'::jsonb); end if;
  lvl := least(90, greatest(1, coalesce(p_level, base.min_level)));
  -- A tool's level is its tier, chosen by itself.
  t := case when base.slot = 'tool' then base else public.forge_at_level(base, lvl) end;
  if base.slot = 'tool' then t.tool_tier := least(18, greatest(1, coalesce(p_tool_tier, base.tool_tier, 1))); end if;
  -- In a shape of the workshops: its name, its plus and its minus, by the workshop's own sum.
  if coalesce(p_shape, '') <> '' then
    select * into s from public.shapes where id = p_shape;
    if s.id is null or s.family is distinct from public.shape_family(base) then
      raise exception 'There is no such shape for %', base.name using detail = public.err_ev('e_shape_none', jsonb_build_array(base.name));
    end if;
    -- A piece of its own that grew keeps its old level on paper: the word for the material and the plain shot go by the new one.
    if base.slot <> 'tool' and public.level_tier(greatest(1, t.min_level)) <> public.level_tier(lvl) then t.min_level := lvl; end if;
    t := public.shape_numbers(t, s);
  end if;
  -- The game never gives a quiver or a shot bag the worth of a rarity or a quality.
  m := case when base.slot = 'holder' then 1 else qm * public.rarity_stat_mult(rar, t.rarity) end;
  o := to_jsonb(t);
  foreach k in array array['atk','def','str','dex','agi','intellect','spirit','vit','resolve','capacity','res_capacity','belt_carry'] loop
    nums := nums || jsonb_build_object(k, round(coalesce((o ->> k)::numeric, 0) * m));
  end loop;
  foreach k in array array['spell_power','spikes'] loop
    nums := nums || jsonb_build_object(k, round(coalesce((o ->> k)::numeric, 0) * m, 4));
  end loop;
  foreach k in array array['speed','belt_uses','mount_speed','holds','perk','tool_tier','value','req_str','req_agi','req_int','req_dex','prof_level'] loop
    nums := nums || jsonb_build_object(k, coalesce((o ->> k)::numeric, 0));
  end loop;
  -- The lines of its shape grow as the base numbers do; on a tool only what the shape gives grows, with the quality.
  select coalesce(jsonb_object_agg(e.key, round(e.value::numeric * case when base.slot <> 'tool' then m when e.value::numeric > 0 then qm else 1 end, 4)), '{}'::jsonb)
    into fixed from jsonb_each_text(coalesce(t.mods, '{}'::jsonb)) e where e.key = any(public.forge_keys()) and e.value::numeric <> 0;
  return jsonb_build_object('name', t.name, 'rarity', rar, 'level', lvl, 'quality', coalesce(p_quality, 'normal'), 'nums', nums, 'fixed', fixed,
    'lines', public.forge_roll_lines(t, rar, lvl));
end $$;

create or replace function public.admin_forge_save(p_design jsonb, p_id bigint default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  who text; d public.forge_designs; base public.item_templates; t public.item_templates; was public.forge_designs;
  nm text; fl text; rar text; k text; v numeric; lines jsonb := '{}'; look jsonb; bound boolean; tid text; nid bigint;
  o jsonb; worn uuid[]; q text; old jsonb;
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
  look := jsonb_build_object('bound', bound);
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
    worn := array(select distinct i.character_id from public.inventory i where i.item_id = tid and i.equipped);
    perform public.heroes_lock(array(select distinct c.hero from public.forge_copies(tid) c where c.hero is not null));
    perform public.set_hp(x, public.current_hp(x)) from unnest(worn) x;
    select forge into old from public.item_templates where id = tid;

    update public.item_templates set (name, flavor, rarity, min_level, value, spell_power, speed, mount_speed, capacity, res_capacity,
        belt_uses, belt_carry, prof_level, atk, def, str, agi, intellect, vit, dex, spirit, resolve, req_str, req_agi, req_int, req_dex, tool_tier, holds, perk, mods, forge, spikes)
      = (t.name, t.flavor, t.rarity, t.min_level, t.value, t.spell_power, t.speed, t.mount_speed, t.capacity, t.res_capacity,
        t.belt_uses, t.belt_carry, t.prof_level, t.atk, t.def, t.str, t.agi, t.intellect, t.vit, t.dex, t.spirit, t.resolve, t.req_str, t.req_agi, t.req_int, t.req_dex, t.tool_tier, t.holds, t.perk, t.mods, t.forge, t.spikes)
     where id = tid;
    update public.forge_designs set bonus = lines, unbreakable = coalesce((p_design ->> 'unbreakable') <> 'false', true),
        max_copies = public.forge_num(p_design, 'max_copies', 1, 1000000, null), updated_at = now()
     where id = was.id returning * into d;

    -- The copies: in the bags, then the ones put away in a bank or a house. forge_recopy() gives each its new lines.
    update public.inventory i set
        (bonus, temper, temper_bonus, heart, heart_bonus) = (select x.n -> 'bonus', x.n ->> 'temper', nullif(x.n -> 'temper_bonus', 'null'::jsonb), x.n ->> 'heart', nullif(x.n -> 'heart_bonus', 'null'::jsonb)
          from (select public.forge_recopy(to_jsonb(i), was.bonus, d.bonus, old, look, t) n) x),
        rarity = t.rarity,
        quality = q,
        locked = i.locked or bound,
        durability = case when d.unbreakable then null
                          when i.max_durability is null and public.gear_kind(t.slot) in ('weapon', 'armor') then 60 else i.durability end,
        max_durability = case when d.unbreakable then null
                              when i.max_durability is null and public.gear_kind(t.slot) in ('weapon', 'armor') then 60 else i.max_durability end
     where i.item_id = tid;
    update public.bank_items b set item = b.item || public.forge_recopy(b.item, was.bonus, d.bonus, old, look, t) || jsonb_build_object('rarity', t.rarity, 'quality', q,
        'locked', coalesce((b.item ->> 'locked')::boolean, false) or bound) || case when d.unbreakable then jsonb_build_object('durability', null, 'max_durability', null) else '{}'::jsonb end
     where b.item ->> 'item_id' = tid;
    update public.home_items b set item = b.item || public.forge_recopy(b.item, was.bonus, d.bonus, old, look, t) || jsonb_build_object('rarity', t.rarity, 'quality', q,
        'locked', coalesce((b.item ->> 'locked')::boolean, false) or bound) || case when d.unbreakable then jsonb_build_object('durability', null, 'max_durability', null) else '{}'::jsonb end
     where b.item ->> 'item_id' = tid;
    update public.pending_goods b set item = b.item || public.forge_recopy(b.item, was.bonus, d.bonus, old, look, t) || jsonb_build_object('rarity', t.rarity, 'quality', q,
        'locked', coalesce((b.item ->> 'locked')::boolean, false) or bound) || case when d.unbreakable then jsonb_build_object('durability', null, 'max_durability', null) else '{}'::jsonb end
     where b.kind = 'item' and b.item ->> 'item_id' = tid;
  end if;

  perform public.admin_note_world(who, 'Free Forge', case when was.id is null then 'forge_new' else 'forge_edit' end, format('%s (%s %s)', t.name, t.rarity, t.slot));
  return public.forge_json(d);
end $$;

create or replace function public.admin_forge_give(p_design bigint, p_heroes uuid[] default null, p_group text default null, p_count integer default 1, p_note text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  who text; d public.forge_designs; t public.item_templates; ids uuid[]; n int; made bigint; word text; x uuid; was text; bound boolean; fresh bigint[];
begin
  who := public.admin_check();
  select * into d from public.forge_designs where id = p_design for update;
  if d.id is null then raise exception 'No such design' using detail = public.err_ev('e_forge_gone', '[]'::jsonb); end if;
  if d.retired then raise exception 'That design is put away: bring it back first' using detail = public.err_ev('e_forge_retired', '[]'::jsonb); end if;
  select * into t from public.item_templates where id = d.template_id;
  if p_count is null or p_count < 1 or p_count > 20 then raise exception 'Give 1 to 20 at a time' using detail = public.err_ev('e_give_1_20_at', '[]'::jsonb); end if;

  ids := case
    when p_group in ('all', 'online') then array(select c.id from public.characters c
        where not exists (select 1 from public.lab_bots b where b.character_id = c.id)
          and (p_group = 'all' or c.seen_at > now() - interval '5 minutes') order by c.id)
    else array(select c.id from public.characters c where c.id = any(p_heroes) order by c.id) end;
  n := cardinality(ids);
  if n = 0 then raise exception 'Choose at least one hero' using detail = public.err_ev('e_forge_no_hero', '[]'::jsonb); end if;
  if n * p_count > 2000 then raise exception 'That is more than % copies at once', 2000 using detail = public.err_ev('e_forge_too_many', jsonb_build_array(2000)); end if;
  if d.max_copies is not null then
    select coalesce(sum(g.qty), 0) into made from public.forge_gifts g where g.design_id = d.id;
    if made + n * p_count > d.max_copies then
      raise exception 'Only % copies of this design are left to make', greatest(0, d.max_copies - made)
        using detail = public.err_ev('e_forge_edition', jsonb_build_array(greatest(0, d.max_copies - made)));
    end if;
  end if;
  word := nullif(left(btrim(regexp_replace(coalesce(p_note, ''), '[[:cntrl:]<>]', ' ', 'g')), 200), '');
  bound := coalesce((t.forge ->> 'bound')::boolean, true);

  was := coalesce(current_setting('tv.restore', true), '');
  perform set_config('tv.restore', 'on', true);   -- exactly what was designed: no line is rolled on top (shields and spikes)
  with put as (
    insert into public.inventory (character_id, item_id, quality, rarity, bonus, locked)
    select h, t.id, coalesce(t.forge ->> 'quality', 'normal'), t.rarity, d.bonus, bound from unnest(ids) h cross join generate_series(1, p_count)
    returning id)
  select array_agg(put.id) into fresh from put;
  if t.forge ->> 'temper' is not null or t.forge ->> 'heart' is not null then
    update public.inventory set temper = t.forge ->> 'temper', heart = t.forge ->> 'heart' where id = any(fresh);
    perform public.temper_sync(f), public.heart_sync(f) from unnest(fresh) f;
  end if;
  perform set_config('tv.restore', was, true);
  if d.unbreakable then
    update public.inventory set durability = null, max_durability = null where item_id = t.id and character_id = any(ids) and max_durability is not null;
  end if;

  insert into public.forge_gifts (design_id, character_id, hero_name, qty, given_by, note)
  select d.id, c.id, c.name, p_count, who, word from public.characters c where c.id = any(ids);
  foreach x in array ids loop
    if word is null then
      perform public.write_log(x, 'loot', format('The keepers of Thornvale forged %s for you.', case when p_count > 1 then p_count || ' × ' || t.name else t.name end));
    else
      perform public.write_log(x, 'loot', format('The keepers of Thornvale forged %s for you: “%s”', case when p_count > 1 then p_count || ' × ' || t.name else t.name end, word));
    end if;
  end loop;
  perform public.admin_note_world(who, case when p_group = 'all' then format('everyone (%s)', n) when p_group = 'online' then format('everyone online (%s)', n)
      when n = 1 then (select name from public.characters where id = ids[1]) else format('%s heroes', n) end,
    'forge_give', format('%s × %s', p_count, t.name));
  return jsonb_build_object('heroes', n, 'copies', n * p_count, 'design', public.forge_json(d));
end $$;

revoke all on function public.forge_recopy(jsonb, jsonb, jsonb, jsonb, jsonb, public.item_templates),
  public.admin_forge_defaults(text, text, integer, text, integer, text) from public, anon, authenticated;
grant execute on function public.admin_forge_defaults(text, text, integer, text, integer, text) to authenticated;
-- ---- Ukrainian (written by npm run l10n -- 0380) ----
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

-- Interface, patch notes and journal lines (3)
with t(k, uk, src) as (values
  ('Look', 'Вигляд', 'Look'),
  ('The Keepers'' Anvil', 'Ковадло Хранителів', 'The Keepers'' Anvil'),
  ('Exclusive gear from the keepers can now come in any shape the workshops make, with a temper and a heart.', 'Ексклюзивне спорядження Хранителів тепер буває будь-якої форми, яку роблять у майстернях, із гартом і серцем.', 'Exclusive gear from the keepers can now come in any shape the workshops make, with a temper and a heart.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0380 migration'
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
