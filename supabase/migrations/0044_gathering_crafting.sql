-- v0.6.2: resources, gathering and crafting (Arsen's ask, stage 8 of the big overhaul).
-- All numbers are guesses to tune.
--
-- * A Resource Bag (separate from the item bag) holds up to 10,000 units of raw and worked materials.
-- * 7 tiers of ore, gems, wood, herbs and hides, and 4 worked materials (ingots, planks, leather, cut gems).
--   Tier follows the land's level: 1 (lv 1-4), 2 (5-9), 3 (10-14), 4 (15-19), 5 (20-24), 6 (25-29), 7 (30+).
-- * Gathering places: every open land has two (a mine, a timberwood or an herb glade, by its terrain), a
--   short path from the land's entry. Hearthmoor Vale has all three. They show on the World map.
-- * Gathering takes a while (20 s + 5 s per tier) and can be repeated up to 50 times, offline too.
--   Freedom: you may try anywhere with any tool, or none. A pickaxe (mines), woodaxe (timber) or sickle
--   (herbs) of the place's tier or better gives a fair chance; a better tool, a better chance and bigger
--   hauls; the wrong tool counts as two tiers lower; bare hands are a long shot. Mines sometimes give gems.
-- * Tools are items in your bag (not worn); the best one you can use is taken. They need Strength
--   (pickaxe, woodaxe) or Agility (sickle) by tier. Copper and iron tools are sold by the Weaponsmith;
--   the rest are crafted.
-- * Monsters drop materials: beasts and brutes (physical, poison) leave hides (35%), elemental and magic
--   ones leave gems (25%), of their level's tier.
-- * The Workshop in Hearthmoor (Tilda Brandt) works materials, makes tools, medicine and every kind of
--   Market gear. Crafted gear rolls quality and rarity like a drop, so it can beat the plain shop pieces.
-- * The Arcane curios buys raw and worked materials at their value.

-- ---------------------------------------------------------------------------
-- Resources
-- ---------------------------------------------------------------------------

create table public.resources (
  id    text primary key,
  name  text not null,
  kind  text not null check (kind in ('ore','gem','wood','herb','hide','ingot','cutgem','plank','leather')),
  tier  int  not null check (tier between 1 and 7),
  value int  not null,
  sort  int  not null default 0
);

insert into public.resources (id, name, kind, tier, value, sort)
select k.kind || '_' || t.n, k.names[t.n], k.kind, t.n, (k.base * power(2, t.n - 1))::int, k.ord * 10 + t.n
  from generate_series(1, 7) t(n)
  cross join (values
    ('ore', 1, 2, array['Copper Ore','Iron Ore','Silver Ore','Blackiron Ore','Starsilver Ore','Emberite Ore','Thornheart Ore']),
    ('gem', 2, 4, array['Rough Quartz','Amber','Jade','Garnet','Sapphire','Moonstone','Briar Diamond']),
    ('wood', 3, 2, array['Birch Log','Oak Log','Ash Log','Yew Log','Ironwood Log','Emberpine Log','Elderthorn Log']),
    ('herb', 4, 2, array['Meadowsweet','Bloodmoss','Fen Lily','Ashbloom','Frostleaf','Stormroot','Thornrose']),
    ('hide', 5, 2, array['Scrap Hide','Light Hide','Tough Hide','Heavy Hide','Scaled Hide','Drake Hide','Thornbeast Hide']),
    ('ingot', 6, 8, array['Copper Ingot','Iron Ingot','Silver Ingot','Blackiron Ingot','Starsilver Ingot','Emberite Ingot','Thornheart Ingot']),
    ('cutgem', 7, 10, array['Cut Quartz','Cut Amber','Cut Jade','Cut Garnet','Cut Sapphire','Cut Moonstone','Cut Briar Diamond']),
    ('plank', 8, 8, array['Birch Plank','Oak Plank','Ash Plank','Yew Plank','Ironwood Plank','Emberpine Plank','Elderthorn Plank']),
    ('leather', 9, 8, array['Scrap Leather','Light Leather','Tough Leather','Heavy Leather','Scaled Leather','Drake Leather','Thornbeast Leather'])
  ) k(kind, ord, base, names);

create table public.character_resources (
  character_id uuid not null references public.characters(id) on delete cascade,
  resource_id  text not null references public.resources(id),
  qty          int  not null default 0 check (qty >= 0),
  primary key (character_id, resource_id)
);

alter table public.resources enable row level security;
alter table public.character_resources enable row level security;
create policy "content is public" on public.resources for select using (true);
create policy "own resources" on public.character_resources for select to authenticated
  using (character_id in (select id from public.characters where user_id = auth.uid()));
grant select on public.resources to anon, authenticated;
grant select on public.character_resources to authenticated;

create or replace function public.res_cap() returns int language sql immutable as $$ select 10000 $$;
create or replace function public.res_used(cid uuid) returns int
language sql stable security definer set search_path = public as $$
  select coalesce(sum(qty), 0)::int from public.character_resources where character_id = cid
$$;
-- Adds what fits in the Resource Bag, returns how many went in.
create or replace function public.res_add(cid uuid, p_res text, p_qty int) returns int
language plpgsql security definer set search_path = public as $$
declare n int := least(greatest(p_qty, 0), public.res_cap() - public.res_used(cid));
begin
  if n <= 0 then return 0; end if;
  insert into public.character_resources (character_id, resource_id, qty) values (cid, p_res, n)
  on conflict (character_id, resource_id) do update set qty = character_resources.qty + n;
  return n;
end $$;
create or replace function public.res_take(cid uuid, p_res text, p_qty int) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.character_resources set qty = qty - p_qty where character_id = cid and resource_id = p_res and qty >= p_qty;
  if not found then raise exception 'You need % × %', p_qty, (select name from public.resources where id = p_res); end if;
  delete from public.character_resources where character_id = cid and qty = 0;
end $$;
create or replace function public.level_tier(p_level int) returns int language sql immutable as $$
  select 1 + (p_level >= 5)::int + (p_level >= 10)::int + (p_level >= 15)::int + (p_level >= 20)::int + (p_level >= 25)::int + (p_level >= 30)::int
$$;

-- ---------------------------------------------------------------------------
-- Gathering places
-- ---------------------------------------------------------------------------

alter table public.zones add column gather text check (gather in ('mine', 'forest', 'herbs'));
alter table public.zones add column gather_tier int;

with lands as (
  select r.*, case
      when r.terrain in ('highland','crystal','ash','cavern','storm','volcano','ice','desert','mountain') then 'mine'
      when r.terrain in ('fen','fungal','fog') then 'herbs'
      else 'forest' end as k1,
    row_number() over (order by r.id) as rn
    from public.regions r where r.open and not coalesce(r.water, false) and r.entry is not null
), spots as (
  select l.*, k1 as kind, 1 as n from lands l
  union all
  select l.*, (array['forest','herbs','mine'])[1 + (l.rn + case l.k1 when 'forest' then 1 when 'herbs' then 2 else 0 end) % 3], 2 from lands l
  union all
  -- Hearthmoor Vale has all three
  select l.*, 'mine', 3 from lands l where l.id = 'hearthmoor_vale'
)
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, gather, gather_tier)
select distinct on (s.id, s.kind) 'g_' || s.kind || '_' || s.id,
       regexp_replace(s.name, '^The ', '') || ' ' || case s.kind when 'mine' then 'Diggings' when 'forest' then 'Timberwood' else 'Herb Glade' end,
       case s.kind
         when 'mine' then 'Old workings in the rock. Bring a pickaxe; ore and sometimes gems wait inside.'
         when 'forest' then 'Tall timber, good for planks and hafts. Bring a woodaxe.'
         else 'Herbs grow thick here between the thorns. Bring a sickle.' end,
       s.min_level, 60, 3000 + s.n, false, s.id, s.kind, public.level_tier(s.min_level)
  from spots s
 where s.n < 3 or s.kind = 'mine'
