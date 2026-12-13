-- v0.21.8: Cooking (level 70 plan, stage 6).
-- A cook puts 2-6 ingredients in a pot, picks a method, and the server works out the dish: there is no recipe list.
-- The same pot and method always give the same dish (its name, bonus and strength); Cooking skill decides how often
-- it burns and how many portions come out. Dishes go to the hero's Larder; one meal and one drink can be active at
-- a time, for 30-90 minutes, and their bonus counts in every fight (Auto-Battle too).
-- Kitchens in every city (all methods, every tier), a campfire anywhere outside cities (roast and boil, tiers 1-3).
-- Re-runnable.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- The trade, its Master and the kitchens
-- ---------------------------------------------------------------------------------------------------------------
insert into public.proficiencies (id, name, kind, blurb, sort)
values ('cooking', 'Cooking', 'crafting', 'Meals and drinks from ingredients, worked out from what goes in the pot. Higher skill burns less and serves more.', 18)
on conflict (id) do nothing;

insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort)
select replace(t.id, 'alchemy', 'cooking'), 'cooking', t.kind,
       case t.effect when 'craft_safe' then 'Steady Flame' when 'craft_exc' then 'Generous Ladle' else t.name end,
       case t.effect when 'craft_safe' then 'Your pots burn less often.' when 'craft_exc' then 'A chance of one more portion from every pot.' else t.blurb end,
       t.effect, t.per_rank, t.max_rank, t.cost, t.req_level, t.req_step, t.role, t.mastery, t.sort
  from public.trainings t where t.master = 'alchemy' and t.effect in ('prof_xp', 'craft_safe', 'craft_exc')
on conflict (id) do nothing;

do $$
declare cn text;
begin
  select conname into cn from pg_constraint where conrelid = 'public.city_spots'::regclass and contype = 'c' and pg_get_constraintdef(oid) like '%kind%';
  if cn is not null then execute format('alter table public.city_spots drop constraint %I', cn); end if;
end $$;
alter table public.city_spots add constraint city_spots_kind_check check (kind = any (array['gate', 'quests', 'apothecary', 'smith', 'auction',
  'trainer', 'guild', 'stable', 'shop', 'craft', 'tavern', 'junk', 'master', 'grocer', 'kitchen']));

insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select s.city || '_kitchen', s.city, 'Kitchen', 'kitchen', 'cook', 'town', s.x + 4, s.y + 3,
       'Three hearths, a bread oven, a wall of copper pots and a cook who has seen every mistake. Bring your own ingredients.', 21, null
  from public.city_spots s where s.kind = 'tavern'
on conflict (id) do nothing;
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select s.city || '_master_cooking', s.city, 'Master Cook', 'master', 'cooking', s.area, s.x + 21, s.y - 4,
       'Old Rosamund Pepperell tastes everything twice and says nothing kind about either.', 44, null
  from public.city_spots s where s.kind = 'master' and s.npc = 'mining'
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- Dishes, the Larder and what you have eaten
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.dishes (
  id bigserial primary key,
  sig text not null unique,            -- method + sorted ingredient:qty list: the same pot is always the same dish
  name text not null,
  name_parts jsonb not null,           -- {adj, ing, noun} so the client can build the name in any language
  method text not null,
  drink boolean not null default false,
  tier numeric not null,               -- average tier of what went in
  strength numeric not null,
  main text not null,                  -- main virtue (the bonus)
  side text,                           -- second virtue (half a bonus)
  harmony numeric not null,            -- -1 .. +1, how well the tastes go together
  minutes int not null,                -- how long it lasts once eaten
  ingredients jsonb not null,
  nourish int not null default 0,      -- for a later hunger meter (not used yet)
  hydrate int not null default 0,      -- for a later thirst meter (not used yet)
  toxicity int not null default 0,     -- for later food sickness (not used yet)
  spoil_hours int not null default 999,-- for later spoilage (not used yet)
  discovered_by uuid references public.characters (id) on delete set null,
  discovered_name text,
  discovered_at timestamptz not null default now()
);
comment on table public.dishes is 'v0.21.8: every dish anyone has cooked; the first cook of a pot discovers it';
create table if not exists public.character_dishes (
  character_id uuid not null references public.characters (id) on delete cascade,
  dish_id bigint not null references public.dishes (id) on delete cascade,
  qty int not null default 0 check (qty >= 0),
  made int not null default 0,
  primary key (character_id, dish_id)
);
create table if not exists public.character_meals (
  character_id uuid not null references public.characters (id) on delete cascade,
  slot text not null check (slot in ('meal', 'drink')),
  dish_id bigint not null references public.dishes (id) on delete cascade,
  until timestamptz not null,
  primary key (character_id, slot)
);
alter table public.dishes enable row level security;
alter table public.character_dishes enable row level security;
alter table public.character_meals enable row level security;
drop policy if exists "content is public" on public.dishes;
create policy "content is public" on public.dishes for select using (true);
grant select on public.dishes to anon, authenticated;

