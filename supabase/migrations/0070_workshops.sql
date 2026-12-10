-- 0070 (v0.10.7): the Workshop splits in four, and the Smithy becomes the Enhancement Center.
--   Melee Workshop   (Brann Ironhand): melee weapons, heavy and medium armor, shields.
--   Ranged Workshop  (Ysolde Quill):   bows, arrows, light armor.
--   Arcane Workshop  (Orrin Vael):     staves, wands, grimoires, robes, essence fusion.
--   General Workshop (Tilda Brandt):   materials, tools, alchemy (the peaceful trades).
--   Enhancement Center (the old Smithy): repairs and upgrades, plus enchanting and runes (moved from the Workshop).
-- Every recipe gets a station; craft() wants you at that station's workshop.
-- Re-runnable.

-- ---------------------------------------------------------------------------
-- Stations
-- ---------------------------------------------------------------------------
alter table public.recipes add column if not exists station text not null default 'general';
alter table public.recipes drop constraint if exists recipes_station_check;
alter table public.recipes add constraint recipes_station_check check (station in ('general', 'melee', 'ranged', 'arcane'));

create or replace function public.recipe_station(r public.recipes) returns text
language sql stable set search_path = public as $$
  select case
    when r.kind = 'ammo' then 'ranged'
    when r.kind = 'material' and r.out_id like 'essence%' then 'arcane'
    when r.kind in ('weapon', 'armor') then coalesce((
      select case
        when t.slot = 'weapon' and t.wtype = 'bow' then 'ranged'
        when t.slot = 'weapon' and t.wtype in ('staff', 'wand', 'grimoire') then 'arcane'
        when t.slot = 'weapon' then 'melee'
        when t.slot = 'shield' then 'melee'
        when t.armor_type = 'light' then 'ranged'
        when t.armor_type = 'robe' then 'arcane'
        else 'melee' end
      from public.item_templates t where t.id = r.out_id), 'melee')
    else 'general' end
$$;

update public.recipes r set station = public.recipe_station(r) where station is distinct from public.recipe_station(r);

-- New recipes added later get their station on insert.
create or replace function public.recipes_station_on_insert() returns trigger
language plpgsql set search_path = public as $$
begin
  if new.station is null or new.station = 'general' then new.station := public.recipe_station(new); end if;
  return new;
end $$;
drop trigger if exists recipes_station_on_insert on public.recipes;
create trigger recipes_station_on_insert before insert on public.recipes
  for each row execute function public.recipes_station_on_insert();

create or replace function public.station_npc(p_station text) returns text
language sql immutable as $$
  select case p_station when 'melee' then 'brann' when 'ranged' then 'ysolde' when 'arcane' then 'orrin' else 'tilda' end
$$;

-- ---------------------------------------------------------------------------
-- Spots: Hearthmoor and every guild city
-- ---------------------------------------------------------------------------
update public.city_spots set name = 'General Workshop',
       blurb = 'Tilda Brandt''s benches: smelting, sawing, tanning, gem cutting, tools and alchemy.'
 where kind = 'craft' and npc = 'tilda';
update public.city_spots set name = 'Enhancement Center',
       blurb = 'Repairs, upgrades, enchanting and runes: everything that makes gear you already own better.'
 where kind = 'smith';

insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort)
select w.id || v.suffix, w.city, v.name, 'craft', v.npc, w.area,
       w.x + v.dx, w.y + v.dy, v.blurb, w.sort + v.ds
  from public.city_spots w
  cross join (values
    ('_melee', 'Melee Workshop', 'brann', -4, -3, 'Brann Ironhand''s forge: blades, axes, maces, polearms, heavy and medium armor, shields.', 1),
    ('_ranged', 'Ranged Workshop', 'ysolde', 4, -3, 'Ysolde Quill''s bench: bows, arrows and light armor.', 2),
    ('_arcane', 'Arcane Workshop', 'orrin', 0, -6, 'Orrin Vael''s study: staves, wands, grimoires, robes and essence.', 3)
  ) v(suffix, name, npc, dx, dy, blurb, ds)
 where w.kind = 'craft' and w.npc = 'tilda'
on conflict (id) do nothing;