on conflict (id) do nothing;

insert into public.zone_paths (a, b, seconds)
select r.entry, z.id, 75 from public.zones z join public.regions r on r.id = z.region
 where z.gather is not null and not exists (select 1 from public.zone_paths p where (p.a = r.entry and p.b = z.id) or (p.b = r.entry and p.a = z.id));

-- ---------------------------------------------------------------------------
-- Tools
-- ---------------------------------------------------------------------------

alter table public.item_templates drop constraint item_templates_slot_check;
alter table public.item_templates add constraint item_templates_slot_check check (slot in
  ('weapon','shield','arrows','head','shoulders','chest','hands','legs','feet','ring','necklace','artifact','backpack','tome','belt','mount','tool'));
alter table public.item_templates add column tool_kind text check (tool_kind in ('pick', 'axe', 'sickle'));
alter table public.item_templates add column tool_tier int;

insert into public.item_templates (id, name, slot, rarity, min_level, value, flavor, tool_kind, tool_tier, req_str, req_agi)
select 'tool_' || k.kind || '_' || t.n,
       (array['Copper','Iron','Silver','Blackiron','Starsilver','Emberite','Thornheart'])[t.n] || ' ' || k.label,
       'tool', 'common', 1, (12 * power(2, t.n - 1))::int, k.flavor, k.kind, t.n,
       case when k.kind = 'sickle' then 0 else k.req * (t.n - 1) end,
       case when k.kind = 'sickle' then k.req * (t.n - 1) else 0 end
  from generate_series(1, 7) t(n)
  cross join (values ('pick', 'Pickaxe', 6, 'For ore and gems. Swing from the hips.'),
                     ('axe', 'Woodaxe', 5, 'For timber. Mind your feet.'),
                     ('sickle', 'Sickle', 5, 'For herbs. A quick wrist does more than a strong arm.')) k(kind, label, req, flavor)
