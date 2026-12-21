-- v0.31.9: Cooking, step 1 of the cooking and camps plan.
-- 1. Dish quality. The pot still decides which dish it is; every pot cooked also rolls a quality (Plain, Good, Fine,
--    Masterwork = x1.0 / 1.15 / 1.3 / 1.5 strength) from Cooking skill against the dish tier, the Chef's pot's
--    Finesse (tool_work, from the tool work-stats update, when it exists) and the place: a city Kitchen adds to the
--    roll and burns 25% less. Each quality of a dish is its own row in dishes (base_id -> the Plain row, sig + '#q<n>'),
--    so the Larder, work orders and granary deliveries keep working unchanged.
-- 2. Food with a job. Meals keep their fight bonuses, 1.5x stronger (Restoring 4x). Drinks get a new list for work and
--    travel: gloom resistance, crafting speed, fewer ambushes, gathering yield, travel speed, profession XP, healing
--    outside fights and extra finds while gathering.
-- 3. Cooking takes a little time: 6 s + 2 s per tier a pot (Chef's pot Speed shortens it), run as a crafting job.
-- Re-runnable.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

insert into public.combat_tune (key, val, note) values
  ('cook_secs_base',    6,    'v0.31.9: seconds a pot of cooking takes, before tiers'),
  ('cook_secs_tier',    2,    'v0.31.9: extra seconds a pot takes per tier of the dish'),
  ('cook_kitchen_q',    0.15, 'v0.31.9: quality roll bonus for cooking in a city Kitchen'),
  ('cook_kitchen_burn', 0.75, 'v0.31.9: burn chance x this in a city Kitchen'),
  ('cook_q_spread',     0.6,  'v0.31.9: width of the quality roll (base + random 0..spread)')
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. Quality
-- ---------------------------------------------------------------------------------------------------------------
alter table public.dishes add column if not exists quality smallint not null default 0;
alter table public.dishes add column if not exists base_id bigint references public.dishes (id) on delete cascade;
create index if not exists dishes_base_id on public.dishes (base_id);
comment on column public.dishes.quality is 'v0.31.9: 0 Plain, 1 Good, 2 Fine, 3 Masterwork; the Plain row is the discovered dish';

create or replace function public.dish_qmult(q integer) returns numeric language sql immutable as $$
  select case q when 1 then 1.15 when 2 then 1.3 when 3 then 1.5 else 1 end::numeric
$$;

-- A work stat of the hero's tool for a profession (the tool work-stats update adds tool_work(cid, prof)).
-- 0 until that function exists, and for any stat it does not return.
create or replace function public.tool_stat(cid uuid, p_prof text, p_stat text) returns numeric
language plpgsql stable security definer set search_path = public as $$
declare r jsonb;
begin
  if to_regprocedure('public.tool_work(uuid,text)') is null then return 0; end if;
  begin
    execute 'select to_jsonb(public.tool_work($1, $2))' into r using cid, p_prof;
  exception when others then return 0;
  end;
  if r is null or jsonb_typeof(r) <> 'object' or jsonb_typeof(r -> p_stat) <> 'number' then return 0; end if;
  return greatest(0, (r ->> p_stat)::numeric);
end $$;

-- Where the quality roll starts: skill above the dish's tier (soft, up to +0.4), the tool's Finesse (up to +0.3),
-- a Kitchen (+0.15). Below the tier it drops 0.02 a level, to -0.3.
create or replace function public.cook_q_base(cid uuid, p_tier numeric, p_kitchen boolean) returns numeric
language sql stable security definer set search_path = public as $$
  select case when s >= need then 0.4 * (1 - exp(-(s - need) / 25.0)) else greatest(-0.3, (s - need) * 0.02) end
         + least(0.3, public.tool_stat(cid, 'cooking', 'finesse'))
         + case when p_kitchen then public.ct('cook_kitchen_q') else 0 end
    from (select public.prof_level(cid, 'cooking')::numeric s,
                 public.prof_need(greatest(1, ceil(p_tier))::int)::numeric need) x
$$;

-- The roll: v = base + random 0..spread; Good from 0.4, Fine from 0.75, Masterwork from 1.1.
create or replace function public.cook_q_roll(p_base numeric) returns integer language plpgsql volatile as $$
declare v numeric := p_base + public.rnd() * public.ct('cook_q_spread');
begin
  return case when v >= 1.1 then 3 when v >= 0.75 then 2 when v >= 0.4 then 1 else 0 end;
end $$;

-- Chance of each quality for a base, for the preview: [plain, good, fine, masterwork].
create or replace function public.cook_q_odds(p_base numeric) returns jsonb language plpgsql stable as $$
declare w numeric := greatest(0.0001, public.ct('cook_q_spread')); t numeric[] := array[0.4, 0.75, 1.1]; up numeric[] := '{}'; i int;
begin
  for i in 1 .. 3 loop up := up || greatest(0, least(1, (p_base + w - t[i]) / w)); end loop;
  return jsonb_build_array(round(1 - up[1], 3), round(up[1] - up[2], 3), round(up[2] - up[3], 3), round(up[3], 3));
end $$;

-- The row of a dish at a quality (made the first time anyone cooks it at that quality).
create or replace function public.dish_at(p_base bigint, q integer) returns bigint
language plpgsql security definer set search_path = public as $$
declare b public.dishes; id_ bigint; s numeric;
begin
  if coalesce(q, 0) <= 0 then return p_base; end if;
  select * into b from public.dishes where id = p_base;
  select id into id_ from public.dishes where sig = b.sig || '#q' || q;
  if id_ is not null then return id_; end if;
  s := round(b.strength * public.dish_qmult(q), 2);
  insert into public.dishes (sig, name, name_parts, method, drink, tier, strength, main, side, harmony, minutes, ingredients,
                             nourish, hydrate, toxicity, spoil_hours, discovered_by, discovered_name, discovered_at, quality, base_id)
  values (b.sig || '#q' || q, b.name, b.name_parts, b.method, b.drink, b.tier, s, b.main, b.side, b.harmony,
          least(90, 30 + round(4 * s))::int, b.ingredients, b.nourish, b.hydrate, b.toxicity, b.spoil_hours,
          b.discovered_by, b.discovered_name, b.discovered_at, q, b.id)
  on conflict (sig) do nothing returning id into id_;
  if id_ is null then select id into id_ from public.dishes where sig = b.sig || '#q' || q; end if;
  return id_;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. What food does: meals for fights, drinks for work and travel
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.food_effect(p_virtue text, p_drink boolean) returns text language sql immutable as $$
  select case when not coalesce(p_drink, false) then public.food_effect(p_virtue)
    else case p_virtue when 'hearty' then 'gloom_res' when 'fiery' then 'craft_speed' when 'stony' then 'ambush_res'
      when 'keen' then 'gather_pct' when 'swift' then 'road_pct' when 'bright' then 'prof_xp' when 'vigor' then 'field_regen'
      when 'lucky' then 'gather_extra' end end
$$;
-- Per point of strength (a tier 10 pot is about 10-12 strength, a Masterwork one x1.5).
create or replace function public.food_coef(p_virtue text, p_drink boolean) returns numeric language sql immutable as $$
  select case when not coalesce(p_drink, false) then
      case p_virtue when 'hearty' then 0.009 when 'fiery' then 0.009 when 'stony' then 0.012 when 'keen' then 0.003
        when 'swift' then 0.00225 when 'bright' then 0.012 when 'vigor' then 0.002 when 'lucky' then 0.015 else 0 end
    else
      case p_virtue when 'hearty' then 0.03 when 'fiery' then 0.015 when 'stony' then 0.025 when 'keen' then 0.012
        when 'swift' then -0.01 when 'bright' then 0.02 when 'vigor' then 0.04 when 'lucky' then 0.01 else 0 end
    end
$$;
create or replace function public.dish_bonus(d public.dishes) returns jsonb language sql immutable as $$
  select jsonb_strip_nulls(jsonb_build_object(public.food_effect(d.main, d.drink), round(public.food_coef(d.main, d.drink) * d.strength, 4))
         || case when d.side is not null and d.side <> d.main
                 then jsonb_build_object(public.food_effect(d.side, d.drink), round(public.food_coef(d.side, d.drink) * d.strength * 0.5, 4)) else '{}'::jsonb end)
$$;

-- Crafting speed, gathering yield and travel time come through side_fx (kingdom bonuses) everywhere already.
select pg_temp.patch('public.side_fx(uuid,text)'::regprocedure,
  $a$  ) q(v) limit 1);$a$,
  $b$  ) q(v) limit 1)
    + case when k = 'craft_speed' then public.food_fx(cid, k)
           when k = 'gather_pct' then public.food_fx(cid, k)
           when k = 'road_pct' then greatest(-0.4, public.food_fx(cid, k)) else 0 end;  /* v0319 drinks */$b$);

