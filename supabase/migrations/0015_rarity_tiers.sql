-- v0.2.5: rarity tiers Trash, Common, Uncommon, Rare, Epic, Legendary, Mythical.
--
-- Templates keep their base rarity. When an item drops, its rarity is rolled from that base:
--   * Trash (x0.75 stats, no bonus attributes): 12% of common drops, 5% of uncommon drops.
--   * One tier up: 6% to reach Uncommon/Rare/Epic, 2% to reach Legendary, 10% Legendary -> Mythical.
--     Steps chain, so an Epic boss drop is Legendary 2% and Mythical 0.2% of the time.
--   * Each tier above the template's base adds +10% to its base stats (baked into quality_mult,
--     so char_stats and the client already pick it up).
--   * Bonus attributes: trash 0, common 30% chance of 1, uncommon 1, rare 1-2, epic 2,
--     legendary 3 (x1.25 strength), mythical 4 (x1.5 strength).
--   * Thornblessed stays a separate blessing (✦) on top of rarity, and lifts the item one tier.
--   * Legendary and Mythical drops are announced in chat.

-- ---------------------------------------------------------------------------
-- 1. Allowed values
-- ---------------------------------------------------------------------------
do $$
declare r record;
begin
  for r in select conrelid::regclass::text tbl, conname from pg_constraint
            where contype = 'c' and conrelid in ('public.item_templates'::regclass, 'public.inventory'::regclass)
              and pg_get_constraintdef(oid) like '%rarity%'
  loop
    execute format('alter table %s drop constraint %I', r.tbl, r.conname);
  end loop;
end $$;

alter table public.item_templates add constraint item_templates_rarity_check
  check (rarity in ('trash','common','uncommon','rare','epic','legendary','mythical'));
alter table public.inventory add constraint inventory_rarity_check
  check (rarity in ('trash','common','uncommon','rare','epic','legendary','mythical'));

-- ---------------------------------------------------------------------------
-- 2. Helpers
-- ---------------------------------------------------------------------------
create or replace function public.rarity_rank(r text) returns int
language sql immutable as $$
  select case r when 'trash' then 0 when 'common' then 1 when 'uncommon' then 2 when 'rare' then 3
                when 'epic' then 4 when 'legendary' then 5 when 'mythical' then 6 else 1 end
$$;

create or replace function public.rarity_next(r text) returns text
language sql immutable as $$
  select case r when 'trash' then 'common' when 'common' then 'uncommon' when 'uncommon' then 'rare'
                when 'rare' then 'epic' when 'epic' then 'legendary' else 'mythical' end
$$;

-- Base stat multiplier for an item rolled at rarity `rolled` from a template of rarity `base`.
create or replace function public.rarity_stat_mult(rolled text, base text) returns numeric
language sql immutable as $$
  select case when rolled = 'trash' then 0.75
              else 1 + 0.1 * greatest(0, public.rarity_rank(rolled) - public.rarity_rank(base)) end::numeric
$$;

-- What an item instance sells for. Stats from rarity are already in quality_mult;
-- on top of that each tier above the base sells for x1.5, and trash for half.
create or replace function public.inv_value(i public.inventory, t public.item_templates) returns int
language sql immutable as $$
  select greatest(1, round(t.value * i.quality_mult
           * (1 + 0.25 * (select count(*) from jsonb_object_keys(i.bonus)))
           * case when i.rarity = 'trash' then 0.5
                  when i.rarity is null then 1
                  else power(1.5, greatest(0, public.rarity_rank(i.rarity) - public.rarity_rank(t.rarity))) end
           * case when i.enchanted then 3 else 1 end))::int
$$;

-- Items that already rolled above their base rarity get the new stat bonus too.
update public.inventory i
   set quality_mult = i.quality_mult * public.rarity_stat_mult(i.rarity, t.rarity)
  from public.item_templates t
 where t.id = i.item_id and i.rarity is not null
   and public.rarity_rank(i.rarity) > public.rarity_rank(t.rarity);