on conflict (id) do nothing;

create or replace function public.equip_slots_for(p_slot text) returns text[]
language sql immutable as $$
  select case p_slot
    when 'weapon' then array['hand1','hand2']
    when 'shield' then array['hand2','hand1']
    when 'arrows' then array['hand2','hand1']
    when 'ring' then array['ring1','ring2']
    when 'tome' then array[]::text[]
    when 'tool' then array[]::text[]
    else array[p_slot] end
$$;

-- Tools sold at the Weaponsmith: copper and iron. Better ones are crafted.
insert into public.shop_stock (npc, item_id, price)
select 'weaponsmith', id, value * 3 from public.item_templates where slot = 'tool' and tool_tier <= 2
on conflict do nothing;

-- Best gathering tool a hero can use for this kind of place (the wrong kind of tool counts 2 tiers lower).
create or replace function public.gather_tool(cid uuid, p_kind text) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce((
    select jsonb_build_object('name', t.name, 'tier', case when t.tool_kind = p_kind then t.tool_tier else t.tool_tier - 2 end,
                              'right', t.tool_kind = p_kind)
      from public.inventory i join public.item_templates t on t.id = i.item_id
      join public.characters c on c.id = i.character_id
      cross join lateral public.char_stats(cid) cs
     where i.character_id = cid and t.slot = 'tool'
       and cs.str >= t.req_str and cs.agi >= t.req_agi
     order by case when t.tool_kind = p_kind then t.tool_tier else t.tool_tier - 2 end desc
     limit 1), jsonb_build_object('name', 'your bare hands', 'tier', 0, 'right', false))
$$;
create or replace function public.gather_kind_tool(p_gather text) returns text language sql immutable as $$
  select case p_gather when 'mine' then 'pick' when 'forest' then 'axe' else 'sickle' end
$$;
create or replace function public.gather_secs(p_tier int) returns int language sql immutable as $$ select 20 + 5 * p_tier $$;
create or replace function public.gather_chance(p_tool int, p_tier int) returns numeric language sql immutable as $$
  select least(0.95, greatest(0.05, 0.30 + 0.2 * (p_tool - p_tier) + case when p_tool > 0 then 0.25 else 0 end))
$$;