-- Profession XP.
select pg_temp.patch('public.prof_gain(uuid,text,integer)'::regprocedure,
  $a$p_xp := round(p_xp * (1 + public.train_bonus(cid, 'prof_xp', p_prof)))::int;$a$,
  $b$p_xp := round(p_xp * (1 + public.train_bonus(cid, 'prof_xp', p_prof) + public.food_fx(cid, 'prof_xp')))::int;  /* v0319 drinks */$b$);

-- Fewer ambushes on the road and while gathering; extra finds while gathering.
select pg_temp.patch('public.road_ambush_chance(uuid)'::regprocedure,
  $a$greatest(0, 0.30 * (1 - public.mount_barding(cid)))$a$,
  $b$greatest(0, 0.30 * (1 - public.mount_barding(cid)) * (1 - least(0.75, public.food_fx(cid, 'ambush_res'))))  /* v0319 drinks */$b$);
select pg_temp.patch('public.gather_finish_v0206(uuid)'::regprocedure,
  $a$  x_extra := public.train_bonus(cid, 'gather_extra', pr);$a$,
  $b$  x_extra := public.train_bonus(cid, 'gather_extra', pr) + public.food_fx(cid, 'gather_extra');  /* v0319 drinks */$b$);
select pg_temp.patch('public.gather_finish_v0206(uuid)'::regprocedure,
  $a$x_wary := public.soft_up(public.charter_bonus(cid, 'gather_ambush', pr), 0.6);$a$,
  $b$x_wary := 1 - (1 - public.soft_up(public.charter_bonus(cid, 'gather_ambush', pr), 0.6)) * (1 - least(0.75, public.food_fx(cid, 'ambush_res')));  /* v0319 drinks */$b$);

