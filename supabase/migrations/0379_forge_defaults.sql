-- v0.44.4: the Free Forge starts from the item the game itself would make, and its numbers follow rarity, item level and
-- quality by the game's own rules: the base numbers come from the game's ladder of that kind of piece, rarity and quality
-- multiply them as they do for a drop, and the bonus lines are rolled from roll_item()'s own pool. A number typed by hand
-- stays. Also: a design may be built on a piece above item level 70 (saving one was refused). Nothing that was made changes.

-- The stem of a ladder's ids: shop_blunderbuss_7 and shop_blunderbuss_8 are one kind of piece at two levels.
create or replace function public.forge_stem(p_id text)
returns text language sql immutable as $$ select regexp_replace(p_id, '_[0-9]+$', '') $$;

-- The ladders of a piece's kind: the stems under which the game makes such a piece at ten levels or more.
create or replace function public.forge_ladders(base public.item_templates)
returns setof text language sql stable security definer set search_path = public as $$
  select public.forge_stem(t.id) from public.item_templates t
   where t.base_id is null and t.id not like '%~%' and t.slot = base.slot and t.wtype is not distinct from base.wtype
     and (base.armor_type is null or t.armor_type = base.armor_type) and t.ammo_kind is not distinct from base.ammo_kind
   group by 1 having count(distinct t.min_level) >= 10
$$;

-- The piece a ladder has for a level: its highest one that is not above the level, or its lowest.
create or replace function public.forge_rung(p_stem text, base public.item_templates, p_level integer)
returns public.item_templates language sql stable security definer set search_path = public as $$
  select t.* from public.item_templates t
   where public.forge_stem(t.id) = p_stem and t.base_id is null and t.id not like '%~%' and t.slot = base.slot
     and t.wtype is not distinct from base.wtype and (base.armor_type is null or t.armor_type = base.armor_type) and t.ammo_kind is not distinct from base.ammo_kind
   order by (t.min_level <= p_level) desc, case when t.min_level <= p_level then -t.min_level else t.min_level end, t.id
   limit 1
$$;

-- The piece at another item level, before rarity and quality. One that is a step of a ladder is answered with the ladder's
-- own piece of that level; any other grows as the plain ladder of its kind does. A kind with no ladder (horses) stays.
create or replace function public.forge_at_level(base public.item_templates, p_level integer)
returns public.item_templates language plpgsql stable security definer set search_path = public as $$
declare
  stem text; was public.item_templates; nxt public.item_templates; b jsonb; w jsonb; n jsonb; o jsonb; k text;
  attr constant text[] := array['str','dex','agi','intellect','spirit','vit','resolve'];
  main text; r_main numeric; r_attr numeric; r numeric; wa numeric := 0; na numeric := 0;
begin
  if public.level_tier(p_level) = public.level_tier(base.min_level) then return base; end if;
  if public.forge_stem(base.id) in (select public.forge_ladders(base)) then
    return public.forge_rung(public.forge_stem(base.id), base, p_level);
  end if;
  b := to_jsonb(base);
  -- Of several ladders: the plain one of this kind, else the one that gives the most of the same numbers.
  select s into stem from public.forge_ladders(base) s
   order by (s in (format('shop_%s_%s', coalesce(base.armor_type, 'medium'), base.slot), 'shop_' || coalesce(base.wtype, base.slot))) desc,
     (select count(*) from unnest(attr) a where (b ->> a)::numeric > 0 and (to_jsonb(public.forge_rung(s, base, base.min_level)) ->> a)::numeric > 0) desc, s
   limit 1;
  if stem is null then return base; end if;
  was := public.forge_rung(stem, base, base.min_level);
  nxt := public.forge_rung(stem, base, p_level);
  w := to_jsonb(was); n := to_jsonb(nxt); o := b;
  foreach k in array attr loop wa := wa + (w ->> k)::numeric; na := na + (n ->> k)::numeric; end loop;
  main := case when base.slot = 'weapon' then 'atk' when public.gear_kind(base.slot) = 'armor' or base.slot = 'shield' then 'def' end;
  r_main := case when main is not null and (w ->> main)::numeric > 0 and (n ->> main)::numeric > 0 then (n ->> main)::numeric / (w ->> main)::numeric
                 when wa > 0 and na > 0 then na / wa else 1 end;
  r_attr := case when wa > 0 and na > 0 then na / wa else r_main end;
  foreach k in array attr loop o := o || jsonb_build_object(k, round((b ->> k)::numeric * r_attr)); end loop;
  foreach k in array array['atk','def','capacity','res_capacity','belt_carry','holds','value','spell_power','spikes','req_str','req_agi','req_int','req_dex','prof_level'] loop
    if b ->> k is null then continue; end if;
    r := case when (w ->> k)::numeric > 0 and (n ->> k)::numeric > 0 then (n ->> k)::numeric / (w ->> k)::numeric else r_main end;
    r := (b ->> k)::numeric * r;
    if k = 'prof_level' then r := least(r, greatest(100, (b ->> k)::numeric)); end if;
    o := o || jsonb_build_object(k, case when k in ('spell_power', 'spikes') then round(r, 4) else round(r) end);
  end loop;
  return jsonb_populate_record(base, o);
