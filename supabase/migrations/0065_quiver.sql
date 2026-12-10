-- v0.9.8: the quiver (Arsen's update 6, point 3). Numbers are guesses to tune.
--
-- * Arrows no longer sit in your off hand. Every hero has a quiver: arrow stock by kind, with no bag
--   space used and no limit. A bow now fills both hands.
-- * Buying a "Quiver of ..." at the Fletcher, crafting one at the Workshop, buying one at auction
--   or getting one any other way adds its arrows (400, or 300 for elemental heads) to the quiver.
-- * You pick which arrows to shoot; with none picked (or the pick used up) the strongest kind you
--   can use is nocked. Arrows still need the hero's level to shoot.
-- * Each hit with a bow uses one arrow of the kind you shot, counted when the fight ends. A bow with
--   an empty quiver hits for 60%, as before.
-- * Quivers already owned (worn or in bags) are emptied into the quiver, arrows left included.

create table if not exists public.character_arrows (
  character_id uuid not null references public.characters(id) on delete cascade,
  item_id      text not null references public.item_templates(id),
  qty          int  not null default 0 check (qty >= 0),
  primary key (character_id, item_id)
);
alter table public.character_arrows enable row level security;
drop policy if exists "own arrows" on public.character_arrows;
create policy "own arrows" on public.character_arrows for select to authenticated
  using (character_id in (select id from public.characters where user_id = auth.uid()));
grant select on public.character_arrows to authenticated;

alter table public.characters add column if not exists arrow_pick text references public.item_templates(id) on delete set null;

create or replace function public.arrows_add(cid uuid, p_item text, p_n int) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_n is null or p_n = 0 then return; end if;
  insert into public.character_arrows (character_id, item_id, qty) values (cid, p_item, greatest(0, p_n))
  on conflict (character_id, item_id) do update set qty = greatest(0, least(2000000000, character_arrows.qty::bigint + p_n))::int;
end $$;

-- Any quiver that would land in the bag goes into the quiver instead.
create or replace function public.inventory_to_quiver() returns trigger
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  select ammo into n from public.item_templates where id = new.item_id and slot = 'arrows';
  if n is null then return new; end if;
  perform public.arrows_add(new.character_id, new.item_id, coalesce(new.durability, n));
  return null;
end $$;
drop trigger if exists inventory_a_quiver on public.inventory;
create trigger inventory_a_quiver before insert on public.inventory
  for each row execute function public.inventory_to_quiver();

-- Quivers already owned go into the quiver.
insert into public.character_arrows (character_id, item_id, qty)
select i.character_id, i.item_id, least(2000000000, sum(greatest(0, coalesce(i.durability, t.ammo))))::int
  from public.inventory i join public.item_templates t on t.id = i.item_id
 where t.slot = 'arrows'
 group by 1, 2
on conflict (character_id, item_id) do update set qty = least(2000000000, character_arrows.qty::bigint + excluded.qty)::int;
delete from public.inventory i using public.item_templates t where t.id = i.item_id and t.slot = 'arrows';

-- The arrows a hero shoots now: the pick if there are any left, else the strongest usable kind.
create or replace function public.arrow_current(cid uuid)
returns table (item_id text, atk numeric, atk_type text, qty int)
language sql stable security definer set search_path = public as $$
  select a.item_id, t.atk::numeric, t.atk_type, a.qty
    from public.character_arrows a
    join public.item_templates t on t.id = a.item_id
    join public.characters c on c.id = a.character_id
   where a.character_id = cid and a.qty > 0 and t.min_level <= c.level
   order by (a.item_id = c.arrow_pick) desc, t.atk desc, t.min_level desc
   limit 1
$$;

create or replace function public.set_arrows(p_item text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); t public.item_templates;
begin
  if c.id is null then raise exception 'No hero'; end if;
  if exists (select 1 from public.battles where character_id = c.id and status = 'active') then
    raise exception 'Finish your fight first';
  end if;
  if p_item is not null then
    select * into t from public.item_templates where id = p_item and slot = 'arrows';
    if t.id is null then raise exception 'Those are not arrows'; end if;
    if t.min_level > c.level then raise exception 'You need level % for %', t.min_level, t.name; end if;
  end if;
  update public.characters set arrow_pick = p_item where id = c.id;
end $$;
revoke execute on function public.set_arrows(text) from public, anon;
grant execute on function public.set_arrows(text) to authenticated;

create or replace function public.gear_info(cid uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  r record; titan boolean := public.has_titan_grip(cid);
  offs numeric[] := '{}'; two_n int := 0; magic_n int := 0; grims numeric[] := '{}';
  raw numeric := 0; extra numeric := 0; sp numeric := 0; bow numeric; arrows numeric; arrows_left int; arrow_type text; arrow_id text; q record;
  crit numeric := 0; dbl numeric := 0; dodge numeric := 0; pierce numeric := 0; stun numeric := 0;
  smult numeric := 1; reach int := 1; atk numeric := 0; spell numeric; grip text; atype text := 'physical';
  n_robe int; n_light int; n_medium int; n_heavy int;
begin
  for r in
    select t.slot, t.wtype, t.atk_type, t.spell_power * i.quality_mult as sp, i.durability,
           round(t.atk * i.quality_mult) + coalesce((i.bonus ->> 'atk')::numeric, 0) as eff,
           w.hands, coalesce(w.offensive, false) as offensive, coalesce(w.magic, false) as magic,
           coalesce(w.crit, 0) as crit, coalesce(w.dbl, 0) as dbl, coalesce(w.dodge, 0) as dodge,
           coalesce(w.pierce, 0) as pierce, coalesce(w.stun, 0) as stun, coalesce(w.speed_mult, 1) as speed_mult,
           coalesce(w.reach, 1) as reach
      from public.inventory i join public.item_templates t on t.id = i.item_id
      left join public.weapon_types w on w.id = t.wtype
     where i.character_id = cid and i.equip_slot in ('hand1','hand2') and coalesce(i.durability, 1) > 0
  loop
    raw := raw + r.eff;
    if r.slot = 'arrows' then
      arrows := r.eff; arrow_type := r.atk_type; arrows_left := r.durability;
    elsif r.offensive then
      offs := offs || r.eff;
      if r.hands = 2 then two_n := two_n + 1; end if;
      if r.magic then magic_n := magic_n + 1; end if;
      if r.wtype = 'bow' then bow := r.eff; end if;
      crit := greatest(crit, r.crit); dbl := greatest(dbl, r.dbl); dodge := greatest(dodge, r.dodge);
      pierce := greatest(pierce, r.pierce); stun := greatest(stun, r.stun);
      smult := least(smult, r.speed_mult); reach := greatest(reach, r.reach);
      sp := sp + r.sp;
    elsif r.wtype = 'grimoire' then
      grims := grims || r.sp; extra := extra + r.eff;
    else
      extra := extra + r.eff;
    end if;
  end loop;

  -- v0.9.8: arrows come from the quiver, not the other hand.
  if bow is not null then
    select * into q from public.arrow_current(cid);
    if q.item_id is not null then
      arrow_id := q.item_id; arrows := q.atk; arrow_type := q.atk_type; arrows_left := q.qty; raw := raw + q.atk;
    else
      arrows := null; arrows_left := 0;
    end if;
    if arrows is null then atk := round(bow * 0.6); grip := 'bow_empty';
    else atk := bow + arrows; grip := 'bow'; atype := coalesce(arrow_type, 'physical'); end if;
  elsif cardinality(offs) = 2 then
    if two_n = 2 then atk := (offs[1] + offs[2]) / 2 * 1.35; smult := smult * 0.9; grip := 'titan';
    else atk := (offs[1] + offs[2]) / 2 * 1.05; grip := 'dual'; end if;
    if magic_n = 2 then atype := 'arcane'; end if;
  elsif cardinality(offs) = 1 then
    atk := offs[1]; grip := case when two_n = 1 then 'two' else 'one' end;
    if magic_n = 1 then atype := 'arcane'; end if;
  else
    grip := 'none';
  end if;

  if cardinality(grims) = 2 then spell := (grims[1] + grims[2]) / 2 * 1.3; grip := 'grimoires';
  else spell := sp + coalesce(grims[1], 0);
       if cardinality(grims) = 1 and grip in ('one','none') then grip := grip || '_grimoire'; end if;
  end if;

  select count(*) filter (where t.armor_type = 'robe'), count(*) filter (where t.armor_type = 'light'),
         count(*) filter (where t.armor_type = 'medium'), count(*) filter (where t.armor_type = 'heavy')
    into n_robe, n_light, n_medium, n_heavy
    from public.inventory i join public.item_templates t on t.id = i.item_id
   where i.character_id = cid and i.equip_slot is not null and t.armor_type is not null and coalesce(i.durability, 1) > 0;

  return jsonb_build_object(
    'grip', grip, 'titan', titan, 'no_attack', grip = 'grimoires',
    'raw_atk', raw, 'atk', round(atk + extra), 'atk_type', atype,
    'spell_bonus', round(spell + 0.02 * n_robe, 3),
    'crit', crit, 'double', dbl, 'dodge', dodge + 0.006 * n_light - 0.005 * n_heavy,
    'pierce', pierce, 'stun', stun, 'reach', reach,
    'speed_mult', smult, 'speed_add', -0.02 * n_heavy, 'hp_pct', 0.01 * n_medium,
    'arrows', arrows_left, 'arrow_id', arrow_id,
    'armor', jsonb_build_object('robe', n_robe, 'light', n_light, 'medium', n_medium, 'heavy', n_heavy));
end $$;

-- Arrows are used up from the quiver: one per hit, of the kind shot, when a fight ends.
create or replace function public.battle_use_arrows() returns trigger
language plpgsql security definer set search_path = public as $$
declare aid text := new.hero -> 'gear' ->> 'arrow_id';
begin
  if old.status = 'active' and new.status <> 'active' and new.hits > 0
     and coalesce(new.hero -> 'gear' ->> 'grip', '') = 'bow' and aid is not null then
    update public.character_arrows set qty = greatest(0, qty - new.hits)
     where character_id = new.character_id and item_id = aid;
  end if;
  return null;
end $$;

-- Buying and crafting quivers needs no bag space.
do $$
declare src text; a text; b text;
begin
  src := pg_get_functiondef('public.buy_item_untaxed(text,integer)'::regprocedure);
  a := 'if public.bag_used(c.id) + n > public.bag_capacity(c.id) then';
  b := 'if t.slot <> ''arrows'' and public.bag_used(c.id) + n > public.bag_capacity(c.id) then';
  if position(b in src) = 0 then
    if position(a in src) = 0 then raise exception 'buy_item_untaxed changed: patch by hand'; end if;
    execute replace(src, a, b);
  end if;
  src := pg_get_functiondef('public.craft_untaxed(text,integer)'::regprocedure);
  a := 'if r.out_kind = ''item'' and public.bag_used(c.id) + n > public.bag_capacity(c.id) then';
  b := 'if r.out_kind = ''item'' and r.kind <> ''ammo'' and public.bag_used(c.id) + n > public.bag_capacity(c.id) then';
  if position(b in src) = 0 then
    if position(a in src) = 0 then raise exception 'craft_untaxed changed: patch by hand'; end if;
    execute replace(src, a, b);
  end if;
end $$;

-- The quiver in the hero's state.
do $$
begin
  if not exists (select 1 from pg_proc where proname = 'get_my_state_v096') then
    alter function public.get_my_state() rename to get_my_state_v096;
  end if;
end $$;
create or replace function public.get_my_state() returns json
language plpgsql stable security definer set search_path = public as $$
declare s json; c public.characters;
begin
  s := public.get_my_state_v096();
  if s is null then return null; end if;
  c := public.my_character();
  return (s::jsonb || jsonb_build_object(
    'quiver', coalesce((select jsonb_agg(jsonb_build_object('id', a.item_id, 'qty', a.qty) order by t.min_level, t.id)
                          from public.character_arrows a join public.item_templates t on t.id = a.item_id
                         where a.character_id = c.id and a.qty > 0), '[]'::jsonb),
    'arrow_pick', c.arrow_pick))::json;
end $$;
revoke execute on function public.get_my_state_v096() from public, anon, authenticated;
grant execute on function public.get_my_state() to authenticated;
revoke execute on function public.arrows_add(uuid, text, int), public.arrow_current(uuid), public.inventory_to_quiver()
  from public, anon, authenticated;