-- Gloom resistance and healing outside fights, for as long as the drink lasts (its end is a break in the reckoning).
select pg_temp.patch('public.gloom_hp(characters,integer,integer,timestamp with time zone)'::regprocedure,
  $a$  night boolean; w numeric; regen numeric; tick numeric;$a$,
  $b$  night boolean; w numeric; regen numeric; tick numeric; dr_until timestamptz; dr_gres numeric := 0; dr_reg numeric := 0;  /* v0319 */$b$);
select pg_temp.patch('public.gloom_hp(characters,integer,integer,timestamp with time zone)'::regprocedure,
  $a$  select * into z from public.zones where id = zid;$a$,
  $b$  select * into z from public.zones where id = zid;
  select m.until, least(0.75, coalesce((public.dish_bonus(d) ->> 'gloom_res')::numeric, 0)), coalesce((public.dish_bonus(d) ->> 'field_regen')::numeric, 0)
    into dr_until, dr_gres, dr_reg
    from public.character_meals m join public.dishes d on d.id = m.dish_id where m.character_id = c.id and m.slot = 'drink';  /* v0319 drinks */$b$);
select pg_temp.patch('public.gloom_hp(characters,integer,integer,timestamp with time zone)'::regprocedure,
  $a$    tick := tick * shelter;$a$,
  $b$    tick := tick * shelter;
    if dr_until is not null and a < dr_until then  /* v0319 drinks */
      se := least(se, dr_until); tick := tick * (1 - dr_gres); regen := regen * (1 + dr_reg);
    end if;$b$);

-- What gets eaten changes how the hero heals from now on: settle the HP so far first.
create or replace function public.eat_dish(p_dish bigint) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); d public.dishes; s text; mins int;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into d from public.dishes where id = p_dish;
  update public.character_dishes set qty = qty - 1 where character_id = c.id and dish_id = p_dish and qty > 0;
  if not found or d.id is null then raise exception 'You have none of that' using detail = public.err_ev('e_cook_none', '[]'::jsonb); end if;
  update public.characters set hp = public.hp_at(c.id, now()), hp_updated_at = now() where id = c.id;  /* v0319 */
  s := case when d.drink then 'drink' else 'meal' end;
  mins := round(d.minutes * (1 + public.charter_any(c.id, 'food_time')))::int;
  insert into public.character_meals (character_id, slot, dish_id, until) values (c.id, s, d.id, now() + make_interval(mins => mins))
  on conflict (character_id, slot) do update set dish_id = excluded.dish_id, until = excluded.until;
  perform public.write_log(c.id, 'info', format('You eat %s. It lasts %s minutes.', d.name, d.minutes));
  return json_build_object('slot', s, 'until', now() + make_interval(mins => mins));
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 3. The pot, as a timed job
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.cook_kitchen(c public.characters) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.zones z where z.id = c.location and z.city)
$$;
create or replace function public.cook_secs(cid uuid, p_tier numeric) returns numeric language sql stable security definer set search_path = public as $$
  select round((public.ct('cook_secs_base') + public.ct('cook_secs_tier') * greatest(1, ceil(p_tier)))
               * (1 - least(0.6, public.tool_stat(cid, 'cooking', 'speed'))), 1)
$$;
create or replace function public.cook_burn_at(cid uuid, p_tier numeric, p_kitchen boolean) returns numeric
language sql stable security definer set search_path = public as $$
  select public.cook_burn(cid, p_tier) * case when p_kitchen then public.ct('cook_kitchen_burn') else 1 end
         * (1 - least(0.9, public.tool_stat(cid, 'cooking', 'steady')))
$$;

-- Cooks p_times pots for hero cid now: takes the ingredients, rolls burning and quality for each pot, fills the Larder.
create or replace function public.cook_core(cid uuid, p_items jsonb, p_method text, p_times int, p_kitchen boolean) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; d public.dishes; did bigint; k text; q int; i int; units int; v_made int := 0; v_burnt int := 0;
  portions int; xp int := 0; times int := greatest(1, least(coalesce(p_times, 1), 50)); fresh boolean := false;
  burn numeric; qb numeric; extra numeric; thrift numeric; made int[] := array[0, 0, 0, 0]; qi int; best int := -1; kept int := 0; kk int;