alter table public.characters drop constraint characters_action_check;
alter table public.characters add constraint characters_action_check check (action in ('hunt', 'fight', 'travel', 'walk', 'gather'));
alter table public.characters add column gather_left int;

create or replace function public.gather_begin(cid uuid, p_at timestamptz) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare z public.zones; c public.characters; ends timestamptz;
begin
  select * into c from public.characters where id = cid;
  select * into z from public.zones where id = c.location;
  ends := p_at + make_interval(secs => public.gather_secs(z.gather_tier));
  update public.characters set action = 'gather', action_zone = z.id, action_started_at = p_at, action_ends_at = ends where id = cid;
  return ends;
end $$;

create or replace function public.gather(p_times int default 1) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare c public.characters; z public.zones; ends timestamptz;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.auto_monster is not null then raise exception 'Stop auto-combat first'; end if;
  if c.action is not null then raise exception 'You are busy'; end if;
  select * into z from public.zones where id = c.location;
  if z.gather is null then raise exception 'There is nothing to gather here'; end if;
  if public.res_used(c.id) >= public.res_cap() then raise exception 'Your Resource Bag is full'; end if;
  if public.current_hp(c.id) < 1 then raise exception 'You are too wounded. Rest a moment.'; end if;
  ends := public.gather_begin(c.id, now());
  update public.characters set gather_left = greatest(1, least(50, coalesce(p_times, 1))) - 1 where id = c.id;
  return ends;
end $$;

create or replace function public.gather_stop() returns void
language sql security definer set search_path = public as $$
  update public.characters set action = null, action_zone = null, action_started_at = null, action_ends_at = null, gather_left = null
   where user_id = auth.uid() and action = 'gather'
$$;

-- One gathering attempt is done. Returns true when another one started.
create or replace function public.gather_finish(cid uuid) returns boolean
language plpgsql security definer set search_path = public as $$
declare c public.characters; z public.zones; tool jsonb; tt int; p numeric; n int; got int; gem int := 0; rk text; at timestamptz;
begin
  select * into c from public.characters where id = cid;
  select * into z from public.zones where id = c.action_zone;
  at := c.action_ends_at;
  update public.characters set action = null, action_zone = null, action_started_at = null, action_ends_at = null where id = cid;
  if z.gather is null then return false; end if;
  tool := public.gather_tool(cid, public.gather_kind_tool(z.gather));
  tt := (tool ->> 'tier')::int;
  p := public.gather_chance(tt, z.gather_tier);
  rk := case z.gather when 'mine' then 'ore' when 'forest' then 'wood' else 'herb' end;
  if random() < p then
    n := 1 + floor(random() * (1 + greatest(0, tt - z.gather_tier)))::int;
    got := public.res_add(cid, rk || '_' || z.gather_tier, n);
    if z.gather = 'mine' and random() < 0.15 then gem := public.res_add(cid, 'gem_' || z.gather_tier, 1); end if;
    if c.gather_left is null or c.gather_left = 0 then
      perform public.write_log(cid, 'loot', format('You gather %s × %s%s with %s.', got,
        (select name from public.resources where id = rk || '_' || z.gather_tier),
        case when gem > 0 then format(' and a %s', (select name from public.resources where id = 'gem_' || z.gather_tier)) else '' end,
        tool ->> 'name'));
    end if;
  elsif c.gather_left is null or c.gather_left = 0 then
    perform public.write_log(cid, 'info', format('You come away empty-handed (%s%% chance with %s).', round(p * 100), tool ->> 'name'));
  end if;
  if coalesce(c.gather_left, 0) > 0 and public.res_used(cid) < public.res_cap() then
    update public.characters set gather_left = gather_left - 1 where id = cid;
    perform public.gather_begin(cid, at);
    return true;
  end if;
  update public.characters set gather_left = null where id = cid;
  return false;
end $$;

-- sync: finish gathering attempts that are due (a run of them while offline too).
create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $p$
declare src text := pg_get_functiondef(fn);
begin
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $p$;

