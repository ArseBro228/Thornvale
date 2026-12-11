-- 0104 (v0.15.6): named gear brought onto the current curves (Arsen's ask: rework existing items and
-- their stats to fit the new balance and the current state of the game). Re-runnable; the data part
-- runs once (flag v0156_named_items).
--
-- What was wrong: the plain shop and workshop sets were rebuilt in v0.14.1 on clean curves, but the
-- 142 named pieces that drop from monsters, bosses and quests still carried numbers from before the
-- rebalance. A rare boss breastplate at level 17 had 24 armor where the plain shop plate of level 15
-- has 33; robes carried Strength, light armor carried Intellect, rings carried five attributes at
-- once, and prices followed three different old formulas.
--
-- The rule now (every number here is a first guess, to be tuned):
-- * Main stat (attack, armor, spell damage) = the plain curve of the same kind at the item's level
--   x (1 + 6% per rarity step: common 1.06, uncommon 1.12, rare 1.18, epic 1.24, legendary 1.30).
--   The curve runs on in a straight line past level 30, where the plain sets end.
-- * Attributes: a budget that grows with level and rarity, spent only on attributes that suit the
--   piece (heavy: Strength, Vitality, Resolve; medium: Strength, Dexterity, Vitality, Resolve; light:
--   Dexterity, Agility, Vitality; robes: Intellect, Spirit, Resolve, Vitality; weapons: what the
--   weapon strikes with), at most three per piece. What a piece already had, and may keep, weighs
--   in, so each keeps its character.
-- * Requirements = the plain curve of the same kind at that level.
-- * Sale value = one formula by level, +15% per rarity step.
-- Not touched: the plain sets, crafted jewelry, belts, backpacks, arrows, tools, horses and the
-- oddities the Junk Dealer brings (they are odd on purpose).

create table if not exists public.migration_flags (id text primary key, done_at timestamptz not null default now());

-- Plain-set value of one column at a level: straight lines between the set's tiers, and on past the last.
create or replace function public.plain_curve(p_slot text, p_type text, p_level int, p_col text) returns numeric
language plpgsql stable security definer set search_path = public as $$
declare lo record; hi record; a record; b record;
begin
  -- the tier at or below, and the tier above
  select t.min_level lv, avg((to_jsonb(t) ->> p_col)::numeric) v into lo
    from public.item_templates t
   where t.slot = p_slot and coalesce(t.wtype, t.armor_type, '') = coalesce(p_type, '') and t.rarity = 'trash'
     and exists (select 1 from public.shop_stock s where s.item_id = t.id) and t.min_level <= p_level
   group by 1 order by 1 desc limit 1;
  select t.min_level lv, avg((to_jsonb(t) ->> p_col)::numeric) v into hi
    from public.item_templates t
   where t.slot = p_slot and coalesce(t.wtype, t.armor_type, '') = coalesce(p_type, '') and t.rarity = 'trash'
     and exists (select 1 from public.shop_stock s where s.item_id = t.id) and t.min_level > p_level
   group by 1 order by 1 limit 1;
  if lo.lv is null and hi.lv is null then return null; end if;
  if lo.lv is null then return hi.v; end if;
  if hi.lv is not null then return lo.v + (hi.v - lo.v) * (p_level - lo.lv) / (hi.lv - lo.lv); end if;
  if lo.lv = p_level then return lo.v; end if;
  -- past the last tier: carry the last slope on
  select t.min_level lv, avg((to_jsonb(t) ->> p_col)::numeric) v into a
    from public.item_templates t
   where t.slot = p_slot and coalesce(t.wtype, t.armor_type, '') = coalesce(p_type, '') and t.rarity = 'trash'
     and exists (select 1 from public.shop_stock s where s.item_id = t.id) and t.min_level < lo.lv
   group by 1 order by 1 desc limit 1;
  if a.lv is null then return lo.v; end if;
  return lo.v + (lo.v - a.v) * (p_level - lo.lv) / (lo.lv - a.lv);
end $$;
revoke all on function public.plain_curve(text, text, int, text) from public, anon, authenticated;