-- ---------------------------------------------------------------------------
-- 3. Rolling drops
-- ---------------------------------------------------------------------------
create or replace function public.roll_item(cid uuid, p_item text) returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare
  t public.item_templates; r numeric; q text; qm numeric; rar text; n int; ench boolean;
  b jsonb := '{}'; k text; lvl int; pool text[]; v numeric; vm numeric; dur int; id_ bigint;
  c public.characters; tries int := 0; step numeric;
begin
  select * into t from public.item_templates where id = p_item;
  lvl := greatest(1, t.min_level);
  r := random();
  if t.slot = 'tome' then  -- tomes are plain
    insert into public.inventory (character_id, item_id) values (cid, t.id) returning id into id_;
    return id_;
  end if;
  q := case when r < 0.15 then 'crude' when r < 0.65 then 'normal' when r < 0.90 then 'fine'
            when r < 0.99 then 'superior' else 'masterwork' end;
  ench := random() < 0.002;
  if ench and q in ('crude','normal','fine') then q := 'superior'; end if;
  qm := case q when 'crude' then 0.85 when 'normal' then 1 when 'fine' then 1.1 when 'superior' then 1.2 else 1.3 end;

  -- Rarity: chain upward steps; common/uncommon items that did not rise may come out as trash.
  rar := t.rarity;
  loop
    exit when rar = 'mythical';
    step := case public.rarity_next(rar) when 'legendary' then 0.02 when 'mythical' then 0.10 else 0.06 end;
    exit when random() >= step;
    rar := public.rarity_next(rar);
  end loop;
  if rar = t.rarity and random() < (case t.rarity when 'common' then 0.12 when 'uncommon' then 0.05 else 0 end) then
    rar := 'trash';
  end if;
  if ench then rar := public.rarity_next(case when rar = 'trash' then 'common' else rar end); end if;
  qm := qm * public.rarity_stat_mult(rar, t.rarity);

  n := case rar when 'trash' then 0 when 'common' then (random() < 0.3)::int when 'uncommon' then 1
                when 'rare' then 1 + (random() < 0.5)::int when 'epic' then 2
                when 'legendary' then 3 else 4 end;
  vm := case rar when 'legendary' then 1.25 when 'mythical' then 1.5 else 1 end;
  if ench then n := n + 1; end if;

  pool := array['str','agi','intellect','vit','hp_pct','crit','dodge','speed','double','lifesteal']
          || case t.slot when 'weapon' then array['atk','atk'] when 'armor' then array['def','def'] else '{}'::text[] end;
  while (select count(*) from jsonb_object_keys(b)) < n and tries < 40 loop
    tries := tries + 1;
    k := pool[1 + floor(random() * array_length(pool, 1))::int];
    continue when b ? k;
    v := case k
      when 'atk' then 1 + floor(random() * (1 + lvl / 3.0))
      when 'def' then 1 + floor(random() * (1 + lvl / 3.0))
      when 'hp_pct' then (0.02 + random() * 0.03)
      when 'crit' then (0.01 + random() * 0.02)
      when 'dodge' then (0.01 + random() * 0.01)
      when 'speed' then (0.05 + random() * 0.05)
      when 'double' then (0.01 + random() * 0.03)
      when 'lifesteal' then (0.01 + random() * 0.02)
      else 1 + floor(random() * (1 + lvl / 4.0)) end;
    v := v * vm;
    if ench and (select count(*) from jsonb_object_keys(b)) = n - 1 then v := v * 2; end if;
    v := case when k in ('atk','def','str','agi','intellect','vit') then round(v)
              when k = 'speed' then round(v, 2) else round(v, 3) end;
    b := b || jsonb_build_object(k, v);
  end loop;

  if t.slot in ('weapon','armor') then
    dur := round((40 + random() * 40) * case q when 'crude' then 0.7 when 'normal' then 1 when 'fine' then 1.1
                                               when 'superior' then 1.2 else 1.3 end);
  end if;
  insert into public.inventory (character_id, item_id, quality, quality_mult, rarity, bonus, durability,
                                max_durability, enchanted)
  values (cid, t.id, q, qm, rar, b, dur, dur, ench)
  returning id into id_;
  if ench or rar in ('legendary','mythical') then
    select * into c from public.characters where id = cid;
    perform public.system_chat(case
      when ench then format('%s found a Thornblessed %s %s! The thorns themselves bless it.', c.name, rar, t.name)
      when rar = 'mythical' then format('%s found a MYTHICAL %s! The valley falls silent.', c.name, t.name)
      else format('%s found a legendary %s!', c.name, t.name) end);
  end if;
  return id_;