select pg_temp.patch('public.sync_core()'::regprocedure,
  $a$    elsif c.action = 'hunt' and c.auto_monster is null then$a$,
  $b$    elsif c.action = 'gather' and now() >= c.action_ends_at then
      if not public.gather_finish(c.id) then
        if c.gather_left is not null and c.gather_left > 0 then
          perform public.write_log(c.id, 'info', 'Your Resource Bag is full. You stop gathering.');
        elsif c.gather_left = 0 then
          perform public.write_log(c.id, 'loot', 'You finish gathering.');
        end if;
      end if;

    elsif c.action = 'hunt' and c.auto_monster is null then$b$);

-- ---------------------------------------------------------------------------
-- Monster drops
-- ---------------------------------------------------------------------------

create or replace function public.battle_material_drop() returns trigger
language plpgsql security definer set search_path = public as $$
declare rid text; tier int;
begin
  if old.status <> 'active' or new.status <> 'won' or new.settlement_id is not null then return new; end if;
  tier := public.level_tier(coalesce(new.monster_level, 1));
  if coalesce(new.m_dmg_type, 'physical') in ('physical', 'poison') then
    if random() < 0.35 then rid := 'hide_' || tier; end if;
  elsif random() < 0.25 then
    rid := 'gem_' || tier;
  end if;
  if rid is not null and public.res_add(new.character_id, rid, 1) > 0 and new.mode <> 'auto' then
    perform public.write_log(new.character_id, 'loot', format('You take %s from the %s.', (select name from public.resources where id = rid), new.monster_name));
  end if;
  return new;
end $$;
create trigger battle_material_drop after update of status on public.battles
  for each row execute function public.battle_material_drop();

-- ---------------------------------------------------------------------------
-- Workshop
-- ---------------------------------------------------------------------------

alter table public.city_spots drop constraint city_spots_kind_check;
alter table public.city_spots add constraint city_spots_kind_check check (kind in
  ('gate','quests','apothecary','smith','auction','trainer','guild','stable','shop','craft'));
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort)
values ('hm_workshop', 'hearthmoor', 'Workshop', 'craft', 'tilda', 'town', 10, -10,
        'Tilda Brandt''s long shed of forges, benches and vats. Bring materials; she lends you the tools.', 14)
on conflict (id) do nothing;

create table public.recipes (
  id       text primary key,
  name     text not null,
  kind     text not null check (kind in ('material', 'tool', 'medicine', 'weapon', 'armor', 'ammo')),
  out_kind text not null check (out_kind in ('resource', 'item', 'consumable')),
  out_id   text not null,
  out_qty  int  not null default 1,
  inputs   jsonb not null,       -- {"ingot_1": 3, ...}
  gold     int  not null default 0,
  tier     int  not null,
  sort     int  not null default 0
);
alter table public.recipes enable row level security;
create policy "content is public" on public.recipes for select using (true);
grant select on public.recipes to anon, authenticated;

-- Working raw materials
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort)
select 'r_' || m.out_k || '_' || t.n, (select name from public.resources where id = m.out_k || '_' || t.n), 'material', 'resource',
       m.out_k || '_' || t.n, 1, jsonb_build_object(m.in_k || '_' || t.n, m.k), 2 * t.n, t.n, 100 + m.ord * 10 + t.n
  from generate_series(1, 7) t(n)
  cross join (values ('ingot', 'ore', 3, 1), ('plank', 'wood', 3, 2), ('leather', 'hide', 3, 3), ('cutgem', 'gem', 2, 4)) m(out_k, in_k, k, ord);

-- Tools
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort)
select 'r_' || t.id, t.name, 'tool', 'item', t.id, 1,
       case t.tool_kind
         when 'pick' then jsonb_build_object('ingot_' || t.tool_tier, 3, 'plank_' || t.tool_tier, 1)
         when 'axe' then jsonb_build_object('ingot_' || t.tool_tier, 2, 'plank_' || t.tool_tier, 2)
         else jsonb_build_object('ingot_' || t.tool_tier, 2, 'leather_' || t.tool_tier, 1) end,
       t.value, t.tool_tier, 200 + t.tool_tier * 3
  from public.item_templates t where t.slot = 'tool';

