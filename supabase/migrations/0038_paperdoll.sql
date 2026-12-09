-- v0.5.6: the hero's equipment becomes a paper doll (Arsen's ask, stage 2 of the big overhaul).
--
-- * Armor is split by body part: head, shoulders, chest, hands, legs, feet. Old 'armor' items
--   become chest pieces (helmets and shields get their own slots), old 'trinket' items become
--   rings, necklaces, artifacts or head/hand pieces by what they are.
-- * Accessory slots: 2 rings, 1 necklace, 1 artifact.
-- * Two hand slots: hand1 (main hand) and hand2 (off hand). For now weapons go in the main hand
--   and shields in the off hand; dual wielding and two-handed weapons come with stage 3.
-- * inventory.equip_slot says WHERE an item is worn (null = in the bag). inventory.equipped stays
--   and is kept in step by a trigger, so every older function that reads or sets it still works.
-- * 36 new pieces for the new slots (head/shoulders/hands/legs/feet at 7 tiers, plus a starter ring),
--   dropped in lands of their level. All numbers are guesses for Arsen to tune.

-- ---------------------------------------------------------------------------
-- Template slots
-- ---------------------------------------------------------------------------
alter table public.item_templates drop constraint item_templates_slot_check;

update public.item_templates set slot = 'shield'
 where id in ('birchbark_shield','millstone_shield','quarry_bulwark','plate_40');
update public.item_templates set slot = 'head' where id in ('plague_mask');
update public.item_templates set slot = 'chest' where slot = 'armor';

update public.item_templates set slot = 'ring' where id in ('glowstone_ring','ring_22','ring_28','ring_34','ring_40');
update public.item_templates set slot = 'head' where id in ('briar_crown','spore_crown','crown_of_roots','sun_diadem');
update public.item_templates set slot = 'hands' where id in ('toadskin_gloves','wraithsilk_gloves','colossus_knuckle');
update public.item_templates set slot = 'necklace'
 where id in ('heartwood_charm','rat_tooth_charm','antler_charm','rootfang_tusk','cauldron_charm','tide_rosary',
              'charm_22','charm_28','thunderhead_talisman','charm_34','charm_40');
update public.item_templates set slot = 'artifact' where slot = 'trinket';
alter table public.item_templates add constraint item_templates_slot_check
  check (slot in ('weapon','shield','head','shoulders','chest','hands','legs','feet',
                  'ring','necklace','artifact','backpack','tome','belt','mount'));

-- Armor-like slots wear out and roll armor bonuses; weapons roll attack.
create or replace function public.gear_kind(p_slot text) returns text
language sql immutable as $$
  select case
    when p_slot = 'weapon' then 'weapon'
    when p_slot in ('shield','head','shoulders','chest','hands','legs','feet') then 'armor'
    when p_slot in ('ring','necklace','artifact') then 'jewel'
    else p_slot end
$$;

-- Where a template may be worn.
create or replace function public.equip_slots_for(p_slot text) returns text[]
language sql immutable as $$
  select case p_slot
    when 'weapon' then array['hand1']
    when 'shield' then array['hand2']
    when 'ring' then array['ring1','ring2']
    when 'tome' then array[]::text[]
    else array[p_slot] end
$$;

-- ---------------------------------------------------------------------------
-- inventory.equip_slot
-- ---------------------------------------------------------------------------
alter table public.inventory add column equip_slot text
  check (equip_slot in ('head','shoulders','chest','hands','legs','feet','ring1','ring2','necklace','artifact',
                        'hand1','hand2','backpack','belt','mount'));

-- Everything worn today gets its place. If a hero somehow wears two of one kind, the newest wins
-- the first place (ring2 for a second ring) and any extra goes back to the bag.
with worn as (
  select i.id, i.character_id, public.equip_slots_for(t.slot) as places,
         row_number() over (partition by i.character_id, t.slot order by i.id desc) as n
    from public.inventory i join public.item_templates t on t.id = i.item_id
   where i.equipped
)
update public.inventory i
   set equip_slot = w.places[w.n], equipped = w.places[w.n] is not null
  from worn w where w.id = i.id;

create unique index inventory_equip_slot on public.inventory (character_id, equip_slot) where equip_slot is not null;

-- Keeps equipped and equip_slot in step. Old code that sets equipped = true gets the first free
-- place for that item (or the first place, if all are taken: the unique index then refuses).
create or replace function public.inventory_equip_sync() returns trigger
language plpgsql security definer set search_path = public as $$
declare places text[]; p text;
begin
  if tg_op = 'UPDATE' and new.equip_slot is distinct from old.equip_slot then
    new.equipped := new.equip_slot is not null;
  elsif not new.equipped then
    new.equip_slot := null;
  elsif new.equip_slot is null then
    select public.equip_slots_for(t.slot) into places from public.item_templates t where t.id = new.item_id;
    foreach p in array coalesce(places, array[]::text[]) loop
      if not exists (select 1 from public.inventory o where o.character_id = new.character_id
                       and o.equip_slot = p and o.id is distinct from new.id) then
        new.equip_slot := p; exit;
      end if;
    end loop;
    new.equip_slot := coalesce(new.equip_slot, places[1]);
    if new.equip_slot is null then raise exception 'That cannot be worn'; end if;
  end if;
  return new;
end $$;

create trigger inventory_equip_sync before insert or update of equipped, equip_slot on public.inventory
  for each row execute function public.inventory_equip_sync();