-- Spot ids: Hearthmoor's are hm_workshop_melee etc.; guild cities' c{id}_workshop_melee etc.
-- Make new guild cities get them too.
do $$
declare d text := pg_get_functiondef('public.city_make_town(public.settlements)'::regprocedure);
begin
  if d not like '%workshop_melee%' then
    if d not like '%(p || ''workshop'', z, ''Workshop'', ''craft'', ''tilda'', ''town'', 50, 15, ''Benches and tools for any crafter.'', 9)%' then
      raise exception '0070: city_make_town changed, patch by hand';
    end if;
    d := replace(d,
      '(p || ''workshop'', z, ''Workshop'', ''craft'', ''tilda'', ''town'', 50, 15, ''Benches and tools for any crafter.'', 9)',
      '(p || ''workshop'', z, ''General Workshop'', ''craft'', ''tilda'', ''town'', 50, 15, ''Tilda Brandt''''s benches: smelting, sawing, tanning, gem cutting, tools and alchemy.'', 9),
    (p || ''workshop_melee'', z, ''Melee Workshop'', ''craft'', ''brann'', ''town'', 35, 12, ''Brann Ironhand''''s forge: blades, axes, maces, polearms, heavy and medium armor, shields.'', 10),
    (p || ''workshop_ranged'', z, ''Ranged Workshop'', ''craft'', ''ysolde'', ''town'', 65, 12, ''Ysolde Quill''''s bench: bows, arrows and light armor.'', 11),
    (p || ''workshop_arcane'', z, ''Arcane Workshop'', ''craft'', ''orrin'', ''town'', 50, 5, ''Orrin Vael''''s study: staves, wands, grimoires, robes and essence.'', 12)');
    d := replace(d, '''Smithy'', ''smith'', null, ''town'', 70, 70, ''Repairs and upgrades.''',
      '''Enhancement Center'', ''smith'', null, ''town'', 70, 70, ''Repairs, upgrades, enchanting and runes: everything that makes gear you already own better.''');
    execute d;
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- Where things are done
-- ---------------------------------------------------------------------------
-- city_require as in 0061, with the Enhancement Center's name.
create or replace function public.city_require(p_kind text, p_npc text default null)
returns public.characters language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; s public.city_spots; want text;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  perform public.city_settle(c.id);
  select * into c from public.characters where id = c.id;
  want := case p_kind
    when 'apothecary' then 'the apothecary' when 'smith' then 'the Enhancement Center' when 'auction' then 'the auction house' when 'junk' then 'the Junk Dealer'
    when 'trainer' then case when p_npc is null then 'a class trainer' else 'the ' || public.class_name(p_npc) || ' trainer' end
    else coalesce((select 'the ' || name from public.city_spots where npc = p_npc and city = c.location limit 1), 'the right person') end;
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

-- craft: the recipe's own workshop. Enchanting and runes: the Enhancement Center.
do $$
declare f regprocedure; d text;
begin
  d := pg_get_functiondef('public.craft_untaxed(text,integer)'::regprocedure);
  if d like '%city_require(''craft'', ''tilda'')%' then
    d := replace(d, E'  c := public.city_require(''craft'', ''tilda'');\n  select * into r from public.recipes where id = p_recipe;\n  if r.id is null then raise exception ''Tilda has no pattern for that''; end if;',
      E'  select * into r from public.recipes where id = p_recipe;\n  if r.id is null then raise exception ''No workshop has a pattern for that''; end if;\n  c := public.city_require(''craft'', public.station_npc(r.station));');
    if d like '%city_require(''craft'', ''tilda'')%' then raise exception '0070: craft_untaxed changed, patch by hand'; end if;
    d := replace(d, '''Tilda asks % gold for the work. You have %''', '''The workshop asks % gold for the work. You have %''');
    execute d;
  end if;

  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.prokind = 'f'
              and p.proname in ('rune_inscribe', 'rune_combine', 'rune_refine', 'rune_socket', 'rune_unsocket',
                                'enchant_random', 'enchant_targeted', 'disenchant', 'ench_pay')
              and pg_get_functiondef(p.oid) ~ 'Tilda|city_require\(''craft'', ''tilda''\)' loop
    d := pg_get_functiondef(f);
    d := replace(d, 'city_require(''craft'', ''tilda'')', 'city_require(''smith'')');
    d := replace(d, '''Tilda asks', '''The Enhancement Center asks');
    d := replace(d, '''Tilda ', '''The Enhancement Center ');
    execute d;
  end loop;
end $$;