begin
  select * into c from public.characters where id = cid;
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  d := public.pot_dish(p_items, p_method);
  select sum(least(5, greatest(0, value::int))) into units from jsonb_each_text(p_items);
  for k, q in select key, least(5, greatest(0, value::int)) from jsonb_each_text(p_items) loop
    if coalesce((select qty from public.character_resources where character_id = c.id and resource_id = k), 0) < q * times then
      raise exception 'You do not have enough %', (select name from public.resources where id = k)
        using detail = public.err_ev('e_cook_not_enough', jsonb_build_array((select name from public.resources where id = k)));
    end if;
  end loop;
  for k, q in select key, least(5, greatest(0, value::int)) from jsonb_each_text(p_items) loop
    perform public.res_take(c.id, k, q * times);
  end loop;
  -- the dish, discovered by the first cook of this pot
  select id into did from public.dishes where sig = d.sig;
  if did is null then
    d.discovered_by := c.id; d.discovered_name := c.name; d.discovered_at := now();
    insert into public.dishes (sig, name, name_parts, method, drink, tier, strength, main, side, harmony, minutes, ingredients,
                               nourish, hydrate, toxicity, spoil_hours, discovered_by, discovered_name, discovered_at)
    values (d.sig, d.name, d.name_parts, d.method, d.drink, d.tier, d.strength, d.main, d.side, d.harmony, d.minutes, d.ingredients,
            d.nourish, d.hydrate, d.toxicity, d.spoil_hours, d.discovered_by, d.discovered_name, d.discovered_at)
    on conflict (sig) do nothing returning id into did;
    if did is null then select id into did from public.dishes where sig = d.sig; else fresh := true; end if;
  end if;
  burn := public.cook_burn_at(c.id, d.tier, p_kitchen);
  qb := public.cook_q_base(c.id, d.tier, p_kitchen);
  extra := public.train_bonus(c.id, 'craft_exc', 'cooking') + least(0.5, public.tool_stat(c.id, 'cooking', 'yield'));
  thrift := least(0.5, public.tool_stat(c.id, 'cooking', 'thrift'));
  for i in 1 .. times loop
    if public.rnd() < burn then
      v_burnt := v_burnt + 1;
    else
      portions := greatest(1, units / 2) + (public.rnd() < extra)::int;
      qi := public.cook_q_roll(qb);
      made[qi + 1] := made[qi + 1] + portions;
      v_made := v_made + portions;
      best := greatest(best, qi);
    end if;
    xp := xp + greatest(1, round(3 * d.tier * units / 4.0)::int);
  end loop;
  -- Thrift: now and then an ingredient is left over
  if thrift > 0 then
    for k, q in select key, least(5, greatest(0, value::int)) from jsonb_each_text(p_items) loop
      kk := 0;
      for i in 1 .. times loop kk := kk + (public.rnd() < thrift)::int; end loop;
      if kk > 0 then perform public.res_add(c.id, k, kk); kept := kept + kk; end if;
    end loop;
  end if;
  for qi in 0 .. 3 loop
    if made[qi + 1] > 0 then
      insert into public.character_dishes (character_id, dish_id, qty, made) values (c.id, public.dish_at(did, qi), made[qi + 1], made[qi + 1])
      on conflict (character_id, dish_id) do update set qty = character_dishes.qty + excluded.qty, made = character_dishes.made + excluded.made;
    end if;
  end loop;
  perform public.prof_gain(c.id, 'cooking', round(xp * (1 + least(1, public.tool_stat(c.id, 'cooking', 'learning'))))::int);
  perform public.quest_do(c.id, 'craft');
  perform public.quest_do(c.id, 'cook');
  if v_made > 0 then
    perform public.write_log(c.id, 'loot', format('You cook %s × %s.', v_made, d.name));
  end if;
  if v_burnt > 0 then
    perform public.write_log(c.id, 'info', format('%s of your pots burnt.', v_burnt));
  end if;
  return json_build_object('dish_id', did, 'name', d.name, 'made', v_made, 'burnt', v_burnt, 'new', fresh,
    'quality', json_build_object('plain', made[1], 'good', made[2], 'fine', made[3], 'masterwork', made[4]), 'best', best, 'kept', kept);
end $$;

-- The player's call: checks everything, then starts the work. The pots are cooked when it ends (craft_finish).
create or replace function public.cook(p_items jsonb, p_method text, p_times integer default 1) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; d public.dishes; k text; q int; times int := greatest(1, least(coalesce(p_times, 1), 50));
  secs numeric; kit boolean;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  d := public.pot_dish(p_items, p_method);
  if c.action is not null then raise exception '%', public.busy_why(c); end if;
  if exists (select 1 from public.battles b where b.character_id = c.id and b.status = 'active') then
    raise exception 'Finish your fight first' using detail = public.err_ev('e_finish_fight_first', '[]'::jsonb);
  end if;
  for k, q in select key, least(5, greatest(0, value::int)) from jsonb_each_text(p_items) loop
    if coalesce((select qty from public.character_resources where character_id = c.id and resource_id = k), 0) < q * times then
      raise exception 'You do not have enough %', (select name from public.resources where id = k)
        using detail = public.err_ev('e_cook_not_enough', jsonb_build_array((select name from public.resources where id = k)));
    end if;
  end loop;
  kit := public.cook_kitchen(c);
  secs := public.cook_secs(c.id, d.tier);
  update public.characters set action = 'craft', action_zone = null, action_started_at = now(),
         action_ends_at = now() + make_interval(secs => secs * times),
         craft_job = jsonb_build_object('cook', jsonb_build_object('items', p_items, 'method', p_method, 'kitchen', kit),
                                        'name', d.name, 'name_parts', d.name_parts, 'n', times, 'secs', secs, 'prof', 'cooking',
                                        'spot', c.city_spot),
         craft_last = null
   where id = c.id;
  return json_build_object('started', true, 'name', d.name, 'name_parts', d.name_parts, 'n', times, 'secs', secs,
                           'ends_at', now() + make_interval(secs => secs * times), 'kitchen', kit);
end $$;

