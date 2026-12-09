-- v0.9.2: the Junk Dealer.
-- * Items and materials can only be sold in a city, to the Junk Dealer (Hearthmoor market and every
--   guild city). sell_item / sell_items / sell_resource now require standing at his stall.
-- * He also sells a small, odd stock that changes every hour, shared by everyone (first come, first
--   served): 3 oddities (24 strange items sold only here), 1 pawned find (a rare-or-better drop),
--   1 bundle of consumables (often brews no shop sells) and 1 bundle of materials.
-- All prices and stats are guesses to tune. Safe to run again.

-- ---------------------------------------------------------------------------
-- The stall
-- ---------------------------------------------------------------------------
alter table public.city_spots drop constraint if exists city_spots_kind_check;
alter table public.city_spots add constraint city_spots_kind_check check (kind in
  ('gate','quests','apothecary','smith','auction','trainer','guild','stable','shop','craft','tavern','junk'));

insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort)
values ('hm_junk', 'hearthmoor', 'Junk Dealer', 'junk', 'junk', 'market', 24, 8,
        'A cart heaped with dented helms, odd boots and jars nobody can open. Magpie Venn buys anything and sells stranger things.', 17)
on conflict (id) do nothing;

-- Every guild city gets one too: existing ones now, new ones when their gate is built.
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort)
select left(s.id, length(s.id) - 4) || 'junk', s.city, 'Junk Dealer', 'junk', 'junk', 'market', 50, 22,
       'A rag-and-bone cart. One of Magpie Venn''s cousins runs it, and buys anything.', 10
  from public.city_spots s where s.kind = 'gate' and s.city <> 'hearthmoor' and s.id like '%gate'
on conflict (id) do nothing;

-- The curio shops no longer buy materials.
update public.city_spots set blurb = 'Wands, staves and grimoires.' where npc = 'curios' and id <> 'hm_curios';

create or replace function public.city_junk_on_gate() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.kind = 'gate' and new.city <> 'hearthmoor' and new.id like '%gate' then
    insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort)
    values (left(new.id, length(new.id) - 4) || 'junk', new.city, 'Junk Dealer', 'junk', 'junk', 'market', 50, 22,
            'A rag-and-bone cart. One of Magpie Venn''s cousins runs it, and buys anything.', 10)
    on conflict (id) do nothing;
  end if;
  return null;
end $$;
drop trigger if exists city_junk_on_gate on public.city_spots;
create trigger city_junk_on_gate after insert on public.city_spots
  for each row execute function public.city_junk_on_gate();

-- ---------------------------------------------------------------------------
-- Selling only to the Junk Dealer
-- ---------------------------------------------------------------------------
-- city_require as in 0021, with a proper name for the Junk Dealer's stall.
create or replace function public.city_require(p_kind text, p_npc text default null)
returns public.characters language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; s public.city_spots; want text;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  perform public.city_settle(c.id);
  select * into c from public.characters where id = c.id;
  want := case p_kind
    when 'apothecary' then 'the apothecary' when 'smith' then 'the smithy' when 'auction' then 'the auction house' when 'junk' then 'the Junk Dealer'
    when 'trainer' then case when p_npc is null then 'a class trainer' else 'the ' || public.class_name(p_npc) || ' trainer' end
    else coalesce((select 'the ' || lower(name) from public.city_spots where npc = p_npc and city = c.location limit 1), 'the right person') end;
  if not exists (select 1 from public.zones z where z.id = c.location and z.city) then
    raise exception 'You need to be in a city for that. Travel to Hearthmoor first';
  end if;
  if c.action = 'walk' then raise exception 'You are still walking'; end if;
  if c.action is not null then raise exception 'You are busy'; end if;
  select * into s from public.city_spots where id = c.city_spot;
  if s.id is null or s.city <> c.location or s.kind <> p_kind or (p_npc is not null and s.npc is distinct from p_npc) then
    raise exception 'Walk to % first', want;
  end if;
  return c;