-- What each virtue does, per point of strength (the side virtue gives half).
create or replace function public.food_effect(p_virtue text) returns text language sql immutable as $$
  select case p_virtue when 'hearty' then 'hp_pct' when 'fiery' then 'atk_pct' when 'stony' then 'def_pct' when 'keen' then 'crit'
    when 'swift' then 'dodge' when 'bright' then 'mana_pct' when 'vigor' then 'regen' when 'lucky' then 'gold_pct' end
$$;
create or replace function public.food_coef(p_virtue text) returns numeric language sql immutable as $$
  select case p_virtue when 'hearty' then 0.006 when 'fiery' then 0.006 when 'stony' then 0.008 when 'keen' then 0.002
    when 'swift' then 0.0015 when 'bright' then 0.008 when 'vigor' then 0.0005 when 'lucky' then 0.01 else 0 end
$$;
create or replace function public.dish_bonus(d public.dishes) returns jsonb language sql immutable as $$
  select jsonb_strip_nulls(jsonb_build_object(public.food_effect(d.main), round(public.food_coef(d.main) * d.strength, 4))
         || case when d.side is not null and d.side <> d.main
                 then jsonb_build_object(public.food_effect(d.side), round(public.food_coef(d.side) * d.strength * 0.5, 4)) else '{}'::jsonb end)
$$;

-- The bonus of what a hero has eaten, for one effect key.
create or replace function public.food_fx(cid uuid, k text) returns numeric
language sql stable security definer set search_path = public as $$
  select coalesce(sum((public.dish_bonus(d) ->> k)::numeric), 0)
    from public.character_meals m join public.dishes d on d.id = m.dish_id
   where m.character_id = cid and m.until > now()
$$;