-- The job ends: cook the pots that are done.
select pg_temp.patch('public.craft_finish(uuid,boolean)'::regprocedure,
  $a$  if done > 0 and j ? 'recipe' then$a$,
  $b$  if done > 0 and j ? 'cook' then  /* v0319 cooking */
    begin
      j := j || jsonb_build_object('res', public.cook_core(cid, j -> 'cook' -> 'items', j -> 'cook' ->> 'method', done,
                                                           coalesce((j -> 'cook' ->> 'kitchen')::boolean, false))::jsonb);
      update public.characters set craft_last = jsonb_build_object('name', j ->> 'name', 'name_parts', j -> 'name_parts', 'n', done,
          'ok', done - (j -> 'res' ->> 'burnt')::int, 'failed', (j -> 'res' ->> 'burnt')::int, 'prof', 'cooking', 'cook', j -> 'res', 'at', now())
       where id = cid;
    exception when others then
      perform public.write_log(cid, 'loss', format('The work on %s came to nothing: %s.', j ->> 'name', sqlerrm));
      update public.characters set craft_last = jsonb_build_object('name', j ->> 'name', 'n', done, 'error', sqlerrm, 'at', now())
       where id = cid;
    end;
  elsif done > 0 and j ? 'recipe' then$b$);

-- The preview: the dish, and for this cook here the chance of each quality, burning, and the time a pot takes.
create or replace function public.cook_preview(p_items jsonb, p_method text) returns json
language plpgsql stable security definer set search_path = public as $$
declare c public.characters := public.my_character(); d public.dishes; known public.dishes; units int; kit boolean;
begin
  if c.id is null then return null; end if;
  d := public.pot_dish(p_items, p_method);
  select * into known from public.dishes where sig = d.sig;
  select sum(least(5, greatest(0, value::int))) into units from jsonb_each_text(p_items);
  kit := public.cook_kitchen(c);
  return json_build_object('name', d.name, 'name_parts', d.name_parts, 'method', d.method, 'drink', d.drink, 'tier', d.tier,
    'strength', d.strength, 'main', d.main, 'side', d.side, 'harmony', d.harmony, 'minutes', d.minutes, 'bonus', public.dish_bonus(d),
    'burn', round(public.cook_burn_at(c.id, d.tier, kit), 3), 'portions', greatest(1, units / 2),
    'quality', public.cook_q_odds(public.cook_q_base(c.id, d.tier, kit)), 'kitchen', kit, 'secs', public.cook_secs(c.id, d.tier),
    'known', known.id is not null, 'discovered_name', known.discovered_name,
    'mine', exists (select 1 from public.character_dishes cd join public.dishes x on x.id = cd.dish_id
                     where cd.character_id = c.id and coalesce(x.base_id, x.id) = known.id));
end $$;

-- The Larder: every quality of a dish is its own line; the world list shows discovered dishes only.
create or replace function public.larder() returns json
language plpgsql stable security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  if c.id is null then return null; end if;
  return json_build_object(
    'dishes', coalesce((select json_agg(json_build_object('id', d.id, 'name', d.name, 'name_parts', d.name_parts, 'method', d.method, 'drink', d.drink,
        'tier', d.tier, 'strength', d.strength, 'main', d.main, 'side', d.side, 'harmony', d.harmony, 'minutes', d.minutes, 'bonus', public.dish_bonus(d),
        'ingredients', d.ingredients, 'qty', cd.qty, 'made', cd.made, 'discovered_name', d.discovered_name, 'first', d.discovered_by = c.id,
        'quality', d.quality, 'base_id', coalesce(d.base_id, d.id))
        order by cd.qty = 0, d.name, d.quality desc)
      from public.character_dishes cd join public.dishes d on d.id = cd.dish_id where cd.character_id = c.id), '[]'::json),
    'active', coalesce((select json_agg(json_build_object('slot', m.slot, 'id', d.id, 'name', d.name, 'name_parts', d.name_parts, 'until', m.until,
        'bonus', public.dish_bonus(d), 'quality', d.quality))
      from public.character_meals m join public.dishes d on d.id = m.dish_id where m.character_id = c.id and m.until > now()), '[]'::json),
    'world', coalesce((select json_agg(x order by x.discovered_at desc) from (
        select d.id, d.name, d.name_parts, d.method, d.drink, d.main, d.side, d.strength, d.discovered_name, d.discovered_at
          from public.dishes d where d.quality = 0 order by d.discovered_at desc limit 30) x), '[]'::json),
    'world_count', (select count(*) from public.dishes where quality = 0),
    'burn_base', round(public.cook_burn(c.id, 1), 3), 'skill', public.prof_level(c.id, 'cooking'));
end $$;

drop function if exists public.cook_v0215(jsonb, text, integer);

revoke all on function public.tool_stat(uuid, text, text), public.cook_q_base(uuid, numeric, boolean), public.dish_at(bigint, integer),
  public.cook_kitchen(public.characters), public.cook_secs(uuid, numeric), public.cook_burn_at(uuid, numeric, boolean),
  public.cook_core(uuid, jsonb, text, int, boolean) from public, anon, authenticated;
