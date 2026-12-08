-- v0.2.3 fix: a hero with huge admin-made item bonuses (10,000 Vitality, +10,000% max HP)
-- could not be loaded ("integer out of range"), in the game or in the admin panel.
-- The HP regen formula multiplied the seconds since the last HP change by max HP,
-- which went past the largest Postgres int. Now:
--   1. HP regen never counts more than the 120 s it takes to fill up, so it cannot overflow.
--   2. Admin-made item bonuses have limits (flat stats 1,000; attack speed 2; percents 100%).
--   3. Items that already break those limits are brought down to them.

-- ---------------------------------------------------------------------------
-- 1. HP regen (empty to full in 120 s) without overflow
-- ---------------------------------------------------------------------------

create or replace function public.current_hp(cid uuid) returns int
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; m int;
begin
  select * into c from public.characters where id = cid;
  select max_hp into m from public.char_stats(cid);
  return least(m, c.hp + floor(least(120, greatest(0, extract(epoch from now() - c.hp_updated_at)))
                                * m::numeric / 120)::int);
end $$;

create or replace function public.hp_at(cid uuid, t timestamptz) returns int
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; m int;
begin
  select * into c from public.characters where id = cid;
  select max_hp into m from public.char_stats(cid);
  return least(m, c.hp + floor(least(120, greatest(0, extract(epoch from t - c.hp_updated_at)))
                                * m::numeric / 120)::int);
end $$;

-- ---------------------------------------------------------------------------
-- 2. Limits on item bonuses set by hand (rolled bonuses are far below them)
-- ---------------------------------------------------------------------------

-- Largest allowed size of one bonus on one item. Percent bonuses are stored as fractions (1 = 100%).
create or replace function public.bonus_limit(k text) returns numeric
language sql immutable as $$
  select case when k in ('str','agi','intellect','vit','atk','def') then 1000
              when k = 'speed' then 2
              else 1 end::numeric
$$;

create or replace function public.bonus_limit_text(k text) returns text
language sql immutable as $$
  select case when k in ('str','agi','intellect','vit','atk','def') then '1000'
              when k = 'speed' then '2'
              else '100%' end
$$;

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
    if p_rarity is not null and p_rarity not in ('common','uncommon','rare','epic') then raise exception 'Unknown rarity'; end if;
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

-- ---------------------------------------------------------------------------
-- 3. Bring existing items down to the limits
-- ---------------------------------------------------------------------------

update public.inventory i
   set bonus = (select jsonb_object_agg(e.key,
                  case when jsonb_typeof(e.value) = 'number'
                       then to_jsonb(greatest(-public.bonus_limit(e.key),
                                              least(public.bonus_limit(e.key), e.value::text::numeric)))
                       else e.value end)
                  from jsonb_each(i.bonus) e)
 where exists (select 1 from jsonb_each(i.bonus) e
                where jsonb_typeof(e.value) = 'number'
                  and abs(e.value::text::numeric) > public.bonus_limit(e.key));

revoke execute on function public.current_hp(uuid), public.hp_at(uuid, timestamptz),
                           public.bonus_limit(text), public.bonus_limit_text(text) from public, anon, authenticated;
