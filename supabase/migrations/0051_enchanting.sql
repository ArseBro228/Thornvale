-- v0.7.4: Enchanting (stage 8 of the second update). At any Workshop (Hearthmoor or a guild city), Tilda's
-- enchanting table:
-- * Random enchant: cheap. Rolls new enchantment lines on a piece of gear, stats chosen at random.
-- * Targeted enchant: dearer (more essence, cut gems, gold). You choose the stats, and the rolls are higher.
-- * Disenchant: break gear you don't need into essence.
-- * Progression: the Enchanting proficiency raises every roll (+1% per level), adds a second line at 25 and a
--   third at 60, and opens targeted enchanting at 10.
-- Enchantments live in inventory.ench and are added into inventory.bonus, so every stat sum and item card already
-- counts and shows them. A new enchant replaces the old one. Numbers are guesses to tune.

alter table public.inventory add column if not exists ench jsonb not null default '{}';
alter table public.inventory add column if not exists ench_count int not null default 0;

create or replace function public.ench_slots() returns text[] language sql immutable as $$
  select array['weapon', 'shield', 'chest', 'head', 'legs', 'feet', 'hands', 'shoulders', 'ring', 'necklace', 'artifact', 'belt']
$$;
create or replace function public.ench_lines(p int) returns int language sql immutable as $$
  select 1 + (p >= 25)::int + (p >= 60)::int
$$;
create or replace function public.ench_target_level() returns int language sql immutable as $$ select 10 $$;

-- Stats an item can take.
create or replace function public.ench_pool(p_slot text) returns text[] language sql immutable as $$
  select array['str', 'agi', 'intellect', 'vit', 'hp_pct', 'crit', 'dodge', 'speed', 'double', 'lifesteal',
               'res_fire', 'res_frost', 'res_lightning', 'res_poison', 'res_shadow', 'res_arcane']
    || case when p_slot = 'weapon' then array['atk'] else array['def'] end
$$;

-- The best roll of a stat on an item of this level, at this Enchanting level.
create or replace function public.ench_max(p_stat text, p_lvl int, p_prof int) returns numeric language sql immutable as $$
  select (case
      when p_stat in ('atk', 'def') then 1 + p_lvl / 3.0
      when p_stat in ('str', 'agi', 'intellect', 'vit') then 1 + p_lvl / 4.0
      when p_stat = 'hp_pct' then 0.05
      when p_stat = 'crit' then 0.03
      when p_stat = 'dodge' then 0.02
      when p_stat = 'speed' then 0.10
      when p_stat = 'double' then 0.04
      when p_stat = 'lifesteal' then 0.03
      when p_stat like 'res\_%' then 0.03 + 0.0015 * p_lvl
      else 0 end) * (1 + least(100, p_prof) / 100.0)
$$;

create or replace function public.ench_roll(p_stat text, p_lvl int, p_prof int, p_lo numeric) returns numeric
language sql volatile as $$
  select case when p_stat in ('atk', 'def', 'str', 'agi', 'intellect', 'vit')
              then greatest(1, round(public.ench_max(p_stat, p_lvl, p_prof) * (p_lo + random()::numeric * (1 - p_lo))))
              else round(public.ench_max(p_stat, p_lvl, p_prof) * (p_lo + random()::numeric * (1 - p_lo)), 3) end
$$;

-- Costs for an item tier and number of lines.
create or replace function public.ench_cost(p_tier int, p_lines int, p_targeted boolean) returns jsonb language sql immutable as $$
  select case when p_targeted
    then jsonb_build_object('essence', 6 * p_lines, 'cutgem', p_lines, 'gold', 60 * p_tier * p_lines)
    else jsonb_build_object('essence', 2 * p_lines, 'cutgem', 0, 'gold', 15 * p_tier * p_lines) end
$$;