revoke all on function public.cook(jsonb, text, integer), public.cook_preview(jsonb, text), public.eat_dish(bigint), public.larder() from public, anon;
grant execute on function public.cook(jsonb, text, integer), public.cook_preview(jsonb, text), public.eat_dish(bigint), public.larder() to authenticated;
-- ---- Ukrainian (written by scripts/l10n0228/gen.mjs) ----
-- Interface, patch notes and journal lines (42)
with t(k, uk, src) as (values
  (' · in a Kitchen', ' · на Кухні', ' · in a Kitchen'),
  ('Pots', 'Казани', 'Pots'),
  ('<strong>Where:</strong> anywhere. Open the Consumables window (🧪, key P) to cook over a <strong>campfire</strong> in the wild or a pot in any city street, or use the <strong>Kitchen</strong> in a city''s craft quarter. Every method and every tier works everywhere; only a fight or a journey stops you. A pot takes 6 seconds plus 2 per tier (a Chef''s pot''s Speed shortens it) and cooks while you do other things; the status line shows it, and Stop keeps the pots already done. The Master Cook teaches three lessons (learn faster, burn less, an extra portion now and then).', '<strong>Де:</strong> будь-де. Відкрийте вікно витратних речей (🧪, клавіша P), щоб готувати на <strong>багатті</strong> в диких краях чи в казані на будь-якій міській вулиці, або скористайтеся <strong>Кухнею</strong> в ремісничому кварталі міста. Кожен спосіб і кожен рівень працюють усюди; завадити може лише бій чи подорож. Казан готується 6 секунд плюс 2 за кожен рівень (Швидкість кухарського казана це скорочує) і вариться, поки ви робите інше; рядок стану показує його, а «Стоп» зберігає вже готові казани. Майстер-кухар навчає трьох уроків (швидше вчитися, рідше пригорає, часом зайва порція).', '<strong>Where:</strong> anywhere. Open the Consumables window (🧪, key P) to cook over a <strong>campfire</strong> in the wild or a pot in any city street, or use the <strong>Kitchen</strong> in a city''s craft quarter. Every method and every tier works everywhere; only a fight or a journey stops you. A pot takes 6 seconds plus 2 per tier (a Chef''s pot''s Speed shortens it) and cooks while you do other things; the status line shows it, and Stop keeps the pots already done. The Master Cook teaches three lessons (learn faster, burn less, an extra portion now and then).'),
  ('<strong>Skill:</strong> Cooking decides how often a pot burns (5% when your skill meets the tier''s need, more below it, less above) and how many portions a pot gives (half the ingredients you put in). Every pot teaches Cooking XP.', '<strong>Вміння:</strong> Кулінарія вирішує, як часто казан пригорає (5%, коли ваше вміння відповідає рівню, більше нижче, менше вище), і скільки порцій дає казан (половина покладених складників). Кожен казан дає досвід Кулінарії.', '<strong>Skill:</strong> Cooking decides how often a pot burns (5% when your skill meets the tier''s need, more below it, less above) and how many portions a pot gives (half the ingredients you put in). Every pot teaches Cooking XP.'),
  ('<strong>Quality:</strong> every pot comes out <strong>Plain</strong>, <strong>Good</strong> (×1.15 strength), <strong>Fine</strong> (×1.3) or <strong>Masterwork</strong> (×1.5); stronger dishes also last longer. The roll gets better with Cooking skill above the dish''s tier, with a Chef''s pot''s Finesse, and in a city <strong>Kitchen</strong> (which also burns 25% less). The cooking window shows your chance of each before you cook. Each quality is its own line in the Larder.', '<strong>Якість:</strong> кожен казан виходить <strong>Звичайним</strong>, <strong>Добрим</strong> (×1,15 сили), <strong>Чудовим</strong> (×1,3) або <strong>Шедевром</strong> (×1,5); сильніші страви ще й діють довше. Кидок кращає з умінням Кулінарії понад рівень страви, з Тонкістю кухарського казана і на міській <strong>Кухні</strong> (де ще й пригорає на 25% рідше). Вікно готування показує шанс кожної якості ще до готування. Кожна якість — окремий рядок у Коморі страв.', '<strong>Quality:</strong> every pot comes out <strong>Plain</strong>, <strong>Good</strong> (×1.15 strength), <strong>Fine</strong> (×1.3) or <strong>Masterwork</strong> (×1.5); stronger dishes also last longer. The roll gets better with Cooking skill above the dish''s tier, with a Chef''s pot''s Finesse, and in a city <strong>Kitchen</strong> (which also burns 25% less). The cooking window shows your chance of each before you cook. Each quality is its own line in the Larder.'),
  ('<strong>Meals and drinks do different things.</strong> Meals help in fights: Hearty max health, Fiery attack, Stony armor, Keen crit chance, Swift dodge, Bright max mana, Vigor health regeneration a turn, Lucky gold. Drinks (brews) help work and travel: Hearty less gloom damage at night, Fiery crafting speed, Stony fewer ambushes on roads and while gathering, Keen gathering yield, Swift shorter journeys, Bright profession XP, Vigor healing outside fights, Lucky extra finds while gathering.', '<strong>Страви й напої діють по-різному.</strong> Страви допомагають у бою: Ситність — найбільше здоров’я, Полум’я — атака, Кам’яність — броня, Гострота — шанс критичного удару, Спритність — ухилення, Ясність — найбільша мана, Бадьорість — відновлення здоров’я за хід, Удача — золото. Напої допомагають у роботі й мандрах: Ситність — менше шкоди від мороку вночі, Полум’я — швидкість ремесла, Кам’яність — менше засідок у дорозі та під час збирання, Гострота — здобич збирання, Спритність — коротші подорожі, Ясність — досвід професій, Бадьорість — загоєння поза боєм, Удача — зайві знахідки під час збирання.', '<strong>Meals and drinks do different things.</strong> Meals help in fights: Hearty max health, Fiery attack, Stony armor, Keen crit chance, Swift dodge, Bright max mana, Vigor health regeneration a turn, Lucky gold. Drinks (brews) help work and travel: Hearty less gloom damage at night, Fiery crafting speed, Stony fewer ambushes on roads and while gathering, Keen gathering yield, Swift shorter journeys, Bright profession XP, Vigor healing outside fights, Lucky extra finds while gathering.'),
  ('<strong>Eating:</strong> dishes go to your Larder (in the Kitchen and the Consumables window). One meal and one drink work at a time, for 30 to 90 minutes depending on strength: the meal in every fight, Auto-Battle too, the drink while you gather, craft, travel and camp. Eating another replaces the one in its slot.', '<strong>Їжа:</strong> страви йдуть до Комори страв (на Кухні та у вікні витратних речей). Водночас діють одна страва й один напій, від 30 до 90 хвилин залежно від сили: страва в кожному бою, також в Автобої, напій — коли ви збираєте, ремісничаєте, мандруєте й стоїте табором. Нова страва заміняє ту, що в її слоті.', '<strong>Eating:</strong> dishes go to your Larder (in the Kitchen and the Consumables window). One meal and one drink work at a time, for 30 to 90 minutes depending on strength: the meal in every fight, Auto-Battle too, the drink while you gather, craft, travel and camp. Eating another replaces the one in its slot.'),
  ('Cooking {0}', 'Готуємо {0}', 'Cooking {0}'),
  ('pot {0} of {1}', 'казан {0} з {1}', 'pot {0} of {1}'),
  ('Put 2 to 6 different ingredients in the pot (up to 5 of each), pick a method, and see what it makes before you cook. There is no recipe list: the same pot always gives the same dish, and the first cook of a pot discovers it. Cooking {0}. Meals help in fights; drinks help gathering, crafting and travel. Your skill, a Chef''s pot and a city Kitchen make better dishes: Good, Fine, even Masterwork (up to ×1.5 strength).', 'Покладіть у казан від 2 до 6 різних складників (до 5 кожного), виберіть спосіб і подивіться, що вийде, ще до готування. Списку рецептів немає: той самий казан завжди дає ту саму страву, а перший, хто його зварить, відкриває її. Кулінарія {0}. Страви допомагають у бою; напої — у збиранні, ремеслі й мандрах. Ваше вміння, кухарський казан і міська Кухня дають кращі страви: Добрі, Чудові, навіть Шедеври (до ×1,5 сили).', 'Put 2 to 6 different ingredients in the pot (up to 5 of each), pick a method, and see what it makes before you cook. There is no recipe list: the same pot always gives the same dish, and the first cook of a pot discovers it. Cooking {0}. Meals help in fights; drinks help gathering, crafting and travel. Your skill, a Chef''s pot and a city Kitchen make better dishes: Good, Fine, even Masterwork (up to ×1.5 strength).'),
  (' · {0} a pot', ' · {0} на казан', ' · {0} a pot'),
  ('{0} {1} a pot · {2} chance to burn{3} · {4}', '{0} {1} з казана · {2} шанс пригоріти{3} · {4}', '{0} {1} a pot · {2} chance to burn{3} · {4}'),
  ('· Kitchen bonus', '· перевага Кухні', '· Kitchen bonus'),
  ('· a Kitchen in a city cooks better', '· на міській Кухні виходить краще', '· a Kitchen in a city cooks better'),
  ('🍲 Something is on the fire. The status line shows how long it has left; you can do other things meanwhile.', '🍲 Щось вариться на вогні. Рядок стану показує, скільки лишилося; тим часом можна робити інше.', '🍲 Something is on the fire. The status line shows how long it has left; you can do other things meanwhile.'),
  ('You are busy with something else. Cooking can start when it is done.', 'Ви зайняті іншим. Готувати можна буде, коли закінчите.', 'You are busy with something else. Cooking can start when it is done.'),
  ('· {0} · {1} min left', '· {0} · лишилося {1} хв', '· {0} · {1} min left'),
  ('Cooking {0}: {1}.', 'Готуємо {0}: {1}.', 'Cooking {0}: {1}.'),
  ('Cooking {0} pots of {1}: {2}.', 'Готуємо {0} казанів {1}: {2}.', 'Cooking {0} pots of {1}: {2}.'),
  ('{0}: every pot burnt. Nothing to eat.', '{0}: усі казани пригоріли. Їсти нічого.', '{0}: every pot burnt. Nothing to eat.'),
  ('{0}: {1} portions ({2}).', '{0}: порцій {1} ({2}).', '{0}: {1} portions ({2}).'),
  ('{0}: {1} portions.', '{0}: порцій {1}.', '{0}: {1} portions.'),
  ('A new dish: you discovered it.', 'Нова страва: ви її відкрили.', 'A new dish: you discovered it.'),
  ('Pots burnt: {0}.', 'Пригоріло казанів: {0}.', 'Pots burnt: {0}.'),
  ('Ingredients left over: {0}.', 'Лишилося складників: {0}.', 'Ingredients left over: {0}.'),
  ('Plain', 'Звичайна', 'Plain'),
  ('Good', 'Добра', 'Good'),
  ('A drink for work and travel: Bright and Lucky up. Needs water, milk, sap or honey.', 'Напій для роботи й мандрів: більше Ясності й Удачі. Потрібні вода, молоко, сік дерев чи мед.', 'A drink for work and travel: Bright and Lucky up. Needs water, milk, sap or honey.'),
  ('less gloom damage at night', 'менше шкоди від мороку вночі', 'less gloom damage at night'),
  ('crafting speed', 'швидкість ремесла', 'crafting speed'),
  ('fewer ambushes', 'менше засідок', 'fewer ambushes'),
  ('gathering yield', 'здобич збирання', 'gathering yield'),
  ('profession XP', 'досвід професій', 'profession XP'),
  ('healing outside fights', 'загоєння поза боєм', 'healing outside fights'),
  ('chance of an extra find while gathering', 'шанс на зайву знахідку під час збирання', 'chance of an extra find while gathering'),
  ('fewer ambushes on roads and while gathering', 'менше засідок у дорозі та під час збирання', 'fewer ambushes on roads and while gathering'),
  ('shorter journeys', 'коротші подорожі', 'shorter journeys'),
  ('extra finds while gathering', 'зайві знахідки під час збирання', 'extra finds while gathering'),
  ('Better cooks, better food', 'Кращі кухарі, краща їжа', 'Better cooks, better food'),
  ('Cooking, part 1 of the new cooking and camps update. Every pot now comes out Plain, Good, Fine or Masterwork. Good is 15% stronger, Fine 30%, Masterwork 50%, and stronger dishes last longer. Your Cooking skill above the dish''s tier makes better pots, and so does a city Kitchen, which also burns 25% less. The cooking window shows your chances before you cook, and each quality has its own line in the Larder.', 'Кулінарія, частина 1 нового оновлення про готування й табори. Тепер кожен казан виходить Звичайним, Добрим, Чудовим або Шедевром. Добрий на 15% сильніший, Чудовий на 30%, Шедевр на 50%, і сильніші страви діють довше. Кращі казани дає вміння Кулінарії понад рівень страви, а також міська Кухня, де ще й пригорає на 25% рідше. Вікно готування показує ваші шанси ще до готування, а кожна якість має окремий рядок у Коморі страв.', 'Cooking, part 1 of the new cooking and camps update. Every pot now comes out Plain, Good, Fine or Masterwork. Good is 15% stronger, Fine 30%, Masterwork 50%, and stronger dishes last longer. Your Cooking skill above the dish''s tier makes better pots, and so does a city Kitchen, which also burns 25% less. The cooking window shows your chances before you cook, and each quality has its own line in the Larder.'),
  ('Meals and drinks now do different jobs. Meals still help in fights and are 50% stronger than before (the Vigor regeneration bonus is four times as strong). Drinks now help work and travel: less gloom damage at night (Hearty), faster crafting (Fiery), fewer ambushes on roads and while gathering (Stony), more gathering yield (Keen), shorter journeys (Swift), more profession XP (Bright), faster healing outside fights (Vigor) and extra finds while gathering (Lucky). Drinks already in your Larder switch to the new bonuses.', 'Страви й напої тепер мають різну роботу. Страви й далі допомагають у бою і стали на 50% сильнішими (відновлення від Бадьорості — вчетверо). Напої тепер допомагають у роботі й мандрах: менше шкоди від мороку вночі (Ситність), швидше ремесло (Полум’я), менше засідок у дорозі та під час збирання (Кам’яність), більша здобич збирання (Гострота), коротші подорожі (Спритність), більше досвіду професій (Ясність), швидше загоєння поза боєм (Бадьорість) і зайві знахідки під час збирання (Удача). Напої, що вже лежать у Коморі страв, переходять на нові бонуси.', 'Meals and drinks now do different jobs. Meals still help in fights and are 50% stronger than before (the Vigor regeneration bonus is four times as strong). Drinks now help work and travel: less gloom damage at night (Hearty), faster crafting (Fiery), fewer ambushes on roads and while gathering (Stony), more gathering yield (Keen), shorter journeys (Swift), more profession XP (Bright), faster healing outside fights (Vigor) and extra finds while gathering (Lucky). Drinks already in your Larder switch to the new bonuses.'),
  ('Cooking takes a little time: 6 seconds plus 2 per tier for each pot. It runs like other crafting, so you can walk off, and Stop keeps the pots already done. A notice tells you what came out of the pot.', 'Готування тепер займає трохи часу: 6 секунд плюс 2 за рівень на кожен казан. Воно йде, як інше ремесло, тож можна відійти, а «Стоп» зберігає вже готові казани. Сповіщення скаже, що вийшло з казана.', 'Cooking takes a little time: 6 seconds plus 2 per tier for each pot. It runs like other crafting, so you can walk off, and Stop keeps the pots already done. A notice tells you what came out of the pot.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.31.9 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
