-- v0.21.9: Food in the regions (level 70 plan, stage 7).
-- A land's food stops being a bare number. Farms, gardens and the new orchards and fishing huts fill the land's granary
-- with real ingredients of the land's tier (barley, milk, fruit, fish...), and the residents eat from it. Heroes can
-- deliver ingredients and cooked dishes to any land with settlements: the land pays more the hungrier it is.
-- A well-fed land gains stability, a stronger siege garrison and cheaper food at its grocer; a hungry or starving land
-- loses them. The war board gains supply contracts: carry food to the front lands of one of your side's fronts.
-- Re-runnable.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Two new food buildings, clearer blurbs for the old ones
-- ---------------------------------------------------------------------------------------------------------------
insert into public.settlement_types (id, name, icon, kind, blurb, cost, gold_hour, stash_cap, guard_mult, max_soldiers, garrison_pct,
  max_per_land, sort, housing, workers, food_hour, res_kind, res_hour, stability, tower_dmg, tracks) values
('orchard', 'Orchard', '🍎', 'settlement',
 'Rows of fruit and nut trees with a few beehives. Fills the land''s granary with fruit, nuts, honey and sap (25 an hour).',
 2800, 0, 0, 0.5, 2, 0, 2, 7, 0, 6, 25, null, 0, 2, 0,
 '{"pruning": {"name": "Pruning", "eff": "out", "per": 0.20, "blurb": "+20% food"},
   "cellar": {"name": "Fruit cellar", "eff": "granary", "per": 0.50, "blurb": "+50% food storage in the land"}}'),
('fishery', 'Fishing Hut', '🎣', 'settlement',
 'Boats, nets and a smokehouse on the water. Fills the land''s granary with the fish of its waters (30 an hour). Only in a land with a fishing spot.',
 2500, 0, 0, 0.5, 2, 0, 2, 7, 4, 6, 30, null, 0, 0, 0,
 '{"nets": {"name": "Nets", "eff": "out", "per": 0.20, "blurb": "+20% food"},
   "smokehouse": {"name": "Smokehouse", "eff": "granary", "per": 0.50, "blurb": "+50% food storage in the land"}}')
on conflict (id) do update set blurb = excluded.blurb, tracks = excluded.tracks;

update public.settlement_types
   set blurb = 'Fields and a barn. Fills the land''s granary with grain, vegetables, milk and eggs (40 an hour); without food the people leave.'
 where id = 'farm';
update public.settlement_types
   set blurb = 'Herb beds, fruit trees and a fountain. Grows herbs for the storehouse and greens and spices for the granary, and the people like it there (+5 stability).'
 where id = 'garden';

-- ---------------------------------------------------------------------------------------------------------------
-- The granary: real ingredients, worth their nourishment in food
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.land_granary (
  region      text not null references public.regions(id) on delete cascade,
  resource_id text not null references public.resources(id),
  qty         numeric not null default 0 check (qty >= 0),
  primary key (region, resource_id)
);
alter table public.land_granary enable row level security;
drop policy if exists "granaries are public" on public.land_granary;
create policy "granaries are public" on public.land_granary for select using (true);
grant select on public.land_granary to anon, authenticated;

alter table public.land_economy
  add column if not exists food_make numeric not null default 0,   -- food made an hour at the last tick (after staffing)
  add column if not exists eats numeric not null default 0,        -- food eaten an hour at the last tick
  add column if not exists cap numeric not null default 0;         -- granary size at the last tick

-- The water a land fishes in, as the ingredient tables name it.
create or replace function public.land_waters(p_region text) returns text[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct case z.water when 'lake' then 'fresh' when 'river' then 'fresh' else z.water end), '{}')
    from public.zones z where z.region = p_region and z.gather = 'water' and z.water is not null
$$;