-- Medicine (heal and mana potions, in the order of their level)
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort)
select 'r_' || c.id, c.name, 'medicine', 'consumable', c.id, case when n = 1 then 5 when n <= 3 then 3 else 2 end,
       case when c.slot = 'heal' then
              case when n >= 6 then jsonb_build_object('herb_' || n, 3, 'cutgem_' || n, 1) else jsonb_build_object('herb_' || n, case when n = 1 then 2 else 3 end) end
            else jsonb_build_object('herb_' || n, case when n = 1 then 1 else 2 end, 'gem_' || n, 1) end,
       greatest(1, c.price / 2), n, 300 + c.sort
  from (select c.*, row_number() over (partition by c.slot order by c.min_level) n from public.consumables c) c;

-- Market gear: every shop weapon, shield, armor piece and quiver
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort)
select 'r_' || t.id, t.name,
       case when t.slot = 'arrows' then 'ammo' when t.slot = 'weapon' then 'weapon' else 'armor' end, 'item', t.id, 1,
       case
         when t.slot = 'arrows' then jsonb_build_object('plank_' || q.n, 2, 'ingot_' || q.n, 1)
         when t.slot = 'shield' then jsonb_build_object('ingot_' || q.n, 3, 'plank_' || q.n, 2)
         when t.wtype in ('slash1','pierce1','blunt1','pole1') then jsonb_build_object('ingot_' || q.n, 3, 'plank_' || q.n, 1)
         when t.wtype in ('slash2','pierce2','blunt2','pole2') then jsonb_build_object('ingot_' || q.n, 5, 'plank_' || q.n, 2)
         when t.wtype = 'qstaff' then jsonb_build_object('plank_' || q.n, 4, 'leather_' || q.n, 1)
         when t.wtype = 'bow' then jsonb_build_object('plank_' || q.n, 3, 'leather_' || q.n, 1)
         when t.wtype = 'wand' then jsonb_build_object('plank_' || q.n, 2, 'cutgem_' || q.n, 1)
         when t.wtype = 'staff' then jsonb_build_object('plank_' || q.n, 3, 'cutgem_' || q.n, 2)
         when t.wtype = 'grimoire' then jsonb_build_object('leather_' || q.n, 3, 'cutgem_' || q.n, 1)
         when t.armor_type = 'robe' then jsonb_build_object('herb_' || q.n, 4, 'cutgem_' || q.n, 1)
         when t.armor_type = 'light' then jsonb_build_object('leather_' || q.n, 3)
         when t.armor_type = 'medium' then jsonb_build_object('leather_' || q.n, 3, 'ingot_' || q.n, 2)
         else jsonb_build_object('ingot_' || q.n, 5) end,
       t.value, q.n, case when t.slot = 'weapon' then 400 when t.slot = 'arrows' then 600 else 500 end + q.n
  from public.item_templates t
  cross join lateral (select public.level_tier(t.min_level) n) q
 where t.id in (select item_id from public.shop_stock where npc in ('weaponsmith', 'armorer', 'fletcher', 'curios'))
   and t.slot <> 'tool';

create or replace function public.craft(p_recipe text, p_times int default 1) returns int
language plpgsql security definer set search_path = public as $$
declare c public.characters; r public.recipes; n int := greatest(1, least(20, coalesce(p_times, 1))); k text; v int; have int;
  v_carry int; held int;