end $$;

create or replace function public.sell_items(p_ids bigint[]) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.city_require('junk'); n int; g int;
begin
  if coalesce(array_length(p_ids, 1), 0) = 0 then raise exception 'Pick something to sell'; end if;
  select count(*), coalesce(sum(public.inv_value(i, t)), 0) into n, g
    from public.inventory i join public.item_templates t on t.id = i.item_id
   where i.character_id = c.id and i.id = any(p_ids) and not i.equipped and not i.locked;
  if n = 0 then raise exception 'Nothing to sell (equipped and locked items are kept)'; end if;
  delete from public.inventory
   where character_id = c.id and id = any(p_ids) and not equipped and not locked;
  update public.characters set gold = gold + g where id = c.id;
  perform public.write_log(c.id, 'info', format('Sold %s item%s to the Junk Dealer for %s gold.', n, case when n = 1 then '' else 's' end, g));
  return json_build_object('count', n, 'gold', g);
end $$;

create or replace function public.sell_item(p_inventory_id bigint)
returns int language plpgsql security definer set search_path = public as $$
declare c public.characters := public.city_require('junk'); t public.item_templates; i public.inventory; v int;
begin
  select * into i from public.inventory where id = p_inventory_id and character_id = c.id and not equipped;
  if i.id is null then raise exception 'Item not found (unequip it first)'; end if;
  if i.locked then raise exception 'That item is locked. Unlock it first'; end if;
  select * into t from public.item_templates where id = i.item_id;
  v := public.inv_value(i, t);
  delete from public.inventory where id = p_inventory_id;
  update public.characters set gold = gold + v where id = c.id;
  perform public.write_log(c.id, 'info', format('Sold %s to the Junk Dealer for %s gold.', public.inv_name(i, t), v));
  return v;
end $$;

create or replace function public.sell_resource(p_res text, p_qty int) returns bigint
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.city_require('junk'); r public.resources; n int := greatest(1, coalesce(p_qty, 1)); g bigint;
begin
  select * into r from public.resources where id = p_res;
  if r.id is null then raise exception 'Unknown material'; end if;
  perform public.res_take(c.id, r.id, n);
  g := r.value::bigint * n;
  update public.characters set gold = gold + g where id = c.id;
  perform public.write_log(c.id, 'info', format('You sell %s × %s to the Junk Dealer for %s gold.', n, r.name, g));
  return g;
end $$;

