-- Hand-written part of the place spots migration (scripts/placegen.ts puts the saved spots after it).

-- Where each place stands inside its land: an offset from the land's own point (regions.x, regions.y), in map
-- steps. The client draws the place there (pulled in a little if the land's outline no longer holds it), so a
-- change to the world map moves a land's places with the land and reshuffles nothing.
-- key: a zone id, '<zone>:lair' (the boss corner of a hunting ground) or 'dungeon:<id>'. A city's districts are
-- drawn inside the city's own spot.
create table if not exists public.place_spots (
  key        text primary key,
  region     text not null,
  dx         real not null,
  dy         real not null,
  -- placed by hand (admin panel): no later layout migration may move it
  locked     boolean not null default false,
  updated_at timestamptz not null default now()
);
create index if not exists place_spots_region on public.place_spots (region);
alter table public.place_spots enable row level security;
drop policy if exists "place spots are public" on public.place_spots;
create policy "place spots are public" on public.place_spots for select using (true);
revoke all on public.place_spots from anon, authenticated;
grant select on public.place_spots to anon, authenticated;

-- Players keep a copy of the table on their device (content_revs, mig 0159): note every change.
drop trigger if exists content_note_ins on public.place_spots;
drop trigger if exists content_note_upd on public.place_spots;
drop trigger if exists content_note_del on public.place_spots;
drop trigger if exists content_note_trunc on public.place_spots;
create trigger content_note_ins after insert on public.place_spots referencing new table as n for each statement execute function public.content_note_ins();
create trigger content_note_upd after update on public.place_spots referencing old table as o new table as n for each statement execute function public.content_note_upd();
create trigger content_note_del after delete on public.place_spots referencing old table as o for each statement execute function public.content_note_del();
create trigger content_note_trunc after truncate on public.place_spots for each statement execute function public.content_note_trunc();
insert into public.content_changes (name) values ('place_spots');

-- Guild buildings keep world coordinates (settlements.x, y). Earlier map changes (0140, 0141, 0150) moved the lands
-- but not the buildings, so a building could end up far from its land or in another one. From now on a building
-- moves with its land, whatever moves the land.
create or replace function public.region_moves_settlements() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.x is distinct from old.x or new.y is distinct from old.y then
    update public.settlements s set x = s.x + (new.x - old.x), y = s.y + (new.y - old.y) where s.region = new.id;
  end if;
  return null;
end $$;
revoke all on function public.region_moves_settlements() from public, anon, authenticated;
drop trigger if exists region_moves_settlements on public.regions;
create trigger region_moves_settlements after update of x, y on public.regions
  for each row execute function public.region_moves_settlements();

-- Buildings already outside their land are brought back: the same direction from the land's point, but close
-- enough to lie inside it (a land reaches about half a step from its point).
update public.settlements s
   set x = round(r.x + (s.x - r.x) * least(1, 0.3 / greatest(0.001, sqrt(power(s.x - r.x, 2) + power(s.y - r.y, 2)))), 3),
       y = round(r.y + (s.y - r.y) * least(1, 0.3 / greatest(0.001, sqrt(power(s.x - r.x, 2) + power(s.y - r.y, 2)))), 3)
  from public.regions r
 where r.id = s.region
   and (public.region_at(s.x, s.y) is distinct from s.region or sqrt(power(s.x - r.x, 2) + power(s.y - r.y, 2)) > 0.45);

-- Admin panel, Places tab: drag places on a land's map and save them. Saved spots are locked unless the admin
-- unlocks them (then a later layout run may lay them out again; nothing does that on its own).
create or replace function public.place_spot_region(p_key text) returns text
language sql stable security definer set search_path = public as $$
  select case when p_key like 'dungeon:%' then (select d.region from public.dungeons d where d.id = substr(p_key, 9))
              else (select z.region from public.zones z where z.id = split_part(p_key, ':', 1)) end
$$;
revoke all on function public.place_spot_region(text) from public, anon, authenticated;

create or replace function public.admin_place_spots_save(p_region text, p_spots jsonb) returns integer
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); s jsonb; n integer := 0; k text;
begin
  if not exists (select 1 from public.regions where id = p_region) then
    raise exception 'No such land' using detail = public.err_ev('e_no_such_land', '[]'::jsonb);
  end if;
  if jsonb_typeof(p_spots) is distinct from 'array' then
    raise exception 'Nothing to save' using detail = public.err_ev('e_place_spots_none', '[]'::jsonb);
  end if;
  for s in select * from jsonb_array_elements(p_spots) loop
    k := s ->> 'key';
    if k is null or public.place_spot_region(k) is distinct from p_region then
      raise exception 'Place % is not in this land', coalesce(k, '?') using detail = public.err_ev('e_place_not_in_land', jsonb_build_array(coalesce(k, '?')));
    end if;
    if abs((s ->> 'dx')::real) > 6 or abs((s ->> 'dy')::real) > 6 then
      raise exception 'Place % is too far from its land', k using detail = public.err_ev('e_place_too_far', jsonb_build_array(k));
    end if;
    insert into public.place_spots (key, region, dx, dy, locked, updated_at)
    values (k, p_region, round((s ->> 'dx')::numeric, 3), round((s ->> 'dy')::numeric, 3), coalesce((s ->> 'locked')::boolean, true), now())
    on conflict (key) do update set region = excluded.region, dx = excluded.dx, dy = excluded.dy, locked = excluded.locked, updated_at = now();
    n := n + 1;
  end loop;
  perform public.admin_note_world(who, (select name from public.regions where id = p_region), 'places', format('placed %s places', n));
  return n;