-- What a food building grows in a land: up to 3 ingredients of its source, the best the land's tier allows.
create or replace function public.stl_food_picks(p_type text, p_region text) returns text[]
language plpgsql stable security definer set search_path = public as $$
declare t int; w text[]; out text[];
begin
  select public.level_tier(r.min_level) into t from public.regions r where r.id = p_region;
  t := coalesce(t, 1);
  if p_type = 'fishery' then w := public.land_waters(p_region); end if;
  with pool as (
    select i.id, r.tier from public.ingredients i join public.resources r on r.id = i.id
     where i.nourish > 0 and case p_type
             when 'farm' then i.source = 'farm'
             when 'garden' then i.source = 'herbs'
             when 'orchard' then i.source = 'forest' and i.family in ('fruit', 'nut', 'honey', 'sap')
             when 'fishery' then i.source = 'fishing' and i.waters && coalesce(w, '{}')
             else false end
  )
  select array_agg(id) into out from (
    (select id from pool where tier <= t order by tier desc, id limit 3)
    union all
    (select id from pool where not exists (select 1 from pool p2 where p2.tier <= t) order by tier, id limit 1)
  ) x;
  if out is null and p_type <> 'fishery' then out := array['ing_barley']; end if;
  return out;
end $$;

-- Puts a tick's harvest in the granary (p_prod: food an hour by ingredient, times p_scale hours), then trims or tops
-- up the granary so that its food value equals the land's food (the residents eat a little of everything).
create or replace function public.granary_sync(p_region text, p_prod jsonb, p_scale numeric, p_target numeric) returns void
language plpgsql security definer set search_path = public as $$
declare k text; v numeric; nour numeric; total numeric;
begin
  for k, v in select key, value::numeric from jsonb_each_text(coalesce(p_prod, '{}'::jsonb)) loop
    select nourish into nour from public.ingredients where id = k;
    if coalesce(nour, 0) > 0 and v * p_scale > 0 then
      insert into public.land_granary (region, resource_id, qty) values (p_region, k, v * p_scale / nour)
      on conflict (region, resource_id) do update set qty = public.land_granary.qty + excluded.qty;
    end if;
  end loop;
  select coalesce(sum(g.qty * i.nourish), 0) into total
    from public.land_granary g join public.ingredients i on i.id = g.resource_id where g.region = p_region;
  if total < p_target - 0.5 then
    -- Stores from before real food (or set by an admin) count as the land's own produce, else as plain barley.
    k := coalesce((select key from jsonb_each_text(coalesce(p_prod, '{}'::jsonb)) order by key limit 1), 'ing_barley');
    select nourish into nour from public.ingredients where id = k;
    insert into public.land_granary (region, resource_id, qty) values (p_region, k, (p_target - total) / greatest(1, nour))
    on conflict (region, resource_id) do update set qty = public.land_granary.qty + excluded.qty;
  elsif total > p_target + 0.01 then
    update public.land_granary set qty = qty * greatest(0, p_target) / total where region = p_region;
  end if;
  delete from public.land_granary where region = p_region and qty < 0.05;
end $$;

-- How much food a land's granary holds (the same sum the economy tick uses).
create or replace function public.land_granary_cap(p_region text) returns numeric
language sql stable security definer set search_path = public as $$
  select 500 + coalesce(sum(case when b.act then (b.n ->> 'food')::numeric * 24 else 0 end + (b.n ->> 'granary')::numeric), 0)
    from (select public.stl_numbers(s) n, public.stl_active(s) act from public.settlements s where s.region = p_region) b
$$;

-- How a land is eating: null (no settlements), starving, hungry, fed or well_fed.
create or replace function public.land_food_state(p_region text) returns text
language sql stable security definer set search_path = public as $$
  select case
    when e.region is null or not exists (select 1 from public.settlements s where s.region = p_region) then null
    when e.food < 1 and e.food_make < e.eats then 'starving'
    when e.food < e.eats * 6 then 'hungry'
    when e.food >= e.eats * 24 and e.food_make >= e.eats then 'well_fed'
    else 'fed' end
  from (select 1) one left join public.land_economy e on e.region = p_region