-- ---------------------------------------------------------------------------
-- Oddities: 24 strange items sold only by the Junk Dealer
-- ---------------------------------------------------------------------------
insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, str, agi, intellect, vit, value, speed, capacity, wtype, armor_type, flavor) values
  ('junk_spoon',        'Grandmother''s Iron Spoon',   'weapon',    'uncommon', 1,  9, 0, 2, 0, 0, 2,   40, 0.10, 0, 'blunt1', null,  'Somebody was beaten with this as a child, and turned out fine.'),
  ('junk_teapot',       'Dented Teapot Helm',          'head',      'uncommon', 3,  0, 6, 0, 0, 3, 2,   45, 0,    0, null, 'medium',   'Still smells of mint. Whistles in a strong wind.'),
  ('junk_giant_boot',   'Left Boot of a Giant',        'feet',      'rare',     8,  0, 22, 6, -4, 0, 4, 160, 0,    0, null, 'heavy',    'Only the left. You fit in it twice.'),
  ('junk_rat_tail',     'Lucky Rat Tail',              'necklace',  'rare',     5,  0, 0, 0, 6, 0, 0,  120, 0.05, 0, null, null,       'Unlucky for the rat.'),
  ('junk_hourglass',    'Cracked Hourglass',           'artifact',  'rare',     10, 0, 0, 0, 5, 5, -2, 220, 0.25, 0, null, null,       'The sand runs up. Time is a little faster near it.'),
  ('junk_jar_fog',      'Jar of Fog',                  'artifact',  'uncommon', 4,  0, 4, 0, 4, 0, 0,   70, 0,    0, null, null,       'Collected on the Lisle Fens. Do not open indoors.'),
  ('junk_wedding_ring', 'Somebody''s Wedding Ring',    'ring',      'rare',     12, 0, 0, 3, 3, 3, 3,  260, 0,    0, null, null,       'The engraving says "Forever". It is now for sale.'),
  ('junk_bell_collar',  'Goat Bell Collar',            'necklace',  'uncommon', 2,  0, 3, 0, 0, 0, 5,   50, 0,    0, null, null,       'Every monster hears you coming. They seem to find it calming.'),
  ('junk_saucepan',     'Saucepan Buckler',            'shield',    'uncommon', 6,  0, 14, 2, 0, 0, 2,  90, 0,    0, null, null,       'Still has stew stuck to the inside.'),
  ('junk_carpet_bag',   'Bottomless Carpet Bag',       'backpack',  'epic',     15, 0, 0, 0, -2, 0, 0, 900, 0,   16, null, null,       'You lose things in it. Sometimes you find things you never put there.'),
  ('junk_scarecrow',    'Scarecrow''s Coat',           'chest',     'uncommon', 7,  0, 12, 0, 3, 0, 3,  110, 0,    0, null, 'light',    'Crows still won''t come near it.'),
  ('junk_one_glove',    'One Velvet Glove',            'hands',     'rare',     14, 0, 6, 0, 8, 4, 0,  280, 0.10, 0, null, 'robe',     'A duchess dropped it in a duel. The other one is still slapping someone.'),
  ('junk_eel_belt',     'Eelskin Belt',                'belt',      'rare',     9,  0, 2, 0, 4, 0, 0,  240, 0,    0, null, null,       'Still twitches when it rains.'),
  ('junk_doorknocker',  'Lion Door-Knocker',           'weapon',    'rare',     16, 34, 0, 6, 0, 0, 0, 420, -0.10, 0, 'blunt1', null, 'Pried off a manor gate. Knocks very hard.'),
  ('junk_quill',        'Endless Quill',               'weapon',    'rare',     11, 12, 0, 0, 0, 10, 0, 300, 0,   0, 'wand', null,      'Writes on its own when you sleep. Mostly complaints.'),
  ('junk_wig',          'Powdered Judge''s Wig',       'head',      'epic',     20, 0, 8, 0, 0, 12, 4, 820, 0,    0, null, 'robe',     'Grants an air of authority nobody can explain.'),
  ('junk_bone_flute',   'Bone Flute',                  'artifact',  'epic',     22, 0, 0, 0, 6, 8, 6,  980, 0.15, 0, null, null,       'Plays three notes. One of them is not a note.'),
  ('junk_anchor',       'Tiny Ship''s Anchor',         'weapon',    'epic',     24, 70, 0, 12, -6, 0, 6, 1300, -0.20, 0, 'blunt2', null, 'Tiny for a ship.'),
  ('junk_mirror',       'Mirror That Lies',            'artifact',  'epic',     26, 0, 10, 0, 10, 10, 0, 1500, 0,  0, null, null,       'It shows you as you were. Or as you will be. It won''t say which.'),
  ('junk_crown_tin',    'Tin Crown of a Mummer King',  'head',      'epic',     28, 0, 14, 6, 6, 6, 6, 1800, 0,   0, null, 'medium',   'Ruled a troupe of actors for twenty years.'),
  ('junk_stilts',       'Seven-League Stilts',         'feet',      'legendary',30, 0, 6, 0, 18, 0, -6, 3600, 0.30, 0, null, 'light',  'Three leagues each, in honesty. Still fast.'),
  ('junk_dragon_tooth', 'Dragon''s Milk Tooth',        'necklace',  'legendary',32, 0, 0, 10, 0, 10, 10, 4200, 0,   0, null, null,       'Even baby dragons have opinions.'),
  ('junk_thimble',      'Witch''s Thimble',            'ring',      'legendary',34, 0, 0, 0, 4, 22, 0, 4800, 0,   0, null, null,       'Hums a sewing song. The stitches hold curses shut.'),
  ('junk_snow_globe',   'Snow Globe of Old Thornvale', 'artifact',  'mythical', 36, 0, 20, 10, 10, 10, 10, 9000, 0.20, 0, null, null,    'A tiny valley without a single thorn. If you shake it, it snows.')