end $$;
revoke all on function public.admin_place_spots_save(text, jsonb) from public, anon;
grant execute on function public.admin_place_spots_save(text, jsonb) to authenticated;

-- ---- Ukrainian: patch notes (5) ----
with t(k, uk, src) as (values
  ('Places that stay put', 'Місця, що стоять на своєму', 'Places that stay put'),
  ('Every place inside a land now has a spot of its own that is saved for good. Before, each land was cut into slices from its outline every time the map was drawn, so any change to the world map shuffled every hunting ground, lair, dungeon and gathering spot. Now a place only moves with its land.', 'Кожне місце всередині краю тепер має власне місце на мапі, збережене назавжди. Раніше кожен край щоразу під час малювання мапи розрізався на шматки за своїми обрисами, тож будь-яка зміна мапи світу перетасовувала всі мисливські угіддя, лігва, підземелля й місця збору. Тепер місце рухається лише разом зі своїм краєм.', 'Every place inside a land now has a spot of its own that is saved for good. Before, each land was cut into slices from its outline every time the map was drawn, so any change to the world map shuffled every hunting ground, lair, dungeon and gathering spot. Now a place only moves with its land.'),
  ('A new look for the region map: each place is a clearing on the land, joined to the others by winding trails with their walking times, instead of a slice of the land. Lairs stand beside their hunting grounds, dungeons beside the place their way in opens from, and a city is one walled town with its districts inside.', 'Новий вигляд мапи краю: кожне місце — це галявина на землі краю, зʼєднана з іншими звивистими стежками з часом ходьби, а не шматок краю. Лігва стоять поруч зі своїми мисливськими угіддями, підземелля — поруч із місцем, звідки відкривається вхід, а місто — це одне місто за мурами з кварталами всередині.', 'A new look for the region map: each place is a clearing on the land, joined to the others by winding trails with their walking times, instead of a slice of the land. Lairs stand beside their hunting grounds, dungeons beside the place their way in opens from, and a city is one walled town with its districts inside.'),
  ('Guild buildings move with their land too, and buildings that earlier map changes had left outside their land are brought back inside it.', 'Будівлі гільдій тепер теж рухаються разом зі своїм краєм, а будівлі, які попередні зміни мапи залишили поза їхнім краєм, повернуто всередину.', 'Guild buildings move with their land too, and buildings that earlier map changes had left outside their land are brought back inside it.'),
  ('Admins: a new Places tab in the admin panel. Drag places on a land''s map, lock them where they are, and let the game lay out the rest again.', 'Для адміністраторів: нова вкладка «Місця» в панелі адміністратора. Перетягуйте місця на мапі краю, закріплюйте їх, а решту гра розкладе заново.', 'Admins: a new Places tab in the admin panel. Drag places on a land''s map, lock them where they are, and let the game lay out the rest again.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.29.9 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