do $$
declare
  t public.item_templates; n int; mult numeric; typ text; kind text; scale_ text;
  allowed text[]; dflt jsonb; w jsonb; k text; v numeric; tot numeric; budget int; main numeric;
  alloc jsonb; given int; keys text[]; base_v numeric; plain_attr numeric; dsum numeric; esum numeric;
  attrs constant text[] := array['str','dex','agi','intellect','spirit','vit','resolve'];
  rq_s int; rq_d int; rq_a int; rq_i int; n_atk int; n_def int; n_spw numeric; best text; rest numeric;
begin
  if exists (select 1 from public.migration_flags where id = 'v0156_named_items') then return; end if;
  for t in
    select it.* from public.item_templates it
     where it.slot in ('weapon','shield','head','shoulders','chest','hands','legs','feet','ring','necklace','artifact')
       and (exists (select 1 from public.zone_loot z where z.item_id = it.id)
         or exists (select 1 from public.monster_loot m where m.item_id = it.id)
         or exists (select 1 from public.quests q where q.reward_item = it.id))
       and not exists (select 1 from public.shop_stock s where s.item_id = it.id)
       and not exists (select 1 from public.recipes r where r.out_kind = 'item' and r.out_id = it.id)
     order by it.id
  loop
    n := greatest(0, public.rarity_rank(t.rarity) - public.rarity_rank('trash'));
    mult := 1 + 0.06 * n;
    kind := public.gear_kind(t.slot);
    typ := coalesce(t.wtype, t.armor_type, '');
    n_atk := t.atk; n_def := t.def; n_spw := t.spell_power;
    rq_s := t.req_str; rq_d := t.req_dex; rq_a := t.req_agi; rq_i := t.req_int;

    if kind = 'weapon' then
      select wt.scale into scale_ from public.weapon_types wt where wt.id = t.wtype;
      scale_ := coalesce(scale_, 'str');
      allowed := case scale_ when 'dex' then array['dex','agi','vit'] when 'int' then array['intellect','spirit','resolve']
                             else array['str','vit','resolve'] end;
      dflt := case scale_ when 'dex' then '{"dex":3,"agi":1}'::jsonb when 'int' then '{"intellect":3,"spirit":1}'::jsonb
                          else '{"str":3,"vit":1}'::jsonb end;
      main := public.plain_curve('weapon', typ, t.min_level, 'atk');
      if main is not null and main > 0 then n_atk := round(main * mult); end if;
      main := public.plain_curve('weapon', typ, t.min_level, 'spell_power');
      if main is not null and main > 0 then n_spw := round(main * (1 + 0.05 * n), 3); end if;
      budget := round(n + t.min_level / 6.0 * (1 + 0.1 * n));
      base_v := 0.9 * t.min_level ^ 2 + 3 * t.min_level + 3;
    elsif kind = 'armor' then
      allowed := case when t.slot = 'shield' then array['str','vit','resolve']
                      else case t.armor_type when 'heavy' then array['str','vit','resolve']
                                             when 'medium' then array['str','dex','vit','resolve']
                                             when 'light' then array['dex','agi','vit']
                                             when 'robe' then array['intellect','spirit','resolve','vit']
                                             else attrs end end;
      dflt := case when t.slot = 'shield' then '{"vit":2,"resolve":2,"str":1}'::jsonb
                   else case t.armor_type when 'heavy' then '{"str":2,"vit":2,"resolve":1}'::jsonb
                                          when 'medium' then '{"str":1,"dex":1,"vit":2}'::jsonb
                                          when 'light' then '{"dex":2,"agi":2,"vit":1}'::jsonb
                                          when 'robe' then '{"intellect":2,"spirit":2,"resolve":1}'::jsonb
                                          else '{"vit":1}'::jsonb end end;
      -- Pieces with no armor type (crowns, odd gloves) are trinkets: they keep their armor value.
      if typ <> '' or t.slot = 'shield' then
        main := public.plain_curve(t.slot, typ, t.min_level, 'def');
        if main is not null and main > 0 then n_def := round(main * mult); end if;
      end if;
      plain_attr := coalesce((select sum(public.plain_curve(t.slot, typ, t.min_level, a)) from unnest(attrs) a), 0);
      budget := round(plain_attr * (1 + 0.1 * n) + n);
      if typ = '' and t.slot <> 'shield' then
        -- a trinket worn as armor: attributes only, on two thirds of a ring's budget, and its own mix
        budget := round((3 + 0.3 * t.min_level) * (1 + 0.1 * n) * 0.67);
        kind := 'jewel';
      end if;
      base_v := (0.9 * t.min_level ^ 2 + 3 * t.min_level + 3) * case when t.slot in ('chest','shield') then 1 else 0.4 end;
    else
      allowed := attrs;
      dflt := '{"vit":1}'::jsonb;
      budget := round((3 + 0.3 * t.min_level) * (1 + 0.1 * n));
      base_v := 0.8 * t.min_level ^ 2 + 9 * t.min_level + 10;
    end if;

    if public.gear_kind(t.slot) in ('weapon', 'armor') and typ <> '' then
      rq_s := coalesce(round(public.plain_curve(t.slot, typ, t.min_level, 'req_str')), rq_s);
      rq_d := coalesce(round(public.plain_curve(t.slot, typ, t.min_level, 'req_dex')), rq_d);
      rq_a := coalesce(round(public.plain_curve(t.slot, typ, t.min_level, 'req_agi')), rq_a);
      rq_i := coalesce(round(public.plain_curve(t.slot, typ, t.min_level, 'req_int')), rq_i);
    end if;

    -- Weights: what the piece has and may keep, plus the kind's usual mix at the same total weight
    -- (so a piece that had nothing suitable gets the usual mix, and one that had gets half of each).
    w := '{}'::jsonb; esum := 0;
    foreach k in array allowed loop
      v := greatest(0, (to_jsonb(t) ->> k)::numeric);
      if v > 0 then w := w || jsonb_build_object(k, v); esum := esum + v; end if;
    end loop;
    if kind <> 'jewel' then
      select sum(value::numeric) into dsum from jsonb_each_text(dflt);
      for k, v in select key, value::numeric from jsonb_each_text(dflt) loop
        w := w || jsonb_build_object(k, coalesce((w ->> k)::numeric, 0) + v * (case when esum > 0 then esum / dsum else 1 end));
      end loop;
    elsif esum = 0 then
      w := dflt;
    end if;
    -- The three heaviest.
    select array_agg(key order by value::numeric desc, key) into keys
      from (select key, value from jsonb_each_text(w) order by value::numeric desc, key limit 3) s;
    select sum((w ->> x)::numeric) into tot from unnest(keys) x;
    -- A negative attribute is a drawback the piece keeps; the budget is what it gives.
    budget := greatest(budget, case when cardinality(keys) > 0 then 1 else 0 end);
    alloc := '{}'::jsonb; given := 0;
    foreach k in array keys loop
      alloc := alloc || jsonb_build_object(k, floor(budget * (w ->> k)::numeric / tot));
      given := given + floor(budget * (w ->> k)::numeric / tot)::int;
    end loop;
    -- Hand out what rounding left, heaviest first.
    while given < budget loop
      foreach k in array keys loop
        exit when given >= budget;
        alloc := alloc || jsonb_build_object(k, (alloc ->> k)::int + 1);
        given := given + 1;
      end loop;
    end loop;

    update public.item_templates it set
        atk = n_atk, def = n_def, spell_power = n_spw,
        str       = case when alloc ? 'str'       then (alloc ->> 'str')::int       else least(0, it.str) end,
        dex       = case when alloc ? 'dex'       then (alloc ->> 'dex')::int       else least(0, it.dex) end,
        agi       = case when alloc ? 'agi'       then (alloc ->> 'agi')::int       else least(0, it.agi) end,
        intellect = case when alloc ? 'intellect' then (alloc ->> 'intellect')::int else least(0, it.intellect) end,
        spirit    = case when alloc ? 'spirit'    then (alloc ->> 'spirit')::int    else least(0, it.spirit) end,
        vit       = case when alloc ? 'vit'       then (alloc ->> 'vit')::int       else least(0, it.vit) end,
        resolve   = case when alloc ? 'resolve'   then (alloc ->> 'resolve')::int   else least(0, it.resolve) end,
        req_str = rq_s, req_dex = rq_d, req_agi = rq_a, req_int = rq_i,
        value = greatest(1, round(base_v * (1 + 0.15 * n)))::int
     where it.id = t.id;
  end loop;
  insert into public.migration_flags (id) values ('v0156_named_items');
end $$;

-- Stat sheets are cached per transaction only, so nothing else needs refreshing.