begin
  c := public.city_require('craft', 'tilda');
  select * into r from public.recipes where id = p_recipe;
  if r.id is null then raise exception 'Tilda has no pattern for that'; end if;
  for k, v in select key, value::int from jsonb_each_text(r.inputs) loop
    select coalesce(sum(qty), 0) into have from public.character_resources where character_id = c.id and resource_id = k;
    if have < v * n then
      raise exception 'You need % × % (you have %)', v * n, (select name from public.resources where id = k), have;
    end if;
  end loop;
  if c.gold < r.gold::bigint * n then raise exception 'Tilda asks % gold for the work. You have %', r.gold * n, c.gold; end if;
  if r.out_kind = 'item' and public.bag_used(c.id) + n > public.bag_capacity(c.id) then raise exception 'Your bag is full'; end if;
  if r.out_kind = 'consumable' then
    select b.carry into v_carry from public.belt_stats(c.id) b;
    select coalesce(sum(qty), 0) into held from public.character_consumables where character_id = c.id and consumable_id = r.out_id;
    if held + r.out_qty * n > v_carry and not exists (select 1 from public.admins a where a.user_id = c.user_id) then
      raise exception 'Your pouch holds % of those (you have %)', v_carry, held;
    end if;
  end if;
  for k, v in select key, value::int from jsonb_each_text(r.inputs) loop
    perform public.res_take(c.id, k, v * n);
  end loop;
  update public.characters set gold = gold - r.gold::bigint * n where id = c.id;
  if r.out_kind = 'resource' then
    perform public.res_add(c.id, r.out_id, r.out_qty * n);
  elsif r.out_kind = 'consumable' then
    insert into public.character_consumables (character_id, consumable_id, qty) values (c.id, r.out_id, r.out_qty * n)
    on conflict (character_id, consumable_id) do update set qty = character_consumables.qty + r.out_qty * n;
  else
    for v in 1 .. n loop perform public.roll_item(c.id, r.out_id); end loop;
  end if;
  perform public.write_log(c.id, 'loot', format('You make %s%s at the Workshop.',
    case when r.out_qty * n > 1 then (r.out_qty * n) || ' × ' else '' end, r.name));
  return r.out_qty * n;
end $$;

-- Selling materials at the Arcane curios
create or replace function public.sell_resource(p_res text, p_qty int) returns bigint
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.city_require('shop', 'curios'); r public.resources; n int := greatest(1, coalesce(p_qty, 1)); g bigint;
begin
  select * into r from public.resources where id = p_res;
  if r.id is null then raise exception 'Unknown material'; end if;
  perform public.res_take(c.id, r.id, n);
  g := r.value::bigint * n;
  update public.characters set gold = gold + g where id = c.id;
  perform public.write_log(c.id, 'info', format('You sell %s × %s for %s gold.', n, r.name, g));
  return g;
end $$;

-- State: the Resource Bag and the gathering odds where you stand.
select pg_temp.patch('public.get_my_state()'::regprocedure,
  $a$  return (s::jsonb || jsonb_build_object('mana', public.current_mana(c.id),$a$,
  $b$  return (s::jsonb || jsonb_build_object(
                                         'resources', (select coalesce(jsonb_object_agg(resource_id, qty), '{}'::jsonb)
                                                         from public.character_resources where character_id = c.id),
                                         'res_cap', public.res_cap(),
                                         'gather', (select jsonb_build_object('kind', z.gather, 'tier', z.gather_tier,
                                                      'secs', public.gather_secs(z.gather_tier),
                                                      'tool', public.gather_tool(c.id, public.gather_kind_tool(z.gather)),
                                                      'chance', public.gather_chance((public.gather_tool(c.id, public.gather_kind_tool(z.gather)) ->> 'tier')::int, z.gather_tier))
                                                      from public.zones z where z.id = c.location and z.gather is not null),
                                         'mana', public.current_mana(c.id),$b$);

revoke execute on function public.res_used(uuid), public.res_add(uuid, text, int), public.res_take(uuid, text, int),
  public.gather_tool(uuid, text), public.gather_begin(uuid, timestamptz), public.gather_finish(uuid), public.battle_material_drop()
  from public, anon, authenticated;
revoke execute on function public.gather(int), public.gather_stop(), public.craft(text, int), public.sell_resource(text, int) from public, anon;
grant execute on function public.gather(int), public.gather_stop(), public.craft(text, int), public.sell_resource(text, int) to authenticated;

select public.system_chat('Gathering and crafting are here: every land has mines, timberwoods or herb glades, monsters leave hides and gems, and Tilda Brandt''s Workshop in Hearthmoor turns them into tools, medicine and gear.');