on conflict (id) do update set name = excluded.name, slot = excluded.slot, rarity = excluded.rarity, min_level = excluded.min_level,
  atk = excluded.atk, def = excluded.def, str = excluded.str, agi = excluded.agi, intellect = excluded.intellect, vit = excluded.vit,
  value = excluded.value, speed = excluded.speed, capacity = excluded.capacity, wtype = excluded.wtype, armor_type = excluded.armor_type,
  flavor = excluded.flavor;
-- A belt has to carry medicine, so the Eelskin Belt is a real belt.
update public.item_templates set belt_uses = 3, belt_carry = 35 where id = 'junk_eel_belt';

-- ---------------------------------------------------------------------------
-- The hourly stock (one shared stock for the whole world)
-- ---------------------------------------------------------------------------
create table if not exists public.junk_stock (
  hour   bigint not null,                 -- floor(epoch / 3600)
  slot   int    not null,
  kind   text   not null check (kind in ('oddity', 'find', 'consumable', 'resource')),
  ref    text   not null,                 -- item_templates / consumables / resources id
  qty    int    not null default 1,       -- how many you get per purchase
  stock  int    not null default 1,       -- purchases left this hour
  price  int    not null,
  primary key (hour, slot)
);
alter table public.junk_stock enable row level security;
revoke all on public.junk_stock from anon, authenticated;

create or replace function public.junk_hour() returns bigint
language sql stable as $$ select floor(extract(epoch from now()) / 3600)::bigint $$;

-- Fills this hour's stock the first time anyone asks for it.
create or replace function public.junk_refresh() returns bigint
language plpgsql security definer set search_path = public as $$
declare h bigint := public.junk_hour(); r record; s int := 0;
begin
  if exists (select 1 from public.junk_stock where hour = h) then return h; end if;
  perform pg_advisory_xact_lock(81726354);
  if exists (select 1 from public.junk_stock where hour = h) then return h; end if;
  delete from public.junk_stock where hour < h - 1;
  -- 3 oddities
  for r in select id, value from public.item_templates where id like 'junk\_%' order by random() limit 3 loop
    s := s + 1;
    insert into public.junk_stock (hour, slot, kind, ref, qty, stock, price) values (h, s, 'oddity', r.id, 1, 1, r.value * 3);
  end loop;
  -- 1 pawned find: a rare-or-better drop from anywhere
  for r in select t.id, t.value from public.item_templates t
            where t.rarity in ('rare', 'epic', 'legendary') and t.slot not in ('tome', 'tool', 'mount')
              and t.id not like 'junk\_%' and t.id not in (select item_id from public.shop_stock)
            order by random() limit 1 loop
    s := s + 1;
    insert into public.junk_stock (hour, slot, kind, ref, qty, stock, price) values (h, s, 'find', r.id, 1, 1, r.value * 4);
  end loop;
  -- 1 bundle of consumables (brews no shop sells are twice as likely)
  for r in select id, price from public.consumables order by random() * (case when brewed_only then 0.5 else 1 end) limit 1 loop
    s := s + 1;
    insert into public.junk_stock (hour, slot, kind, ref, qty, stock, price)
    values (h, s, 'consumable', r.id, 2 + floor(random() * 4)::int, 2, 0);
    -- the bundle costs 80% of the shop price of each (brews no shop sells count as 1.5x their price)
    update public.junk_stock set price = greatest(5, round(r.price * qty * 0.8 * (case when (select brewed_only from public.consumables where id = r.id) then 1.5 else 1 end)))
     where hour = h and slot = s;
  end loop;
  -- 1 bundle of materials, any tier
  for r in select id, value from public.resources order by random() limit 1 loop
    s := s + 1;
    insert into public.junk_stock (hour, slot, kind, ref, qty, stock, price)
    values (h, s, 'resource', r.id, 3 + floor(random() * 8)::int, 3, 0);
    update public.junk_stock set price = greatest(2, round(r.value * qty * 1.25)) where hour = h and slot = s;
  end loop;
  return h;