-- ---------------------------------------------------------------------------
-- Equip into a chosen place
-- ---------------------------------------------------------------------------
drop function if exists public.equip_item(bigint);
create or replace function public.equip_item(p_inventory_id bigint, p_slot text default null) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; t public.item_templates; places text[]; target text; p text;
begin
  c := public.my_character();
  select it.* into t from public.inventory i join public.item_templates it on it.id = i.item_id
   where i.id = p_inventory_id and i.character_id = c.id;
  if t.id is null then raise exception 'Item not found'; end if;
  if t.slot = 'tome' then raise exception 'Tomes are read, not worn. Use one to learn a skill'; end if;
  if t.min_level > c.level then raise exception 'You need level % for that', t.min_level; end if;
  if c.action is not null then raise exception 'Finish your hunt first'; end if;
  places := public.equip_slots_for(t.slot);
  if p_slot is not null then
    if not (p_slot = any (places)) then raise exception 'That does not fit there'; end if;
    target := p_slot;
  else
    -- First empty place, else the first place (swap).
    foreach p in array places loop
      if not exists (select 1 from public.inventory where character_id = c.id and equip_slot = p) then target := p; exit; end if;
    end loop;
    target := coalesce(target, places[1]);
  end if;
  perform public.set_hp(c.id, public.current_hp(c.id));
  update public.inventory set equip_slot = null where id = p_inventory_id;
  update public.inventory set equip_slot = null where character_id = c.id and equip_slot = target;
  update public.inventory set equip_slot = target where id = p_inventory_id;
end $$;

revoke execute on function public.equip_item(bigint, text) from public, anon;
grant execute on function public.equip_item(bigint, text) to authenticated;
revoke execute on function public.inventory_equip_sync() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Older functions that named the old slots: patched in place (text replace on the live body,
-- so whatever version is live keeps everything else it has).
-- ---------------------------------------------------------------------------
create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

select pg_temp.patch('public.inventory_defaults()'::regprocedure,
  $a$(select slot from public.item_templates where id = new.item_id) in ('weapon','armor')$a$,
  $b$public.gear_kind((select slot from public.item_templates where id = new.item_id)) in ('weapon','armor')$b$);
select pg_temp.patch(p.oid::regprocedure, $a$case t.slot when 'weapon'$a$, $b$case public.gear_kind(t.slot) when 'weapon'$b$)
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = 'roll_item';
select pg_temp.patch(p.oid::regprocedure, $a$if t.slot in ('weapon','armor') then$a$, $b$if public.gear_kind(t.slot) in ('weapon','armor') then$b$)
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = 'roll_item';
select pg_temp.patch(p.oid::regprocedure, $a$if t.slot in ('weapon','armor') then$a$, $b$if public.gear_kind(t.slot) in ('weapon','armor') then$b$)
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = 'admin_give_item';
select pg_temp.patch('public.get_my_state_core()'::regprocedure,
  $a$'id', i.id, 'equipped', i.equipped,$a$, $b$'id', i.id, 'equipped', i.equipped, 'equip_slot', i.equip_slot,$b$);

-- ---------------------------------------------------------------------------
-- New pieces for the new places
-- ---------------------------------------------------------------------------
-- Seven tiers. Armor share of a chest piece at that level: head 30%, shoulders 25%, hands 20%,
-- legs 35%, feet 20%. Each piece also gives a little of one attribute.
with tier(n, lvl, mat, rarity, chest) as (values
  (1, 1, 'Patched', 'common', 4), (2, 6, 'Boiled Hide', 'common', 10), (3, 12, 'Ironbound', 'uncommon', 17),
  (4, 18, 'Fenwalker', 'uncommon', 24), (5, 24, 'Ashsteel', 'rare', 36), (6, 30, 'Stormforged', 'rare', 46),
  (7, 36, 'Throne-root', 'epic', 58)),
part(slot, noun, share, stat) as (values
  ('head', 'Cap', 0.30, 'vit'), ('shoulders', 'Pauldrons', 0.25, 'str'), ('hands', 'Gloves', 0.20, 'agi'),
  ('legs', 'Greaves', 0.35, 'vit'), ('feet', 'Boots', 0.20, 'agi'))
insert into public.item_templates (id, name, slot, rarity, min_level, def, str, agi, vit, value, flavor)
select p.slot || '_t' || t.n, t.mat || ' ' || p.noun, p.slot, t.rarity, t.lvl,
       greatest(1, round(t.chest * p.share)),
       case when p.stat = 'str' then 1 + t.n / 2 else 0 end,
       case when p.stat = 'agi' then 1 + t.n / 2 else 0 end,
       case when p.stat = 'vit' then 1 + t.n / 2 else 0 end,
       8 + t.lvl * 9,
       case p.slot when 'head' then 'Keeps the thorns out of your eyes.'
                   when 'shoulders' then 'Takes the blow meant for your neck.'
                   when 'hands' then 'A sure grip on hilt and rein.'
                   when 'legs' then 'Stout enough for briar and bog.'
                   else 'Made for long roads.' end
  from tier t cross join part p
on conflict (id) do nothing;

insert into public.item_templates (id, name, slot, rarity, min_level, str, agi, intellect, vit, value, flavor)
values ('copper_band', 'Copper Band', 'ring', 'common', 2, 1, 1, 0, 0, 15, 'Green at the edges. Somebody loved it once.')
on conflict (id) do nothing;

-- Dropped in lands of their level (a little below to a few levels above).
insert into public.zone_loot (zone_id, item_id, chance)
select z.id, t.id, 0.02
  from public.zones z join public.item_templates t
    on t.id ~ '^(head|shoulders|hands|legs|feet)_t[0-9]$' or t.id = 'copper_band'
 where not coalesce(z.city, false) and z.min_level between t.min_level - 1 and t.min_level + 5
on conflict do nothing;