select pg_temp.patch('public.perk_bonus(uuid,text)'::regprocedure,
  $a$              then public.race_fx(cid, eff) else 0 end$a$,
  $b$              then public.race_fx(cid, eff) else 0 end
       + case when eff in ('hp_pct', 'atk_pct', 'def_pct', 'crit', 'dodge', 'mana_pct', 'regen', 'gold_pct')
              then public.food_fx(cid, eff) else 0 end  /* v0218 food */$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- The pot
-- ---------------------------------------------------------------------------------------------------------------
-- Works out the dish for a pot. p_items: {"ing_barley": 2, "ing_turnips": 1, ...}. Raises on a pot that cannot be cooked.
create or replace function public.pot_dish(p_items jsonb, p_method text) returns public.dishes
language plpgsql stable security definer set search_path = public as $$
declare d public.dishes; r record; v jsonb := '{}'::jsonb; t jsonb := '{}'::jsonb; units int := 0; tiers numeric := 0; kinds int := 0;
  fams text[] := '{}'; best text; best_w numeric := -1; tot numeric; tt numeric; k text; x numeric; vs text[]; score numeric;
  sv numeric; sw numeric; so numeric; sb numeric; sp numeric; sa numeric; focus numeric; m jsonb; sig text; adj text; noun text;
  nour int := 0; hyd int := 0; tox int := 0; spoil int := 999;
begin
  if p_method is null or p_method not in ('boil', 'stew', 'roast', 'fry', 'bake', 'raw', 'brew') then
    raise exception 'Pick a way to cook it' using detail = public.err_ev('e_cook_method', '[]'::jsonb);
  end if;
  for r in select g.*, res.name, res.tier, greatest(0, least(5, (e.value)::int)) q
             from jsonb_each_text(coalesce(p_items, '{}'::jsonb)) e
             join public.ingredients g on g.id = e.key join public.resources res on res.id = g.id
            where (e.value)::int > 0 order by g.id loop
    kinds := kinds + 1; units := units + r.q; tiers := tiers + r.q * r.tier;
    fams := fams || r.family;
    sig := coalesce(sig || ',', '') || r.id || ':' || r.q;
    for k, x in select key, value::numeric from jsonb_each_text(r.virtues) loop
      v := jsonb_set(v, array[k], to_jsonb(coalesce((v ->> k)::numeric, 0) + x * r.q));
    end loop;
    for k, x in select key, value::numeric from jsonb_each_text(r.tastes) loop
      t := jsonb_set(t, array[k], to_jsonb(coalesce((t ->> k)::numeric, 0) + x * r.q));
    end loop;
    nour := nour + r.nourish * r.q; hyd := hyd + r.hydrate * r.q; tox := tox + r.toxicity * r.q; spoil := least(spoil, r.spoil_hours);
    if r.q * r.tier * (case when r.family in ('spice', 'salt', 'water') then 0.3 else 1 end) > best_w then
      best_w := r.q * r.tier * (case when r.family in ('spice', 'salt', 'water') then 0.3 else 1 end); best := r.name;
    end if;
  end loop;
  if kinds < 2 or kinds > 6 or kinds <> jsonb_array_length(coalesce((select jsonb_agg(key) from jsonb_each(p_items)), '[]'::jsonb)) then
    raise exception 'A pot takes 2 to 6 different ingredients' using detail = public.err_ev('e_cook_pot_size', '[]'::jsonb);
  end if;
  -- what each method needs
  if p_method = 'brew' and not fams && array['water', 'dairy', 'sap', 'honey'] then
    raise exception 'A brew needs water, milk, sap or honey' using detail = public.err_ev('e_cook_brew_needs', '[]'::jsonb);
  end if;
  if p_method = 'bake' and not fams && array['grain'] then
    raise exception 'Baking needs grain or flour' using detail = public.err_ev('e_cook_bake_needs', '[]'::jsonb);
  end if;
  if p_method in ('boil', 'stew') and not fams && array['water', 'dairy'] then
    raise exception 'Boiling and stewing need water or milk' using detail = public.err_ev('e_cook_boil_needs', '[]'::jsonb);
  end if;
  -- the method bends the virtues
  m := case p_method
    when 'stew' then '{"hearty": 1.3, "vigor": 1.1}' when 'boil' then '{"vigor": 1.3, "bright": 1.1}'
    when 'roast' then '{"fiery": 1.3, "hearty": 1.1}' when 'fry' then '{"swift": 1.2, "fiery": 1.1}'
    when 'bake' then '{"stony": 1.2, "hearty": 1.1}' when 'raw' then '{"keen": 1.2, "swift": 1.1}'
    else '{"bright": 1.3, "lucky": 1.1}' end::jsonb;
  for k, x in select key, value::numeric from jsonb_each_text(m) loop
    if v ? k then v := jsonb_set(v, array[k], to_jsonb((v ->> k)::numeric * x)); end if;
  end loop;
  select array_agg(key order by value::numeric desc, key) into vs from jsonb_each_text(v);
  select sum(value::numeric) into tot from jsonb_each_text(v);
  -- harmony from the tastes
  select sum(value::numeric) into tt from jsonb_each_text(t);
  tt := greatest(tt, 1);
  sv := coalesce((t ->> 'savory')::numeric, 0) / tt; sw := coalesce((t ->> 'sweet')::numeric, 0) / tt; so := coalesce((t ->> 'sour')::numeric, 0) / tt;
  sb := coalesce((t ->> 'bitter')::numeric, 0) / tt; sp := coalesce((t ->> 'spicy')::numeric, 0) / tt; sa := coalesce((t ->> 'salty')::numeric, 0) / tt;
  score := 2 * least(sv, sa) + 2 * least(sw, so) + 1.5 * least(sp, sv) + 1 * least(sw, sp)
         - 1.2 * greatest(0, sb - 0.35)
         - case when fams && array['fish', 'shellfish', 'roe'] and sw > 0.3 then 0.6 else 0 end
         - case when greatest(sv, sw, so, sb, sp, sa) > 0.8 then 0.3 else 0 end
         + 0.1 * ((select count(*) from jsonb_each_text(t)) - 2);
  d.harmony := round(greatest(-1, least(1, 1.6 * score - 0.3)), 2);
  d.method := p_method;
  d.drink := p_method = 'brew';
  d.tier := round(tiers / units, 2);
  d.main := vs[1];
  d.side := vs[2];
  focus := (v ->> vs[1])::numeric / greatest(tot, 0.0001);
  if focus < 0.25 then
    d.main := 'vigor'; d.side := null;
    d.strength := round(d.tier * 0.3, 2);
  else
    d.strength := round(d.tier * (0.6 + 0.4 * d.harmony) * (0.5 + focus) * (1 + least(units, 12) / 24.0), 2);
  end if;
  d.minutes := least(90, 30 + round(4 * d.strength))::int;
  adj := case when focus < 0.25 then 'bland' else d.main end;
  noun := case p_method when 'boil' then 'broth' when 'stew' then 'stew' when 'roast' then 'roast' when 'fry' then 'fry'
                        when 'bake' then 'pie' when 'raw' then 'salad' else 'brew' end;
  d.name_parts := jsonb_build_object('adj', adj, 'ing', best, 'noun', noun);
  d.name := (case adj when 'hearty' then 'Hearty' when 'vigor' then 'Restoring' when 'bright' then 'Bright' when 'fiery' then 'Fiery'
                      when 'stony' then 'Stout' when 'keen' then 'Keen' when 'swift' then 'Nimble' when 'lucky' then 'Lucky' else 'Bland' end)
            || ' ' || best || ' '
            || (case noun when 'broth' then 'Broth' when 'stew' then 'Stew' when 'roast' then 'Roast' when 'fry' then 'Fry'
                          when 'pie' then 'Pie' when 'salad' then 'Salad' else 'Brew' end);
  d.ingredients := p_items;
  d.sig := p_method || '|' || sig;
  d.nourish := nour; d.hydrate := hyd + case when p_method in ('stew', 'boil', 'brew') then 10 * units else 0 end;
  d.toxicity := case when p_method = 'raw' then tox else tox / 2 end; d.spoil_hours := spoil;
  return d;
end $$;

-- Skill: how often a pot of this tier burns, and portions from a pot.
create or replace function public.cook_burn(cid uuid, p_tier numeric) returns numeric
language sql stable security definer set search_path = public as $$
  select greatest(0, least(0.9, (public.prof_need(greatest(1, ceil(p_tier))::int) - public.prof_level(cid, 'cooking')) * 0.04 + 0.05
                                 - 0.002 * public.prof_level(cid, 'cooking')) * (1 - public.train_bonus(cid, 'craft_safe', 'cooking')))
$$;

create or replace function public.cook_preview(p_items jsonb, p_method text) returns json
language plpgsql stable security definer set search_path = public as $$
declare c public.characters := public.my_character(); d public.dishes; known public.dishes; units int;
begin
  if c.id is null then return null; end if;
  d := public.pot_dish(p_items, p_method);
  select * into known from public.dishes where sig = d.sig;
  select sum(least(5, greatest(0, value::int))) into units from jsonb_each_text(p_items);
  return json_build_object('name', d.name, 'name_parts', d.name_parts, 'method', d.method, 'drink', d.drink, 'tier', d.tier,
    'strength', d.strength, 'main', d.main, 'side', d.side, 'harmony', d.harmony, 'minutes', d.minutes, 'bonus', public.dish_bonus(d),
    'burn', round(public.cook_burn(c.id, d.tier), 3), 'portions', greatest(1, units / 2),
    'known', known.id is not null, 'discovered_name', known.discovered_name,
    'mine', exists (select 1 from public.character_dishes cd where cd.character_id = c.id and cd.dish_id = known.id));
end $$;

create or replace function public.cook(p_items jsonb, p_method text, p_times int default 1) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; d public.dishes; did bigint; k text; q int; n int; i int; units int; v_made int := 0; v_burnt int := 0;
  portions int; xp int := 0; in_city boolean; times int := greatest(1, least(coalesce(p_times, 1), 50)); fresh boolean := false;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  in_city := exists (select 1 from public.zones z where z.id = c.location and z.city);
  d := public.pot_dish(p_items, p_method);
  if in_city then
    perform public.city_require('kitchen', 'cook');
  else
    if c.action is not null then raise exception '%', public.busy_why(c); end if;
    if exists (select 1 from public.battles b where b.character_id = c.id and b.status = 'active') then
      raise exception 'Finish your fight first' using detail = public.err_ev('e_finish_fight_first', '[]'::jsonb);
    end if;
    if p_method not in ('roast', 'boil') or d.tier > 3
       or exists (select 1 from public.resources r where r.id in (select key from jsonb_each(p_items)) and r.tier > 3) then
      raise exception 'A campfire only roasts and boils ingredients up to tier 3. Use a city kitchen for the rest'
        using detail = public.err_ev('e_cook_campfire', '[]'::jsonb);
    end if;
  end if;
  select sum(least(5, greatest(0, value::int))) into units from jsonb_each_text(p_items);
  -- enough of everything for every pot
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
  for i in 1 .. times loop
    if random() < public.cook_burn(c.id, d.tier) then
      v_burnt := v_burnt + 1;
    else
      portions := greatest(1, units / 2) + (random() < public.train_bonus(c.id, 'craft_exc', 'cooking'))::int;
      v_made := v_made + portions;
    end if;
    xp := xp + greatest(1, round(3 * d.tier * units / 4.0)::int);
  end loop;
  insert into public.character_dishes (character_id, dish_id, qty, made) values (c.id, did, v_made, v_made)
  on conflict (character_id, dish_id) do update set qty = character_dishes.qty + v_made, made = character_dishes.made + v_made;
  perform public.prof_gain(c.id, 'cooking', xp);
  perform public.quest_do(c.id, 'craft');
  if v_made > 0 then
    perform public.write_log(c.id, 'loot', format('You cook %s × %s.', v_made, d.name));
  end if;
  if v_burnt > 0 then
    perform public.write_log(c.id, 'info', format('%s of your pots burnt.', v_burnt));
  end if;
  return json_build_object('dish_id', did, 'name', d.name, 'made', v_made, 'burnt', v_burnt, 'new', fresh);
end $$;

create or replace function public.eat_dish(p_dish bigint) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); d public.dishes; s text;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into d from public.dishes where id = p_dish;
  update public.character_dishes set qty = qty - 1 where character_id = c.id and dish_id = p_dish and qty > 0;
  if not found or d.id is null then raise exception 'You have none of that' using detail = public.err_ev('e_cook_none', '[]'::jsonb); end if;
  s := case when d.drink then 'drink' else 'meal' end;
  insert into public.character_meals (character_id, slot, dish_id, until) values (c.id, s, d.id, now() + make_interval(mins => d.minutes))
  on conflict (character_id, slot) do update set dish_id = excluded.dish_id, until = excluded.until;
  perform public.write_log(c.id, 'info', format('You eat %s. It lasts %s minutes.', d.name, d.minutes));
  return json_build_object('slot', s, 'until', now() + make_interval(mins => d.minutes));
