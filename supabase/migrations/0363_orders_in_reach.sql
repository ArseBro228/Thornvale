-- The towns ask only for what the hero can get.
--
-- An order's pattern, and everything under it, has to come out of the lands the hero has been to and can still reach:
-- what is gathered there, what the ordinary monsters there leave first, and what a workshop makes of those. A side find
-- (a log off a bramble) and a boss are not counted. Hearthmoor isle stops counting once it is left, as no ship goes back.
-- An open order that cannot be filled is taken back and another written, unless the hero already has some of the goods.
-- Nothing is counted against the hero, and pay, XP and the daily limit are as before. One on the isle left behind is
-- simply taken off the list, as it can never be handed in.
--
-- It runs in one transaction and may be run again.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- The lands the hero has set foot in, less any there is no way back to.
create or replace function public.lands_known(cid uuid) returns text[] language sql stable set search_path = public as $$
  select coalesce(array_agg(distinct z.region), '{}')
    from public.characters c
    join public.zones h on h.id = c.location
    join public.zones z on z.id = any(c.discovered || c.location)
   where c.id = cid and z.region is not null and public.leg_block(h.region, z.region) is null
$$;

-- Are all the materials of a pattern among these?
create or replace function public.mats_cover(p_inputs jsonb, p_mats text[]) returns boolean language sql immutable set search_path = public as $$
  select not exists (select 1 from jsonb_object_keys(p_inputs) k where k <> all(p_mats))
$$;

-- Every material the hero can come by. With p_held, what is in the Resource Bag counts too.
create or replace function public.mats_reachable(cid uuid, p_held boolean default false) returns text[] language plpgsql stable set search_path = public as $$
declare lands text[] := public.lands_known(cid); have text[]; more text[];
begin
  with z as materialized (   -- a dungeon floor counts only once the hero has been down to it
    select z.id, z.gather, z.gather_tier, r.continent
      from public.zones z join public.regions r on r.id = z.region join public.characters c on c.id = cid
     where z.region = any(lands) and (z.dungeon is null or z.id = any(c.discovered))),
  foes as materialized (
    select distinct coalesce(m.kin, 'folk') kin, public.monster_is_magical(m.dmg_type) magical,
           coalesce(case z.continent when 'whalefall' then 16 when 'sunless' then 17 when 'worldsend' then 18 end,
                    public.level_tier(least(coalesce(m.level, 1), 74))) tier   -- as foe_tier has it
      from z join public.monsters m on m.zone_id = z.id and m.kind in ('normal', 'aggressive'))
  select coalesce(array_agg(distinct x.id), '{}') into have from (
    select case z.gather when 'mine' then 'ore' when 'forest' then 'wood' else 'herb' end || '_' || public.mat_no(z.gather_tier) id
      from z where z.gather in ('mine', 'forest', 'herbs')
    union all
    select 'gem_' || public.mat_no(z.gather_tier) from z where z.gather = 'mine'
    union all
    select s.res_kind || '_' || public.mat_no(f.tier) from foes f join public.kin_spoils s
        on s.kin = f.kin or (s.kin = 'magic' and f.magical and not exists (select 1 from public.kin_spoils e where e.kin = f.kin and e.res_kind = 'essence'))
     where s.ord = 1 or s.res_kind = 'gem'
    union all
    select cr.resource_id from public.character_resources cr where p_held and cr.character_id = cid and cr.qty > 0) x;
  loop   -- what the workshops make of it, and what they make of that
    select array_agg(distinct r.out_id) into more from public.recipes r
     where r.out_kind = 'resource' and r.prof is not null and r.out_id <> all(have) and public.mats_cover(r.inputs, have);
    exit when more is null;
    have := have || more;
  end loop;
  return have;
end $$;

create or replace function public.town_order_goods_for(p_station text, p_special boolean, p_mats text[]) returns setof public.recipes language sql stable set search_path = public as $$
  select g.* from public.town_order_goods(p_station, p_special) g where public.mats_cover(g.inputs, p_mats)
$$;

-- An order is checked once: a new one is written as checked, an older one the next time the list is opened.
alter table public.town_orders add column if not exists reach_ok boolean not null default false;

-- Takes back the open orders the hero has no way to fill and nothing toward.
create or replace function public.town_orders_cull(p_cid uuid) returns void language plpgsql set search_path = public as $$
declare mats text[];
begin
  delete from public.town_orders o using public.zones z, public.characters c, public.zones h   -- the isle, once left
   where o.character_id = p_cid and o.done_at is null and z.id = o.city and c.id = o.character_id and h.id = c.location
     and public.leg_block(h.region, z.region) is not null;
  if not exists (select 1 from public.town_orders where character_id = p_cid and done_at is null and not reach_ok) then return; end if;
  mats := public.mats_reachable(p_cid, true);
  delete from public.town_orders o using public.recipes r
   where o.character_id = p_cid and o.done_at is null and not o.reach_ok and r.id = o.recipe
     and (not public.mats_cover(r.inputs, mats) or (o.temper is not null and o.temper <> all(mats)))
     and public.town_order_have(o) = 0;
  update public.town_orders set reach_ok = true where character_id = p_cid and done_at is null and not reach_ok;
end $$;

revoke all on function public.lands_known(uuid), public.mats_cover(jsonb, text[]), public.mats_reachable(uuid, boolean),
  public.town_order_goods_for(text, boolean, text[]), public.town_orders_cull(uuid) from public, anon, authenticated;

-- A new order is picked from what can be got, and so is the temper it asks for.
select pg_temp.patch('public.town_order_roll(public.characters, text, text, integer, integer)', 'tmp text; rar text; q text; want text;',
  'mats text[] := public.mats_reachable(c.id);   /* v0431: only what the hero can get */
  tmp text; rar text; q text; want text;');
select pg_temp.patch('public.town_order_roll(public.characters, text, text, integer, integer)', 'public.town_order_goods(p_station, p_slot = 3)',
  'public.town_order_goods_for(p_station, p_slot = 3, mats)');
select pg_temp.patch('public.town_order_roll(public.characters, text, text, integer, integer)', 'and m.tier between r.tier - 2 and r.tier',
  'and m.tier between r.tier - 2 and r.tier and m.id = any(mats)');

select pg_temp.patch('public.town_order_roll(public.characters, text, text, integer, integer)', 'prof, tier, gold, xp, day)', 'prof, tier, gold, xp, day, reach_ok)');
select pg_temp.patch('public.town_order_roll(public.characters, text, text, integer, integer)', 'public.tier_xp(r.tier)))::int, public.court_day())',
  'public.tier_xp(r.tier)))::int, public.court_day(), true)');

select pg_temp.patch('public.town_orders_state()', 's := public.town_order_place(c);',
  's := public.town_order_place(c);
  perform public.town_orders_cull(c.id);   /* v0431 */');
