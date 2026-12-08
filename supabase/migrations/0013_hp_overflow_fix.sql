-- v0.2.3 fix: a hero with huge admin-made test items (10,000 Vitality, +10,000% max HP)
-- could not be loaded ("integer out of range"), in the game or in the admin panel.
-- The HP regen formula multiplied the seconds since the last HP change by max HP,
-- which went past the largest Postgres int. Admin "cheat" items stay allowed (Arsen
-- wants them for testing), so instead the math is made overflow-safe:
--   1. HP regen never counts more than the 120 s it takes to fill up.
--   2. Hero stats are worked out in numeric and clamped to sizes that battle math can
--      take (attack and armor 100,000, max HP 1,000,000,000, magic power x100). That is
--      far past every monster, so cheat gear still one-shots everything.
--   3. Admin item bonuses only refuse absurd sizes (over 10,000,000 flat, 100,000%, or 1,000 speed).
-- Existing items are left as they are.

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
-- 2. Overflow-safe hero stats
-- ---------------------------------------------------------------------------

create or replace function public.char_stats(cid uuid)
returns table (str int, agi int, intellect int, vit int, atk int, def int,
               max_hp int, crit numeric, dodge numeric, speed numeric, double numeric,
               gear_lifesteal numeric)
language plpgsql stable security definer set search_path = public as $$
declare
  c public.characters;
  g record;
  primary_stat numeric; n_str numeric; n_agi numeric; n_int numeric; n_vit numeric;
  n_atk numeric; n_def numeric; n_hp numeric;
begin
  select * into c from public.characters where id = cid;
  -- Broken gear (durability 0) gives nothing.
  select coalesce(sum(round(t.atk * i.quality_mult) + coalesce((i.bonus->>'atk')::numeric, 0)), 0) atk,
         coalesce(sum(round(t.def * i.quality_mult) + coalesce((i.bonus->>'def')::numeric, 0)), 0) def,
         coalesce(sum(round(t.str * i.quality_mult) + coalesce((i.bonus->>'str')::numeric, 0)), 0) str,
         coalesce(sum(round(t.agi * i.quality_mult) + coalesce((i.bonus->>'agi')::numeric, 0)), 0) agi,
         coalesce(sum(round(t.intellect * i.quality_mult) + coalesce((i.bonus->>'intellect')::numeric, 0)), 0) intellect,
         coalesce(sum(round(t.vit * i.quality_mult) + coalesce((i.bonus->>'vit')::numeric, 0)), 0) vit,
         coalesce(sum(t.speed + coalesce((i.bonus->>'speed')::numeric, 0)), 0) speed,
         coalesce(sum(coalesce((i.bonus->>'hp_pct')::numeric, 0)), 0) hp_pct,
         coalesce(sum(coalesce((i.bonus->>'crit')::numeric, 0)), 0) crit,
         coalesce(sum(coalesce((i.bonus->>'dodge')::numeric, 0)), 0) dodge,
         coalesce(sum(coalesce((i.bonus->>'double')::numeric, 0)), 0) dbl,
         coalesce(sum(coalesce((i.bonus->>'lifesteal')::numeric, 0)), 0) lifesteal
    into g
    from public.inventory i join public.item_templates t on t.id = i.item_id
   where i.character_id = cid and i.equipped and coalesce(i.durability, 1) > 0;

  -- Worked out in numeric and clamped, so admin test gear of any size cannot overflow an int
  -- here or in battle math later (monsters have at most ~25k HP, so the caps never matter in play).
  n_str := least(10000000, c.str + g.str);  n_agi := least(10000000, c.agi + g.agi);
  n_int := least(10000000, c.intellect + g.intellect);  n_vit := least(10000000, c.vit + g.vit);
  str := n_str; agi := n_agi; intellect := n_int; vit := n_vit;
  primary_stat := case c.class when 'warden' then n_str when 'arcanist' then n_int else n_agi end;

  n_atk := g.atk + primary_stat * 2 + c.level
           + case c.class when 'arcanist' then trunc(n_int * 0.4) else 0 end;
  n_def := g.def + trunc(n_vit / 2) + case c.class when 'warden' then trunc(n_str / 3) else 0 end;
  n_hp  := 40 + n_vit * 8 + c.level * 5 + case c.class when 'warden' then 20 + c.level * 6 else 0 end;
  crit := 0.03 + least(1, agi * 0.005) + case c.class when 'ranger' then 0.05 else 0 end + least(1, g.crit);
  dodge := least(1, agi * 0.003) + least(1, g.dodge);

  atk    := greatest(0, least(100000,     round(n_atk * (1 + public.perk_bonus(cid, 'atk_pct')))));
  def    := greatest(0, least(100000,     round(n_def * (1 + public.perk_bonus(cid, 'def_pct')))));
  max_hp := greatest(1, least(1000000000, round(n_hp  * greatest(0, 1 + public.perk_bonus(cid, 'hp_pct') + g.hp_pct))));
  crit   := least(0.50, crit  + public.perk_bonus(cid, 'crit'));
  dodge  := least(0.35, dodge + public.perk_bonus(cid, 'dodge'));
  speed  := least(3.0, round(1 + least(10, agi * 0.02) + least(10, g.speed)
                       + least(0.50, public.perk_bonus(cid, 'double_strike')), 2));
  -- Chance that a basic attack lands twice: 2% + 0.25% per Agility + gear, max 35%.
  double := least(0.35, round(0.02 + least(1, agi * 0.0025) + least(1, g.dbl), 4));
  gear_lifesteal := least(1, g.lifesteal);
  return next;
end $$;

-- Magic power tops out at x100 (about 6,600 Intellect) so magic hits stay inside an int.
create or replace function public.magic_power(intellect int) returns numeric
language sql immutable as $$ select least(100, round(1 + intellect * 0.015, 3)) $$;

-- ---------------------------------------------------------------------------
-- 3. Admin item bonuses: anything up to absurd sizes
-- ---------------------------------------------------------------------------

-- Largest allowed size of one bonus on one item. Percent bonuses are stored as fractions (1 = 100%).
create or replace function public.bonus_limit(k text) returns numeric
language sql immutable as $$
  select case when k in ('str','agi','intellect','vit','atk','def') then 10000000 else 1000 end::numeric
$$;

create or replace function public.bonus_limit_text(k text) returns text
language sql immutable as $$
  select case when k in ('str','agi','intellect','vit','atk','def') then '10000000'
              when k = 'speed' then '1000'
              else '100000%' end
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

revoke execute on function public.current_hp(uuid), public.hp_at(uuid, timestamptz), public.char_stats(uuid),
                           public.bonus_limit(text), public.bonus_limit_text(text) from public, anon, authenticated;