end $$;

-- ---------------------------------------------------------------------------
-- 4. Admin gifts accept the new tiers (bonuses stay uncapped up to bonus_limit)
-- ---------------------------------------------------------------------------
create or replace function public.admin_give_item(
  p_char uuid, p_item text, p_count int default 1, p_random boolean default true,
  p_quality text default 'normal', p_rarity text default null, p_enchanted boolean default false,
  p_bonus jsonb default '{}'
) returns int
language plpgsql security definer set search_path = public as $$
declare
  who text; c public.characters; t public.item_templates; qm numeric; dur int; k text; b jsonb := '{}';
  allowed text[] := array['str','agi','intellect','vit','atk','def','hp_pct','crit','dodge','speed','double','lifesteal'];
  first_name text;
begin
  who := public.admin_check();
  c := public.admin_target(p_char);
  select * into t from public.item_templates where id = p_item;
  if t.id is null then raise exception 'No such item'; end if;
  if p_count is null or p_count < 1 or p_count > 20 then raise exception 'Give 1 to 20 at a time'; end if;

  if not p_random then
    if p_quality not in ('crude','normal','fine','superior','masterwork') then raise exception 'Unknown quality'; end if;
    if p_rarity is not null and p_rarity not in ('trash','common','uncommon','rare','epic','legendary','mythical') then
      raise exception 'Unknown rarity';
    end if;
    for k in select jsonb_object_keys(coalesce(p_bonus, '{}')) loop
      if not (k = any(allowed)) then raise exception 'Unknown bonus %', k; end if;
      if jsonb_typeof(p_bonus->k) <> 'number' then raise exception 'Bonus % must be a number', k; end if;
      if abs((p_bonus->>k)::numeric) > public.bonus_limit(k) then
        raise exception 'Bonus % must be between -% and %', k,
          public.bonus_limit_text(k), public.bonus_limit_text(k);
      end if;
      b := b || jsonb_build_object(k, (p_bonus->>k)::numeric);
    end loop;
    qm := case p_quality when 'crude' then 0.85 when 'normal' then 1 when 'fine' then 1.1
                         when 'superior' then 1.2 else 1.3 end;
    if t.slot in ('weapon','armor') then dur := round(60 * qm); end if;
    qm := qm * public.rarity_stat_mult(coalesce(p_rarity, t.rarity), t.rarity);
  end if;

  for n in 1 .. p_count loop
    if p_random then
      perform public.roll_item(c.id, t.id);
    else
      insert into public.inventory (character_id, item_id, quality, quality_mult, rarity, bonus,
                                    durability, max_durability, enchanted)
      values (c.id, t.id, p_quality, qm, coalesce(p_rarity, t.rarity), b, dur, dur, coalesce(p_enchanted, false));
    end if;
  end loop;

  select public.inv_name(i, t) into first_name from public.inventory i
   where i.character_id = c.id order by i.id desc limit 1;
  perform public.write_log(c.id, 'loot', format('The keepers of Thornvale gave you %s%s.',
                                                case when p_count > 1 then p_count || ' x ' else '' end,
                                                case when p_random then t.name else first_name end));
  perform public.admin_note(who, c, 'item', format('%s x %s (%s)', p_count,
    case when p_random then t.name else first_name end,
    case when p_random then 'random roll'
         else concat_ws(', ', coalesce(p_rarity, t.rarity), nullif(b::text, '{}')) end));
  return p_count;
end $$;

revoke execute on function public.rarity_rank(text), public.rarity_next(text), public.rarity_stat_mult(text, text),
                           public.inv_value(public.inventory, public.item_templates),
                           public.roll_item(uuid, text) from public, anon, authenticated;