$$;
-- What a land pays for delivered food, times its gold value (always below the Grocer's price, so buying to deliver never pays).
create or replace function public.land_food_pay(p_region text) returns numeric
language sql stable security definer set search_path = public as $$
  select case public.land_food_state(p_region) when 'starving' then 1.5 when 'hungry' then 1.2 when 'fed' then 0.8
                                               when 'well_fed' then 0.5 else 0 end
$$;
-- Food prices at the land's Grocer.
create or replace function public.land_food_price(p_region text) returns numeric
language sql stable security definer set search_path = public as $$
  select case public.land_food_state(p_region) when 'starving' then 1.3 when 'hungry' then 1.15
                                               when 'well_fed' then 0.85 else 1 end
$$;
-- The siege garrison of a land: fed soldiers hold better.
create or replace function public.land_food_garrison(p_region text) returns numeric
language sql stable security definer set search_path = public as $$
  select case public.land_food_state(p_region) when 'starving' then 0.7 when 'hungry' then 0.85
                                               when 'well_fed' then 1.1 else 1 end
$$;

-- ---------------------------------------------------------------------------------------------------------------
-- The economy tick: real harvests, well-fed stability, remembered rates
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.economy_tick(text)'::regprocedure,
  'burden numeric := 0; raided int; pol jsonb; amt numeric; rid text; cnt int;',
  'burden numeric := 0; raided int; pol jsonb; amt numeric; rid text; cnt int;
  fprod jsonb := ''{}''::jsonb; made_total numeric := 0; pk text; picks text[];');
select pg_temp.patch('public.economy_tick(text)'::regprocedure,
  'food_make := food_make + (n ->> ''food'')::numeric;',
  'food_make := food_make + (n ->> ''food'')::numeric;
      if (n ->> ''food'')::numeric > 0 then
        picks := public.stl_food_picks(s.type, p_region);
        foreach pk in array coalesce(picks, ''{}''::text[]) loop
          fprod := fprod || jsonb_build_object(pk, coalesce((fprod ->> pk)::numeric, 0) + (n ->> ''food'')::numeric / array_length(picks, 1));
        end loop;
      end if;');
select pg_temp.patch('public.economy_tick(text)'::regprocedure,
  'e.food := least(granary, greatest(0, e.food + (food_make * eff - eaten) * dt));',
  'made_total := made_total + food_make * eff * dt;
    e.food := least(granary, greatest(0, e.food + (food_make * eff - eaten) * dt));');
select pg_temp.patch('public.economy_tick(text)'::regprocedure,
  'target := 70;',
  'target := case when e.food >= eaten * 24 and food_make * eff >= eaten then 80 else 70 end;  -- well fed');
select pg_temp.patch('public.economy_tick(text)'::regprocedure,
  'update public.land_economy set population = e.population, food = e.food, stability = e.stability, updated_at = now()',
  'perform public.granary_sync(p_region, fprod, case when food_make > 0 then made_total / food_make else 0 end, e.food);
  amt := food_make * coalesce(eff, 1);
  update public.land_economy set food_make = round(amt, 1), eats = round(e.population * 0.5, 1), cap = round(granary),
         population = e.population, food = e.food, stability = e.stability, updated_at = now()');

-- What a land looks like right now, for the client (v0.21.9: its granary and how it eats).
create or replace function public.land_economy_json(p_region text) returns jsonb
language sql stable security definer set search_path = public as $$
  with b as (
    select public.stl_numbers(s) n, public.stl_active(s) act from public.settlements s where s.region = p_region
  )
  select jsonb_build_object('region', e.region, 'population', floor(e.population), 'food', floor(e.food),
           'stability', round(e.stability),
           'housing', (select coalesce(sum((n ->> 'housing')::numeric), 0) from b),
           'jobs', (select coalesce(sum((n ->> 'workers')::numeric), 0) from b where act),
           'food_hour', (select coalesce(sum((n ->> 'food')::numeric), 0) from b where act),
           'eats', round(e.population * 0.5, 1),
           'castle', public.land_castle_mult(p_region), 'tower', public.land_tower_mult(p_region),
           'cap', round(public.land_granary_cap(p_region)), 'state', public.land_food_state(p_region),
           'pay', public.land_food_pay(p_region), 'price', public.land_food_price(p_region),
           'garrison', public.land_food_garrison(p_region),
           'granary', (select coalesce(jsonb_agg(jsonb_build_object('id', g.resource_id, 'qty', floor(g.qty)) order by g.qty * i.nourish desc), '[]'::jsonb)
                         from public.land_granary g join public.ingredients i on i.id = g.resource_id
                        where g.region = p_region and g.qty >= 1))
    from public.land_economy e where e.region = p_region
$$;

-- ---------------------------------------------------------------------------------------------------------------
-- Fishing huts need water
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.settlement_build(text, text, numeric, numeric)'::regprocedure,
  'if g.treasury < t.cost then',
  'if t.id = ''fishery'' and cardinality(public.land_waters(r.id)) = 0 then
    raise exception ''A fishing hut needs a land with a fishing spot'' using detail = public.err_ev(''e_fishery_needs_water'', ''[]''::jsonb);
  end if;
  if g.treasury < t.cost then');

-- ---------------------------------------------------------------------------------------------------------------
-- Hunger and plenty: siege garrisons and Grocer prices
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.siege_garrison(text, boolean)'::regprocedure,
  'public.siege_garrison_v0208(p_region, p_guild_held)',
  'public.siege_garrison_v0208(p_region, p_guild_held) * public.land_food_garrison(p_region)');
select pg_temp.patch('public.buy_food(text, integer)'::regprocedure,
  'cost := (r.value * 2)::bigint * n;',
  'cost := ceil(r.value * 2 * public.land_food_price((select z.region from public.zones z where z.id = c.location)))::bigint * n;');
select pg_temp.patch('public.grocer_goods()'::regprocedure,
  '''price'', r.value * 2,',
  '''price'', ceil(r.value * 2 * public.land_food_price((select z.region from public.zones z where z.id = c.location)))::int,');

-- ---------------------------------------------------------------------------------------------------------------
-- Supply contracts on the war board
-- ---------------------------------------------------------------------------------------------------------------
alter table public.war_contracts add column if not exists kind text not null default 'kill';
alter table public.war_contracts drop constraint if exists war_contracts_kind_check;
alter table public.war_contracts add constraint war_contracts_kind_check check (kind in ('kill', 'supply'));

create or replace function public.war_supply_need() returns int language sql immutable as $$ select 600 $$;

drop function if exists public.war_take(text);
create or replace function public.war_take(p_front text, p_kind text default 'kill') returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); f public.war_fronts; cap text; k text := coalesce(p_kind, 'kill');
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if k not in ('kill', 'supply') then raise exception 'Unknown contract' using detail = public.err_ev('e_war_unknown_contract', '[]'::jsonb); end if;
  select * into f from public.war_fronts where id = p_front;
  if f.id is null or not public.war_can_take(c.side, f) then
    raise exception 'Your side does not fight on that front' using detail = public.err_ev('e_war_not_your_front', '[]'::jsonb);
  end if;
  select z.id into cap from public.sides s join public.zones z on z.name = s.capital and z.city where s.id = c.side;
  if cap is null or c.location is distinct from cap then
    raise exception 'War contracts are taken at the war board in your capital' using detail = public.err_ev('e_war_at_capital', '[]'::jsonb);
  end if;
  delete from public.war_contracts where character_id = c.id and expires_at <= now();
  if exists (select 1 from public.war_contracts where character_id = c.id) then
    raise exception 'You already have a war contract' using detail = public.err_ev('e_war_have_contract', '[]'::jsonb);
  end if;
  insert into public.war_contracts (character_id, front, need, reward, expires_at, kind)
    values (c.id, f.id, case when k = 'supply' then public.war_supply_need() else public.war_contract_need() end,
            20 * greatest(1, c.level), now() + interval '24 hours', k);
end $$;
revoke all on function public.war_take(text, text) from public, anon;
grant execute on function public.war_take(text, text) to authenticated;

-- Monsters slain only count for monster contracts.
select pg_temp.patch('public.war_kill(uuid, text)'::regprocedure,
  'where character_id = cid and front = f.id and expires_at > now() and done < need',
  'where character_id = cid and front = f.id and expires_at > now() and done < need and kind = ''kill''');
select pg_temp.patch('public.war_board()'::regprocedure,
  '''need'', public.war_contract_need(),',
  '''need'', public.war_contract_need(), ''supply_need'', public.war_supply_need(),');

-- ---------------------------------------------------------------------------------------------------------------
-- Delivering food
-- ---------------------------------------------------------------------------------------------------------------
-- Hand ingredients (p_res) or cooked dishes (p_dish) from your bag or Larder to the land you stand in: they go into its
-- granary, and the land pays for them. On a front land, they also count for your supply contract (the army takes
-- what the granary has no room for). Cooked food goes further: a portion is worth 1.5 times its share of the pot.
create or replace function public.food_deliver(p_res text, p_qty int, p_dish bigint default null) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); reg public.regions; e public.land_economy; d public.dishes;
  r public.resources; g public.ingredients; n int := least(greatest(coalesce(p_qty, 0), 0), 1000); have int;
  unit_food numeric; unit_value numeric; portions numeric; room numeric; n_gran int := 0; pay numeric; v_gold int := 0;
  k public.war_contracts; f public.war_fronts; added numeric; got int; nm text; ik text; iq numeric; s text;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if c.action is not null then raise exception '%', public.busy_why(c); end if;
  if exists (select 1 from public.battles b where b.character_id = c.id and b.status = 'active') then
    raise exception 'Finish your fight first' using detail = public.err_ev('e_finish_fight_first', '[]'::jsonb);
  end if;
  select rg.* into reg from public.zones z join public.regions rg on rg.id = z.region where z.id = c.location;
  if n <= 0 or reg.id is null then return json_build_object('given', 0, 'food', 0, 'gold', 0); end if;

  -- what is handed over, and what one of it is worth
  if p_dish is not null then
    select * into d from public.dishes where id = p_dish;
    select qty into have from public.character_dishes where character_id = c.id and dish_id = p_dish;
    if d.id is null or coalesce(have, 0) <= 0 then
      raise exception 'You have none of that' using detail = public.err_ev('e_food_none', '[]'::jsonb);
    end if;
    select greatest(1, floor(sum(value::numeric) / 2)) into portions from jsonb_each_text(d.ingredients);
    unit_food := d.nourish / portions * 1.5;
    select coalesce(sum(rr.value * q.value::numeric), 0) / portions * 1.25 into unit_value
      from jsonb_each_text(d.ingredients) q join public.resources rr on rr.id = q.key;
    nm := d.name;
  else
    select * into r from public.resources where id = p_res;
    select * into g from public.ingredients where id = p_res;
    have := coalesce((select qty from public.character_resources where character_id = c.id and resource_id = p_res), 0);
    if r.id is null or g.id is null or have <= 0 then
      raise exception 'You have none of that' using detail = public.err_ev('e_food_none', '[]'::jsonb);
    end if;
    unit_food := g.nourish; unit_value := r.value; nm := r.name;
  end if;
  if unit_food <= 0 then raise exception 'That does not feed anyone' using detail = public.err_ev('e_food_no_nourish', '[]'::jsonb); end if;
  n := least(n, have);

  -- the land's granary (lands with settlements) and a supply contract for this land
  if exists (select 1 from public.settlements st where st.region = reg.id) then
    e := public.economy_tick(reg.id);
    room := greatest(0, public.land_granary_cap(reg.id) - e.food);
    n_gran := least(n, floor(room / unit_food)::int);
  end if;
  select kk.* into k from public.war_contracts kk join public.war_front_lands l on l.front = kk.front and l.region = reg.id
   where kk.character_id = c.id and kk.kind = 'supply' and kk.expires_at > now() and kk.done < kk.need;
  if k.character_id is null then
    if e.region is null then
      raise exception 'Nobody here takes food: find a land with settlements, or take a supply contract'
        using detail = public.err_ev('e_food_nowhere', '[]'::jsonb);
    end if;
    if n_gran <= 0 then raise exception 'The granary here is full' using detail = public.err_ev('e_granary_full', '[]'::jsonb); end if;
    n := n_gran;
  end if;

  -- take it
  if p_dish is not null then
    update public.character_dishes set qty = qty - n where character_id = c.id and dish_id = p_dish;
    delete from public.character_dishes where character_id = c.id and dish_id = p_dish and qty <= 0;
  else
    perform public.res_take(c.id, p_res, n);
  end if;

  -- into the granary, paid by the land
  if n_gran > 0 then
    added := n_gran * unit_food;
    if p_dish is not null then
      for ik, iq in select key, value::numeric from jsonb_each_text(d.ingredients) loop
        if coalesce((select nourish from public.ingredients where id = ik), 0) > 0 then
          insert into public.land_granary (region, resource_id, qty) values (reg.id, ik, iq * n_gran / portions * 1.5)
          on conflict (region, resource_id) do update set qty = public.land_granary.qty + excluded.qty;
        end if;
      end loop;
    else
      insert into public.land_granary (region, resource_id, qty) values (reg.id, p_res, n_gran)
      on conflict (region, resource_id) do update set qty = public.land_granary.qty + excluded.qty;
    end if;
    pay := public.land_food_pay(reg.id);
    v_gold := round(unit_value * n_gran * pay)::int;
    update public.land_economy set food = food + added where region = reg.id;
    perform public.granary_sync(reg.id, '{}'::jsonb, 0, e.food + added);
    if v_gold > 0 then
      update public.characters set gold = least(2000000000, gold::bigint + v_gold)::int where id = c.id;
    end if;
    perform public.write_log(c.id, 'info', format('You delivered %s × %s to the granary of %s for %s gold.', n_gran, nm, reg.name, v_gold));
  end if;

  -- the supply contract counts all of it
  if k.character_id is not null then
    got := ceil(n * unit_food)::int;
    update public.war_contracts set done = least(need, done + got) where character_id = c.id returning * into k;
    select * into f from public.war_fronts where id = k.front;
    if n > n_gran then
      perform public.write_log(c.id, 'info', format('The army on %s takes %s × %s.', f.name, n - n_gran, nm));
    end if;
    if k.done >= k.need then
      update public.characters set gold = least(2000000000, gold::bigint + k.reward)::int where id = c.id;
      delete from public.war_contracts where character_id = c.id;
      s := c.side;
      if s = 'ashcross' or s is null then
        perform public.write_log(c.id, 'info', format('Supply contract done on %s: Ashcross pays you %s gold.', f.name, k.reward));
      else
        update public.war_fronts set pending = pending + case when f.a = s then public.war_contract_push() else -public.war_contract_push() end where id = f.id;
        perform public.write_log(c.id, 'info', format('Supply contract done on %s: the crown pays you %s gold.', f.name, k.reward));
      end if;
    end if;
  end if;
  return json_build_object('given', n, 'granary', n_gran, 'food', round(n_gran * unit_food), 'gold', v_gold,
                           'contract', (select to_jsonb(kk) from public.war_contracts kk where kk.character_id = c.id));
end $$;

revoke all on function public.land_waters(text), public.stl_food_picks(text, text), public.granary_sync(text, jsonb, numeric, numeric),
  public.land_granary_cap(text), public.land_food_state(text), public.land_food_pay(text), public.land_food_price(text), public.land_food_garrison(text),
  public.food_deliver(text, int, bigint) from public, anon;
grant execute on function public.food_deliver(text, int, bigint) to authenticated;

select public.system_chat('Lands eat real food now: farms, gardens, orchards and fishing huts fill their granaries, and heroes can deliver ingredients and dishes for gold. The war boards also hand out supply contracts.');