-- Swap an item's enchantment: take the old lines out of bonus, put the new ones in.
create or replace function public.ench_apply(p_inv bigint, p_new jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare i public.inventory; b jsonb; k text; v numeric;
begin
  select * into i from public.inventory where id = p_inv for update;
  b := case when jsonb_typeof(i.bonus) = 'object' then i.bonus else '{}'::jsonb end;
  for k, v in select key, value::numeric from jsonb_each_text(i.ench) loop
    if b ? k then
      if abs((b ->> k)::numeric - v) < 0.0005 then b := b - k;
      else b := b || jsonb_build_object(k, round((b ->> k)::numeric - v, 3)); end if;
    end if;
  end loop;
  for k, v in select key, value::numeric from jsonb_each_text(p_new) loop
    b := b || jsonb_build_object(k, round(coalesce((b ->> k)::numeric, 0) + v, 3));
  end loop;
  update public.inventory set bonus = b, ench = p_new, ench_count = ench_count + case when p_new = '{}'::jsonb then 0 else 1 end
   where id = p_inv;
end $$;

create or replace function public.ench_item(cid uuid, p_inv bigint) returns record
language plpgsql security definer set search_path = public as $$
declare r record;
begin
  select i.id, i.locked, i.equipped, t.slot, t.name, greatest(1, t.min_level) lvl, public.level_tier(greatest(1, t.min_level)) tier
    into r from public.inventory i join public.item_templates t on t.id = i.item_id
   where i.id = p_inv and i.character_id = cid;
  if r.id is null then raise exception 'That item is not in your bag'; end if;
  if not (r.slot = any(public.ench_slots())) then raise exception '% cannot be enchanted', r.name; end if;
  return r;
end $$;

create or replace function public.ench_pay(cid uuid, p_tier int, p_cost jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare g int := (p_cost ->> 'gold')::int;
begin
  if (select gold from public.characters where id = cid) < g then raise exception 'Tilda asks % gold for the work', g; end if;
  perform public.res_take(cid, 'essence_' || p_tier, (p_cost ->> 'essence')::int);
  if (p_cost ->> 'cutgem')::int > 0 then perform public.res_take(cid, 'cutgem_' || p_tier, (p_cost ->> 'cutgem')::int); end if;
  update public.characters set gold = gold - g where id = cid;
end $$;

-- Random enchant.
create or replace function public.enchant_random(p_inv bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters; r record; p int; n int; pool text[]; k text; e jsonb := '{}';
begin
  c := public.city_require('craft', 'tilda');
  select * into r from public.ench_item(c.id, p_inv) as x(id bigint, locked boolean, equipped boolean, slot text, name text, lvl int, tier int);
  p := public.prof_level(c.id, 'enchanting');
  n := public.ench_lines(p);
  perform public.ench_pay(c.id, r.tier, public.ench_cost(r.tier, n, false));
  pool := public.ench_pool(r.slot);
  while (select count(*) from jsonb_object_keys(e)) < n loop
    k := pool[1 + floor(random() * cardinality(pool))::int];
    continue when e ? k;
    e := e || jsonb_build_object(k, public.ench_roll(k, r.lvl, p, 0.5));
  end loop;
  perform public.ench_apply(r.id, e);
  perform public.prof_gain(c.id, 'enchanting', 8 * r.tier);
  perform public.write_log(c.id, 'info', format('Tilda enchants your %s.', r.name));
  return e;
end $$;

-- Targeted enchant: you pick the stats.
create or replace function public.enchant_targeted(p_inv bigint, p_stats text[]) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters; r record; p int; n int; k text; e jsonb := '{}';
begin
  c := public.city_require('craft', 'tilda');
  select * into r from public.ench_item(c.id, p_inv) as x(id bigint, locked boolean, equipped boolean, slot text, name text, lvl int, tier int);
  p := public.prof_level(c.id, 'enchanting');
  if p < public.ench_target_level() then
    raise exception 'Targeted enchanting needs Enchanting % (you have %)', public.ench_target_level(), p;
  end if;
  n := public.ench_lines(p);
  p_stats := array(select distinct s from unnest(coalesce(p_stats, '{}')) s);
  if cardinality(p_stats) = 0 then raise exception 'Pick at least one stat'; end if;
  if cardinality(p_stats) > n then raise exception 'You can set % stat% at your Enchanting level', n, case when n = 1 then '' else 's' end; end if;
  foreach k in array p_stats loop
    if not (k = any(public.ench_pool(r.slot))) then raise exception 'That stat cannot go on %', r.name; end if;
  end loop;
  perform public.ench_pay(c.id, r.tier, public.ench_cost(r.tier, cardinality(p_stats), true));
  foreach k in array p_stats loop
    e := e || jsonb_build_object(k, public.ench_roll(k, r.lvl, p, 0.75));
  end loop;
  perform public.ench_apply(r.id, e);
  perform public.prof_gain(c.id, 'enchanting', 15 * r.tier);
  perform public.write_log(c.id, 'info', format('Tilda enchants your %s as you asked.', r.name));
  return e;
end $$;

-- Disenchant: break an unworn, unlocked item into essence of its tier.
create or replace function public.disenchant(p_inv bigint) returns int
language plpgsql security definer set search_path = public as $$
declare c public.characters; i public.inventory; t public.item_templates; v_tier int; n int;
begin
  c := public.city_require('craft', 'tilda');
  select * into i from public.inventory where id = p_inv and character_id = c.id;
  if i.id is null then raise exception 'That item is not in your bag'; end if;
  select * into t from public.item_templates where id = i.item_id;
  if not (t.slot = any(public.ench_slots())) then raise exception '% holds no magic to draw out', t.name; end if;
  if i.equipped then raise exception 'Take it off first'; end if;
  if i.locked then raise exception 'It is locked'; end if;
  v_tier := public.level_tier(greatest(1, t.min_level));
  n := 1 + coalesce(array_position(array['trash', 'common', 'uncommon', 'rare', 'epic', 'legendary', 'mythical'],
                                   coalesce(i.rarity, t.rarity)) - 2, 0) + (select count(*) from jsonb_object_keys(i.ench))::int;
  n := greatest(1, n);
  if public.res_add(c.id, 'essence_' || v_tier, n) < n then raise exception 'Your Resource Bag is full'; end if;
  delete from public.inventory where id = i.id;
  perform public.prof_gain(c.id, 'enchanting', 4 * v_tier);
  perform public.write_log(c.id, 'info', format('You draw %s %s out of %s.', n, (select name from public.resources where id = 'essence_' || v_tier), t.name));
  return n;
end $$;

-- What the enchanting table needs to show.
create or replace function public.enchant_info() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.characters := public.my_character(); p int;
begin
  if c.id is null then return null; end if;
  p := public.prof_level(c.id, 'enchanting');
  return jsonb_build_object(
    'level', p, 'lines', public.ench_lines(p), 'target_level', public.ench_target_level(),
    'next_line', case when p < 25 then 25 when p < 60 then 60 end,
    'items', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', i.id, 'name', t.name, 'slot', t.slot, 'level', greatest(1, t.min_level), 'tier', public.level_tier(greatest(1, t.min_level)),
        'rarity', coalesce(i.rarity, t.rarity), 'equipped', i.equipped, 'locked', i.locked, 'ench', i.ench, 'ench_count', i.ench_count,
        'pool', public.ench_pool(t.slot),
        'max', (select jsonb_object_agg(s, round(public.ench_max(s, greatest(1, t.min_level), p), 3)) from unnest(public.ench_pool(t.slot)) s),
        'cost_random', public.ench_cost(public.level_tier(greatest(1, t.min_level)), public.ench_lines(p), false),
        'cost_target_line', public.ench_cost(public.level_tier(greatest(1, t.min_level)), 1, true),
        'disenchant', greatest(1, 1 + coalesce(array_position(array['trash', 'common', 'uncommon', 'rare', 'epic', 'legendary', 'mythical'],
                                   coalesce(i.rarity, t.rarity)) - 2, 0) + (select count(*) from jsonb_object_keys(i.ench))::int)
      ) order by i.equipped desc, t.min_level desc, t.name), '[]'::jsonb)
      from public.inventory i join public.item_templates t on t.id = i.item_id
     where i.character_id = c.id and t.slot = any(public.ench_slots())));
end $$;

revoke execute on function public.ench_apply(bigint, jsonb), public.ench_item(uuid, bigint), public.ench_pay(uuid, int, jsonb)
  from public, anon, authenticated;
grant execute on function public.enchant_random(bigint), public.enchant_targeted(bigint, text[]), public.disenchant(bigint),
  public.enchant_info() to authenticated;

select public.system_chat('Tilda now enchants gear at every Workshop: cheap random enchants, dearer targeted ones where you pick the stats, and disenchanting for essence.');