end $$;

-- This hour's stock with names, plus when it changes. Can be asked from anywhere.
create or replace function public.junk_state() returns jsonb
language plpgsql security definer set search_path = public as $$
declare h bigint := public.junk_refresh();
begin
  return jsonb_build_object(
    'next_at', to_timestamp((h + 1) * 3600),
    'stock', coalesce((select jsonb_agg(jsonb_build_object(
        'slot', s.slot, 'kind', s.kind, 'ref', s.ref, 'qty', s.qty, 'stock', s.stock, 'price', s.price,
        'name', coalesce(t.name, k.name, r.name),
        'item', case when t.id is not null then to_jsonb(t) end,
        'flavor', coalesce(t.flavor, k.flavor)) order by s.slot)
      from public.junk_stock s
      left join public.item_templates t on s.kind in ('oddity', 'find') and t.id = s.ref
      left join public.consumables k on s.kind = 'consumable' and k.id = s.ref
      left join public.resources r on s.kind = 'resource' and r.id = s.ref
     where s.hour = h), '[]'::jsonb));
end $$;

create or replace function public.junk_buy(p_slot int) returns text
language plpgsql security definer set search_path = public as $$
declare
  c public.characters := public.city_require('junk');
  h bigint := public.junk_refresh();
  s public.junk_stock;
  nm text;
begin
  select * into s from public.junk_stock where hour = h and slot = p_slot for update;
  if s.slot is null then raise exception 'He has nothing like that any more'; end if;
  if s.stock <= 0 then raise exception 'Sold out. He gets new junk at the top of the hour'; end if;
  if c.gold < s.price then raise exception 'That costs % gold. You have %', s.price, c.gold; end if;
  if s.kind in ('oddity', 'find') then
    if public.bag_used(c.id) + 1 > public.bag_capacity(c.id) then raise exception 'Your bag is full'; end if;
    perform public.roll_item(c.id, s.ref);
    select name into nm from public.item_templates where id = s.ref;
  elsif s.kind = 'consumable' then
    insert into public.character_consumables (character_id, consumable_id, qty) values (c.id, s.ref, s.qty)
    on conflict (character_id, consumable_id) do update set qty = public.character_consumables.qty + excluded.qty;
    select s.qty || ' × ' || name into nm from public.consumables where id = s.ref;
  else
    perform public.res_add(c.id, s.ref, s.qty);
    select s.qty || ' × ' || name into nm from public.resources where id = s.ref;
  end if;
  update public.junk_stock set stock = stock - 1 where hour = s.hour and slot = s.slot;
  update public.characters set gold = gold - s.price where id = c.id;
  perform public.write_log(c.id, 'loot', format('You buy %s from the Junk Dealer for %s gold.', nm, s.price));
  return nm;
end $$;

revoke execute on function public.junk_refresh(), public.city_junk_on_gate() from public, anon, authenticated;
revoke execute on function public.junk_state(), public.junk_buy(int), public.junk_hour() from public, anon;
grant execute on function public.junk_state(), public.junk_buy(int), public.junk_hour() to authenticated;

select public.system_chat('A Junk Dealer has set up in the market: Magpie Venn now buys everything you want to sell (only in cities), and his cart of strange things changes every hour.');