end $$;

-- The bonus lines a piece of a rarity gets when the game makes it: roll_item()'s own pool, counts and sizes (a test compares
-- the two texts), without the Thornblessed luck.
create or replace function public.forge_roll_lines(t public.item_templates, p_rarity text, p_level integer)
returns jsonb language plpgsql set search_path = public as $$
declare
  rar text := p_rarity; lvl int := greatest(1, p_level); n int; vm numeric; pool text[]; k text; v numeric; b jsonb := '{}'; tries int := 0;
begin
  if t.slot in ('tome', 'camp', 'holder') then return b; end if;
  n := case rar when 'trash' then 0 when 'common' then (public.rnd() < 0.3)::int when 'uncommon' then 1
                when 'rare' then 1 + (public.rnd() < 0.5)::int when 'epic' then 2
                when 'legendary' then 3 else 4 end;
  vm := case rar when 'legendary' then 1.25 when 'mythical' then 1.5 else 1 end;
  pool := array['str','dex','agi','intellect','spirit','vit','resolve','hp_pct','crit','dodge','speed','double','lifesteal']
          || case public.gear_kind(t.slot) when 'weapon' then array['atk','atk','acc','pen','spen','crit_dmg','first_strike']
                                           when 'armor' then array['def','def','tenacity','regen','thorns','mana']
                                           when 'jewel' then array['acc','crit_dmg','mana','mregen','heal_pow','xp_pct','gold_pct','loot_pct']
                                           else '{}'::text[] end
          || public.minion_affixes(t) || public.minion_affixes(t);
  if t.slot = 'tool' then
    pool := public.work_pool(t.tool_kind); n := public.work_lines(rar); vm := public.work_line_mult(rar);
  elsif public.gear_kind(t.slot) = 'jewel' then
    pool := pool || array['wa_speed', 'wa_yield', 'wa_learn'];
  end if;
  if t.slot <> 'tool' and lvl >= 10 then pool := pool || public.ench_living(t.slot); end if;
  while (select count(*) from jsonb_object_keys(b)) < n and tries < 40 loop
    tries := tries + 1;
    k := pool[1 + floor(public.rnd() * array_length(pool, 1))::int];
    continue when b ? k;
    v := case k
      when 'atk' then 1 + floor(public.rnd() * (1 + lvl / 3.0))
      when 'def' then 1 + floor(public.rnd() * (1 + lvl / 3.0))
      when 'hp_pct' then (0.02 + public.rnd() * 0.03)
      when 'crit' then (0.01 + public.rnd() * 0.02)
      when 'dodge' then (0.01 + public.rnd() * 0.01)
      when 'speed' then (0.05 + public.rnd() * 0.05)
      when 'double' then (0.01 + public.rnd() * 0.03)
      when 'lifesteal' then (0.01 + public.rnd() * 0.02)
      when 'acc' then (0.01 + public.rnd() * 0.02)
      when 'pen' then (0.01 + public.rnd() * 0.02)
      when 'spen' then (0.01 + public.rnd() * 0.02)
      when 'tenacity' then (0.01 + public.rnd() * 0.03)
      when 'regen' then (0.001 + public.rnd() * 0.003)
      when 'mregen' then (0.002 + public.rnd() * 0.004)
      when 'heal_pow' then (0.02 + public.rnd() * 0.04)
      when 'crit_dmg' then (0.03 + public.rnd() * 0.05)
      when 'first_strike' then (0.04 + public.rnd() * 0.06)
      when 'thorns' then (0.01 + public.rnd() * 0.02)
      when 'xp_pct' then (0.01 + public.rnd() * 0.02)
      when 'gold_pct' then (0.01 + public.rnd() * 0.03)
      when 'loot_pct' then (0.01 + public.rnd() * 0.02)
      when 'summon_dmg' then (0.03 + public.rnd() * 0.06)
      when 'summon_hp' then (0.04 + public.rnd() * 0.08)
      when 'summon_def' then (0.05 + public.rnd() * 0.10)
      when 'summon_leech' then (0.01 + public.rnd() * 0.03)
      when 'summon_taunt' then (0.03 + public.rnd() * 0.05)
      when 'ally_dmg' then (0.02 + public.rnd() * 0.05)
      when 'ally_hp' then (0.03 + public.rnd() * 0.06)
      when 'mana' then 2 + floor(public.rnd() * (2 + lvl * 0.75))
      when 'w_speed' then public.work_roll(k, t.tool_tier) 
      when 'w_yield' then public.work_roll(k, t.tool_tier)
      when 'w_finesse' then public.work_roll(k, t.tool_tier)
      when 'w_steady' then public.work_roll(k, t.tool_tier)
      when 'w_thrift' then public.work_roll(k, t.tool_tier)
      when 'w_learn' then public.work_roll(k, t.tool_tier)
      when 'wa_speed' then public.work_roll('w_speed', public.level_tier(lvl)) * 0.4
      when 'wa_yield' then public.work_roll('w_yield', public.level_tier(lvl)) * 0.4
      when 'wa_learn' then public.work_roll('w_learn', public.level_tier(lvl)) * 0.4
      else 1 + floor(public.rnd() * (1 + lvl / 4.0)) end;
    if position(':' in k) > 0 then v := public.ench_max(k, lvl, 0) * (0.4 + public.rnd() * 0.5); end if;
    v := v * vm;
    v := case when k in ('atk','def','str','agi','intellect','vit','dex','spirit','resolve','mana') then round(v)
              when k = 'speed' then round(v, 2) else round(v, 4) end;
    b := b || jsonb_build_object(k, v);
  end loop;
  return b;