end $$;

-- The Larder: your dishes, what is active, and the latest discoveries in the world.
create or replace function public.larder() returns json
language plpgsql stable security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  if c.id is null then return null; end if;
  return json_build_object(
    'dishes', coalesce((select json_agg(json_build_object('id', d.id, 'name', d.name, 'name_parts', d.name_parts, 'method', d.method, 'drink', d.drink,
        'tier', d.tier, 'strength', d.strength, 'main', d.main, 'side', d.side, 'harmony', d.harmony, 'minutes', d.minutes, 'bonus', public.dish_bonus(d),
        'ingredients', d.ingredients, 'qty', cd.qty, 'made', cd.made, 'discovered_name', d.discovered_name, 'first', d.discovered_by = c.id)
        order by cd.qty = 0, d.name)
      from public.character_dishes cd join public.dishes d on d.id = cd.dish_id where cd.character_id = c.id), '[]'::json),
    'active', coalesce((select json_agg(json_build_object('slot', m.slot, 'id', d.id, 'name', d.name, 'name_parts', d.name_parts, 'until', m.until, 'bonus', public.dish_bonus(d)))
      from public.character_meals m join public.dishes d on d.id = m.dish_id where m.character_id = c.id and m.until > now()), '[]'::json),
    'world', coalesce((select json_agg(x order by x.discovered_at desc) from (
        select d.id, d.name, d.name_parts, d.method, d.drink, d.main, d.side, d.strength, d.discovered_name, d.discovered_at
          from public.dishes d order by d.discovered_at desc limit 30) x), '[]'::json),
    'world_count', (select count(*) from public.dishes),
    'burn_base', round(public.cook_burn(c.id, 1), 3), 'skill', public.prof_level(c.id, 'cooking'));
end $$;

revoke all on function public.pot_dish(jsonb, text), public.food_fx(uuid, text), public.cook_burn(uuid, numeric) from public, anon, authenticated;
revoke all on function public.cook_preview(jsonb, text), public.cook(jsonb, text, int), public.eat_dish(bigint), public.larder() from public, anon;
grant execute on function public.cook_preview(jsonb, text), public.cook(jsonb, text, int), public.eat_dish(bigint), public.larder() to authenticated;