end $$;

-- What the game would make of a base at this rarity, item level and quality: its numbers, the lines of its shape and the
-- bonus lines its rarity rolls (new ones at every call).
create or replace function public.admin_forge_defaults(p_base text, p_rarity text default null, p_level integer default null,
  p_quality text default 'normal', p_tool_tier integer default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  base public.item_templates; t public.item_templates; rar text; lvl int; qm numeric; m numeric; o jsonb; k text; nums jsonb := '{}'; fixed jsonb;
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
  o jsonb; worn uuid[]; q text;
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

    update public.item_templates set (name, flavor, rarity, min_level, value, spell_power, speed, mount_speed, capacity, res_capacity,
        belt_uses, belt_carry, prof_level, atk, def, str, agi, intellect, vit, dex, spirit, resolve, req_str, req_agi, req_int, req_dex, tool_tier, holds, perk, mods, forge, spikes)
      = (t.name, t.flavor, t.rarity, t.min_level, t.value, t.spell_power, t.speed, t.mount_speed, t.capacity, t.res_capacity,
        t.belt_uses, t.belt_carry, t.prof_level, t.atk, t.def, t.str, t.agi, t.intellect, t.vit, t.dex, t.spirit, t.resolve, t.req_str, t.req_agi, t.req_int, t.req_dex, t.tool_tier, t.holds, t.perk, t.mods, t.forge, t.spikes)
     where id = tid;
    update public.forge_designs set bonus = lines, unbreakable = coalesce((p_design ->> 'unbreakable') <> 'false', true),
        max_copies = public.forge_num(p_design, 'max_copies', 1, 1000000, null), updated_at = now()
     where id = was.id returning * into d;

    -- The copies: in the bags, then the ones put away in a bank or a house.
    update public.inventory i set
        bonus = public.forge_rebonus(i.bonus, was.bonus, d.bonus),
        rarity = t.rarity,
        quality = q,
        locked = i.locked or bound,
        durability = case when d.unbreakable then null
                          when i.max_durability is null and public.gear_kind(t.slot) in ('weapon', 'armor') then 60 else i.durability end,
        max_durability = case when d.unbreakable then null
                              when i.max_durability is null and public.gear_kind(t.slot) in ('weapon', 'armor') then 60 else i.max_durability end
     where i.item_id = tid;
    update public.bank_items b set item = b.item || jsonb_build_object('bonus', public.forge_rebonus(b.item -> 'bonus', was.bonus, d.bonus), 'rarity', t.rarity, 'quality', q,
        'locked', coalesce((b.item ->> 'locked')::boolean, false) or bound) || case when d.unbreakable then jsonb_build_object('durability', null, 'max_durability', null) else '{}'::jsonb end
     where b.item ->> 'item_id' = tid;
    update public.home_items b set item = b.item || jsonb_build_object('bonus', public.forge_rebonus(b.item -> 'bonus', was.bonus, d.bonus), 'rarity', t.rarity, 'quality', q,
        'locked', coalesce((b.item ->> 'locked')::boolean, false) or bound) || case when d.unbreakable then jsonb_build_object('durability', null, 'max_durability', null) else '{}'::jsonb end
     where b.item ->> 'item_id' = tid;
    update public.pending_goods b set item = b.item || jsonb_build_object('bonus', public.forge_rebonus(b.item -> 'bonus', was.bonus, d.bonus), 'rarity', t.rarity, 'quality', q,
        'locked', coalesce((b.item ->> 'locked')::boolean, false) or bound) || case when d.unbreakable then jsonb_build_object('durability', null, 'max_durability', null) else '{}'::jsonb end
     where b.kind = 'item' and b.item ->> 'item_id' = tid;
  end if;

  perform public.admin_note_world(who, 'Free Forge', case when was.id is null then 'forge_new' else 'forge_edit' end, format('%s (%s %s)', t.name, t.rarity, t.slot));
  return public.forge_json(d);
end $$;

create or replace function public.admin_forge_give(p_design bigint, p_heroes uuid[] default null, p_group text default null, p_count integer default 1, p_note text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  who text; d public.forge_designs; t public.item_templates; ids uuid[]; n int; made bigint; word text; x uuid; was text; bound boolean;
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
  insert into public.inventory (character_id, item_id, quality, rarity, bonus, locked)
  select h, t.id, coalesce(t.forge ->> 'quality', 'normal'), t.rarity, d.bonus, bound from unnest(ids) h cross join generate_series(1, p_count);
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

revoke all on function public.forge_stem(text), public.forge_ladders(public.item_templates), public.forge_rung(text, public.item_templates, integer),
  public.forge_at_level(public.item_templates, integer), public.forge_roll_lines(public.item_templates, text, integer),
  public.admin_forge_defaults(text, text, integer, text, integer) from public, anon, authenticated;
grant execute on function public.admin_forge_defaults(text, text, integer, text, integer) to authenticated;
-- ---- Ukrainian (written by npm run l10n -- 0379) ----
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

-- Interface, patch notes and journal lines (9)
with t(k, uk, src) as (values
  ('Pick the piece it starts from. It starts as the game makes it, with its own numbers, and you can change all of it below.', 'Обери річ, з якої почати. Спершу вона така, якою її робить гра, зі своїми числами, і все це ти можеш змінити нижче.', 'Pick the piece it starts from. It starts as the game makes it, with its own numbers, and you can change all of it below.'),
  ('They follow rarity, item level and quality, as in the game. A number you type stays; empty its field to take it back.', 'Вони залежать від рідкості, рівня предмета та якості, як у грі. Вписане тобою число залишається; щоб повернути ігрове, очисти поле.', 'They follow rarity, item level and quality, as in the game. A number you type stays; empty its field to take it back.'),
  ('The game gives no storage a bonus for its rarity or quality.', 'Гра не дає сховищу боєприпасів надбавки за рідкість чи якість.', 'The game gives no storage a bonus for its rarity or quality.'),
  ('Use the game''s numbers', 'Повернути числа гри', 'Use the game''s numbers'),
  ('Roll the lines again', 'Випадкові рядки заново', 'Roll the lines again'),
  ('Quality', 'Якість', 'Quality'),
  ('Spikes', 'Шипи', 'Spikes'),
  ('The Keepers'' True Measure', 'Точна міра Хранителів', 'The Keepers'' True Measure'),
  ('Exclusive gear from the keepers now follows the game''s own rules: its numbers, requirements and bonus lines grow with its rarity, item level and quality.', 'Ексклюзивне спорядження Хранителів тепер будується за правилами самої гри: його числа, вимоги та додаткові рядки ростуть разом із рідкістю, рівнем предмета та якістю.', 'Exclusive gear from the keepers now follows the game''s own rules: its numbers, requirements and bonus lines grow with its rarity, item level and quality.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0379 migration'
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
