-- v0.7.9: a bigger admin panel that covers the newer systems.
--
-- Heroes: see and set resources (essences too), consumables, runes, proficiencies, location
-- (teleport), mana, and a fuller hero view (guild, horse, location, last seen).
-- World: an overview of the game, a guild list with treasury/storehouse/lands/settlements,
-- editing guild treasuries and storehouses, handing lands to guilds (or back to their lore
-- ruler), a land's population/food/stability, settlements (level, soldiers, delete), city
-- buildings (add or remove for free), cancelling sieges, and server announcements.
--
-- Admin grants are not capped by belts or bags: Arsen wants admins able to hand out
-- "cheat" amounts for testing. Every action here is logged in admin_actions like before.

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

-- A world action has no target hero; log it with the target name only.
create or replace function public.admin_note_world(who text, target text, act text, det text) returns void
language sql security definer set search_path = public as $$
  insert into public.admin_actions (admin_name, target_id, target_name, action, detail)
  values (who, null, target, act, left(det, 300));
$$;
revoke execute on function public.admin_note_world(text, text, text, text) from public, anon, authenticated;

-- Belt carry limits skip admin grants (tv.admin_grant is set for one transaction only).
create or replace function public.pouch_clamp() returns trigger
language plpgsql security definer set search_path = public as $$
declare cap int; was int;
begin
  was := case when tg_op = 'UPDATE' then old.qty else 0 end;
  if new.qty <= was then return new; end if;
  if coalesce(current_setting('tv.admin_grant', true), '') = '1' then return new; end if;
  if exists (select 1 from public.characters ch join public.admins a on a.user_id = ch.user_id
              where ch.id = new.character_id) then
    return new;
  end if;
  select carry into cap from public.belt_stats(new.character_id);
  new.qty := least(new.qty, greatest(was, cap));
  return new;
end $$;

-- ---------------------------------------------------------------------------
-- Finding heroes
-- ---------------------------------------------------------------------------

-- p_query matches hero names. p_filter: '' all, 'online' seen in the last 5 minutes,
-- 'admins', 'guests'.
create or replace function public.admin_find2(p_query text default '', p_filter text default '') returns json
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_check();
  return coalesce((select json_agg(r) from (
    select c.id, c.name, c.class, c.level, c.gold, c.kills, c.created_at, c.seen_at, c.location,
           (select z.name from public.zones z where z.id = c.location) as location_name,
           (select g.tag from public.guild_members gm join public.guilds g on g.id = gm.guild_id
             where gm.character_id = c.id) as guild_tag,
           exists (select 1 from public.admins a where a.user_id = c.user_id) as is_admin,
           coalesce((select u.is_anonymous from auth.users u where u.id = c.user_id), false) as is_guest
      from public.characters c
     where (coalesce(p_query, '') = '' or c.name ilike '%' || p_query || '%')
       and case coalesce(p_filter, '')
             when 'online' then c.seen_at > now() - interval '5 minutes'
             when 'admins' then exists (select 1 from public.admins a where a.user_id = c.user_id)
             when 'guests' then coalesce((select u.is_anonymous from auth.users u where u.id = c.user_id), false)
             else true end
     order by (lower(c.name) = lower(coalesce(p_query, ''))) desc, c.seen_at desc nulls last, c.created_at desc
     limit 60) r), '[]'::json);
end $$;

-- The newer parts of one hero (admin_hero keeps the older parts).
create or replace function public.admin_hero_more(p_char uuid) returns json
language plpgsql stable security definer set search_path = public as $$
declare c public.characters;
begin
  perform public.admin_check();
  c := public.admin_target(p_char);
  return json_build_object(
    'location', c.location,
    'location_name', (select name from public.zones where id = c.location),
    'seen_at', c.seen_at,
    'mana', public.current_mana(c.id),
    'guild', (select json_build_object('id', g.id, 'name', g.name, 'tag', g.tag, 'rank', gm.rank)
                from public.guild_members gm join public.guilds g on g.id = gm.guild_id where gm.character_id = c.id),
    'resources', coalesce((select json_agg(json_build_object('id', r.id, 'name', r.name, 'kind', r.kind, 'tier', r.tier, 'qty', cr.qty)
                  order by r.kind, r.tier, r.sort)
                  from public.character_resources cr join public.resources r on r.id = cr.resource_id
                 where cr.character_id = c.id and cr.qty > 0), '[]'),
    'consumables', coalesce((select json_agg(json_build_object('id', k.id, 'name', k.name, 'qty', cc.qty) order by k.sort)
                  from public.character_consumables cc join public.consumables k on k.id = cc.consumable_id
                 where cc.character_id = c.id and cc.qty > 0), '[]'),
    'runes', coalesce((select json_agg(json_build_object('id', cr.id, 'kind', cr.kind, 'name', rk.name, 'glyph', rk.glyph,
                    'rank', cr.rank, 'refine', cr.refine, 'socketed_in', cr.socketed_in) order by rk.sort, cr.rank desc)
                  from public.character_runes cr join public.rune_kinds rk on rk.id = cr.kind
                 where cr.character_id = c.id), '[]'),
    'horses', coalesce((select json_agg(json_build_object('id', i.id, 'name', t.name, 'equipped', i.equipped,
                    'train', i.mount_train) order by i.id)
                  from public.inventory i join public.item_templates t on t.id = i.item_id
                 where i.character_id = c.id and t.slot = 'mount'), '[]'),
    'profs', coalesce((select json_agg(json_build_object('id', p.id, 'name', p.name, 'kind', p.kind,
                    'xp', coalesce(cp.xp, 0), 'level', public.prof_level_of(coalesce(cp.xp, 0))) order by p.sort)
                  from public.proficiencies p
                  left join public.character_proficiencies cp on cp.prof_id = p.id and cp.character_id = c.id), '[]')
  );
end $$;

-- ---------------------------------------------------------------------------
-- Giving and setting things on a hero
-- ---------------------------------------------------------------------------

-- Positive gives, negative takes (never below 0). Works for every resource, essences included.
create or replace function public.admin_give_resource(p_char uuid, p_res text, p_qty int) returns int
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); c public.characters := public.admin_target(p_char); nm text; n int;
begin
  select name into nm from public.resources where id = p_res;
  if nm is null then raise exception 'Unknown resource'; end if;
  if p_qty is null or p_qty = 0 or abs(p_qty) > 1000000000 then raise exception 'Amount must be ±1 to 1,000,000,000'; end if;
  insert into public.character_resources (character_id, resource_id, qty) values (c.id, p_res, greatest(0, p_qty))
  on conflict (character_id, resource_id) do update
    set qty = least(2147483647::bigint, greatest(0, character_resources.qty::bigint + p_qty))::int
  returning qty into n;
  if p_qty > 0 then
    perform public.write_log(c.id, 'info', format('The keepers of Thornvale granted you %s %s.', p_qty, nm));
  end if;
  perform public.admin_note(who, c, 'resource', format('%s%s %s (now %s)', case when p_qty > 0 then '+' else '' end, p_qty, nm, n));
  return n;
end $$;

-- Positive gives, negative takes. Admin grants skip the belt's carry limit.
create or replace function public.admin_give_consumable(p_char uuid, p_id text, p_qty int) returns int
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); c public.characters := public.admin_target(p_char); nm text; n int;
begin
  select name into nm from public.consumables where id = p_id;
  if nm is null then raise exception 'Unknown consumable'; end if;
  if p_qty is null or p_qty = 0 or abs(p_qty) > 1000000 then raise exception 'Amount must be ±1 to 1,000,000'; end if;
  perform set_config('tv.admin_grant', '1', true);
  insert into public.character_consumables (character_id, consumable_id, qty) values (c.id, p_id, greatest(0, p_qty))
  on conflict (character_id, consumable_id) do update set qty = greatest(0, character_consumables.qty + p_qty)
  returning qty into n;
  perform set_config('tv.admin_grant', '', true);
  if p_qty > 0 then
    perform public.write_log(c.id, 'info', format('The keepers of Thornvale granted you %s x %s.', p_qty, nm));
  end if;
  perform public.admin_note(who, c, 'consumable', format('%s%s %s (now %s)', case when p_qty > 0 then '+' else '' end, p_qty, nm, n));
  return n;
end $$;

create or replace function public.admin_give_rune(p_char uuid, p_kind text, p_rank int default 1, p_refine int default 0, p_count int default 1)
returns int
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); c public.characters := public.admin_target(p_char); nm text;
begin
  select name into nm from public.rune_kinds where id = p_kind;
  if nm is null then raise exception 'Unknown rune'; end if;
  if p_rank is null or p_rank not between 1 and 10 then raise exception 'Rank must be 1 to 10'; end if;
  if p_refine is null or p_refine < 0 or p_refine > 1000000 then raise exception 'Refine must be 0 to 1,000,000'; end if;
  if p_count is null or p_count not between 1 and 50 then raise exception 'Count must be 1 to 50'; end if;
  insert into public.character_runes (character_id, kind, rank, refine)
    select c.id, p_kind, p_rank, p_refine from generate_series(1, p_count);
  perform public.write_log(c.id, 'info', format('The keepers of Thornvale granted you %s x %s (rank %s).', p_count, nm, p_rank));
  perform public.admin_note(who, c, 'rune', format('+%s %s rank %s, refine %s', p_count, nm, p_rank, p_refine));
  return p_count;
end $$;

create or replace function public.admin_take_rune(p_char uuid, p_rune bigint) returns void
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); c public.characters := public.admin_target(p_char); r public.character_runes; nm text;
begin
  select * into r from public.character_runes where id = p_rune and character_id = c.id;
  if r.id is null then raise exception 'No such rune'; end if;
  select name into nm from public.rune_kinds where id = r.kind;
  delete from public.character_runes where id = r.id;
  if r.socketed_in is not null then perform public.rune_sync(r.socketed_in); end if;
  perform public.admin_note(who, c, 'rune', format('took %s rank %s', nm, r.rank));
end $$;

-- Sets a proficiency to a level (0-100).
create or replace function public.admin_set_prof(p_char uuid, p_prof text, p_level int) returns int
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); c public.characters := public.admin_target(p_char); nm text;
begin
  select name into nm from public.proficiencies where id = p_prof;
  if nm is null then raise exception 'Unknown proficiency'; end if;
  if p_level is null or p_level not between 0 and 100 then raise exception 'Level must be 0 to 100'; end if;
  insert into public.character_proficiencies (character_id, prof_id, xp) values (c.id, p_prof, public.prof_xp_for(p_level))
  on conflict (character_id, prof_id) do update set xp = excluded.xp;
  perform public.admin_note(who, c, 'proficiency', format('%s set to %s', nm, p_level));
  return p_level;
end $$;

-- Moves a hero to a place at once: stops hunting, travelling and walking, and reveals the place.
create or replace function public.admin_teleport(p_char uuid, p_zone text) returns text
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); c public.characters := public.admin_target(p_char); z public.zones;
begin
  select * into z from public.zones where id = p_zone;
  if z.id is null then raise exception 'Unknown place'; end if;
  if exists (select 1 from public.battles where character_id = c.id and status = 'active') then
    raise exception '% is in a fight. Try again when it ends.', c.name;
  end if;
  update public.characters set location = z.id, action = null, action_zone = null, action_ends_at = null,
    walk_to = null, city_spot = null, route = '{}', road_from = null, road_ambush_at = null,
    road_ambush_monster = null, travel_left = null,
    discovered = case when z.id = any(discovered) then discovered else array_append(discovered, z.id) end
   where id = c.id;
  perform public.write_log(c.id, 'info', format('The keepers of Thornvale carried you to %s.', z.name));
  perform public.admin_note(who, c, 'teleport', format('moved to %s', z.name));
  return z.name;
end $$;

create or replace function public.admin_fill_mana(p_char uuid) returns void
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); c public.characters := public.admin_target(p_char);
begin
  update public.characters set mana = null, mana_updated_at = now() where id = c.id;
  perform public.admin_note(who, c, 'mana', 'mana filled');
end $$;

-- Sets a horse's training (gait, bags, barding) to any level.
create or replace function public.admin_train_mount(p_char uuid, p_inv bigint, p_gait int, p_bags int, p_barding int) returns void
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); c public.characters := public.admin_target(p_char); i public.inventory; t public.item_templates;
begin
  select * into i from public.inventory where id = p_inv and character_id = c.id;
  select * into t from public.item_templates where id = i.item_id;
  if i.id is null or t.slot <> 'mount' then raise exception 'That is not one of their horses'; end if;
  if least(p_gait, p_bags, p_barding) < 0 or greatest(p_gait, p_bags, p_barding) > 1000 then
    raise exception 'Training levels must be 0 to 1,000';
  end if;
  update public.inventory set mount_train = jsonb_build_object('gait', p_gait, 'bags', p_bags, 'barding', p_barding)
   where id = i.id;
  perform public.admin_note(who, c, 'mount', format('%s trained to gait %s, bags %s, barding %s', t.name, p_gait, p_bags, p_barding));
end $$;

-- ---------------------------------------------------------------------------
-- The world
-- ---------------------------------------------------------------------------

create or replace function public.admin_overview() returns json
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_check();
  return json_build_object(
    'heroes', (select count(*) from public.characters),
    'online', (select count(*) from public.characters where seen_at > now() - interval '5 minutes'),
    'today', (select count(*) from public.characters where seen_at > now() - interval '24 hours'),
    'new_week', (select count(*) from public.characters where created_at > now() - interval '7 days'),
    'guests', (select count(*) from public.characters c join auth.users u on u.id = c.user_id where u.is_anonymous),
    'gold', (select coalesce(sum(gold), 0) from public.characters),
    'treasuries', (select coalesce(sum(treasury), 0) from public.guilds),
    'guilds', (select count(*) from public.guilds),
    'settlements', (select count(*) from public.settlements),
    'guild_lands', (select count(*) from public.regions where owner_kind = 'guild'),
    'sieges', (select count(*) from public.sieges where status = 'pending'),
    'auctions', (select count(*) from public.auction_listings),
    'top', coalesce((select json_agg(t) from (select name, level, class from public.characters
                     order by level desc, xp desc limit 5) t), '[]')
  );
end $$;

create or replace function public.admin_guilds() returns json
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_check();
  return coalesce((select json_agg(r order by r.members desc, r.name) from (
    select g.id, g.name, g.tag, g.color, g.treasury,
           (select count(*) from public.guild_members m where m.guild_id = g.id) as members,
           (select count(*) from public.regions r where r.owner_kind = 'guild' and r.owner_ref = g.id::text) as lands,
           (select count(*) from public.settlements s where s.guild_id = g.id) as settlements
      from public.guilds g) r), '[]');
end $$;

create or replace function public.admin_guild(p_guild uuid) returns json
language plpgsql stable security definer set search_path = public as $$
declare g public.guilds;
begin
  perform public.admin_check();
  select * into g from public.guilds where id = p_guild;
  if g.id is null then raise exception 'No such guild'; end if;
  return json_build_object(
    'guild', row_to_json(g),
    'members', coalesce((select json_agg(json_build_object('id', c.id, 'name', c.name, 'level', c.level, 'rank', m.rank)
                 order by (m.rank = 'leader') desc, (m.rank = 'officer') desc, c.level desc)
                 from public.guild_members m join public.characters c on c.id = m.character_id where m.guild_id = g.id), '[]'),
    'storehouse', coalesce((select json_agg(json_build_object('id', r.id, 'name', r.name, 'qty', gr.qty) order by r.kind, r.tier)
                 from public.guild_resources gr join public.resources r on r.id = gr.resource_id
                 where gr.guild_id = g.id and gr.qty > 0), '[]'),
    'lands', coalesce((select json_agg(json_build_object('id', r.id, 'name', r.name) order by r.name)
                 from public.regions r where r.owner_kind = 'guild' and r.owner_ref = g.id::text), '[]'),
    'settlements', coalesce((select json_agg(json_build_object('id', s.id, 'name', s.name, 'type', s.type, 'level', s.level,
                   'soldiers', s.soldiers, 'region', s.region, 'region_name', (select name from public.regions where id = s.region),
                   'facilities', case when s.type = 'city' then (select coalesce(json_agg(f.id order by f.sort), '[]')
                      from public.city_facilities f
                     where exists (select 1 from public.city_spots cs where cs.id = 'c' || s.id || '_' || f.id)) end)
                 order by s.id) from public.settlements s where s.guild_id = g.id), '[]')
  );
end $$;

-- Positive gives, negative takes (never below 0).
create or replace function public.admin_guild_gold(p_guild uuid, p_amount bigint) returns bigint
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); g public.guilds; n bigint;
begin
  select * into g from public.guilds where id = p_guild;
  if g.id is null then raise exception 'No such guild'; end if;
  if p_amount is null or p_amount = 0 or abs(p_amount) > 1000000000000 then raise exception 'Amount must not be 0'; end if;
  update public.guilds set treasury = greatest(0, treasury + p_amount) where id = g.id returning treasury into n;
  perform public.admin_note_world(who, g.name, 'guild_gold', format('%s%s treasury gold (now %s)', case when p_amount > 0 then '+' else '' end, p_amount, n));
  return n;
end $$;

create or replace function public.admin_guild_resource(p_guild uuid, p_res text, p_qty bigint) returns bigint
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); g public.guilds; nm text; n bigint;
begin
  select * into g from public.guilds where id = p_guild;
  if g.id is null then raise exception 'No such guild'; end if;
  select name into nm from public.resources where id = p_res;
  if nm is null then raise exception 'Unknown resource'; end if;
  if p_qty is null or p_qty = 0 or abs(p_qty) > 1000000000000 then raise exception 'Amount must not be 0'; end if;
  insert into public.guild_resources (guild_id, resource_id, qty) values (g.id, p_res, greatest(0, p_qty))
  on conflict (guild_id, resource_id) do update set qty = greatest(0, guild_resources.qty + p_qty)
  returning qty into n;
  perform public.admin_note_world(who, g.name, 'guild_resource', format('%s%s %s in the storehouse (now %s)', case when p_qty > 0 then '+' else '' end, p_qty, nm, n));
  return n;
end $$;

-- Lands: owner, ruler and economy at a glance.
create or replace function public.admin_lands() returns json
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_check();
  return coalesce((select json_agg(json_build_object('id', r.id, 'name', r.name, 'min_level', r.min_level,
      'owner_kind', r.owner_kind, 'owner_name', r.owner_name, 'owner_ref', r.owner_ref, 'contestable', r.contestable,
      'population', round(e.population), 'food', round(e.food), 'stability', round(e.stability),
      'settlements', (select count(*) from public.settlements s where s.region = r.id),
      'siege', (select s.id from public.sieges s where s.region = r.id and s.status = 'pending'))
    order by r.min_level, r.name)
    from public.regions r left join public.land_economy e on e.region = r.id
    where r.open and not r.water), '[]');
end $$;

-- Hands a land to a guild, or back to its lore ruler when p_guild is null.
create or replace function public.admin_land_owner(p_region text, p_guild uuid) returns void
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); r public.regions; gname text;
begin
  select * into r from public.regions where id = p_region;
  if r.id is null then raise exception 'Unknown land'; end if;
  if p_guild is not null then
    select name into gname from public.guilds where id = p_guild;
    if gname is null then raise exception 'No such guild'; end if;
  end if;
  perform public.land_set_owner(r.id, p_guild);
  perform public.admin_note_world(who, r.name, 'land_owner', coalesce('given to ' || gname, 'returned to ' || coalesce(r.ruler_name, 'the wild')));
end $$;

create or replace function public.admin_land_economy(p_region text, p_pop numeric, p_food numeric, p_stab numeric) returns void
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); r public.regions;
begin
  select * into r from public.regions where id = p_region;
  if r.id is null then raise exception 'Unknown land'; end if;
  if least(p_pop, p_food) < 0 or p_stab not between 0 and 100 then raise exception 'Population and food must be 0 or more, stability 0 to 100'; end if;
  perform public.economy_tick(r.id);
  insert into public.land_economy (region, population, food, stability, updated_at) values (r.id, p_pop, p_food, p_stab, now())
  on conflict (region) do update set population = excluded.population, food = excluded.food,
    stability = excluded.stability, updated_at = now();
  perform public.admin_note_world(who, r.name, 'land_economy', format('population %s, food %s, stability %s', p_pop, p_food, p_stab));
end $$;

create or replace function public.admin_settlement_set(p_id bigint, p_level int, p_soldiers int) returns void
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); s public.settlements;
begin
  select * into s from public.settlements where id = p_id;
  if s.id is null then raise exception 'No such settlement'; end if;
  if p_level is null or p_level < 1 or p_level > 1000 then raise exception 'Level must be 1 to 1,000'; end if;
  if p_soldiers is null or p_soldiers < 0 or p_soldiers > 1000000 then raise exception 'Soldiers must be 0 to 1,000,000'; end if;
  update public.settlements set level = p_level, soldiers = p_soldiers, rest_until = null where id = s.id;
  perform public.admin_note_world(who, s.name, 'settlement', format('level %s, %s soldiers', p_level, p_soldiers));
end $$;

create or replace function public.admin_settlement_delete(p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); s public.settlements;
begin
  select * into s from public.settlements where id = p_id;
  if s.id is null then raise exception 'No such settlement'; end if;
  update public.characters set location = (select entry from public.regions where id = s.region),
         city_spot = null, walk_to = null, action = null, action_zone = null, action_ends_at = null
   where location = s.zone and s.zone is not null;
  delete from public.city_spots where id like 'c' || s.id || '\_%';
  delete from public.settlements where id = s.id;
  perform public.admin_note_world(who, s.name, 'settlement', 'deleted');
end $$;

-- Adds (for free) or removes a building or trainer in a guild city.
create or replace function public.admin_city_facility(p_id bigint, p_fac text, p_add boolean) returns void
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); s public.settlements; f public.city_facilities; spot text;
begin
  select * into s from public.settlements where id = p_id and type = 'city';
  if s.id is null or s.zone is null then raise exception 'No such city'; end if;
  select * into f from public.city_facilities where id = p_fac;
  if f.id is null then raise exception 'Unknown building'; end if;
  spot := 'c' || s.id || '_' || f.id;
  if p_add then
    insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort)
      values (spot, s.zone, f.name, f.kind, f.npc, f.area, f.x, f.y, f.blurb, f.sort)
    on conflict (id) do nothing;
  else
    update public.characters set city_spot = null, walk_to = null where city_spot = spot or walk_to = spot;
    delete from public.city_spots where id = spot;
  end if;
  perform public.admin_note_world(who, s.name, 'city', format('%s %s', case when p_add then 'added' else 'removed' end, f.name));
end $$;

create or replace function public.admin_siege_cancel(p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); s public.sieges; land text;
begin
  select * into s from public.sieges where id = p_id and status = 'pending';
  if s.id is null then raise exception 'No such siege running'; end if;
  select name into land from public.regions where id = s.region;
  update public.sieges set status = 'cancelled', resolved_at = now() where id = s.id;
  perform public.system_chat(format('The siege of %s was called off by the keepers of Thornvale.', land));
  perform public.admin_note_world(who, land, 'siege', 'siege cancelled');
end $$;

create or replace function public.admin_announce(p_text text) returns void
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check();
begin
  if coalesce(trim(p_text), '') = '' then raise exception 'Write something to announce'; end if;
  perform public.system_chat(trim(p_text));
  perform public.admin_note_world(who, 'everyone', 'announce', trim(p_text));
end $$;

-- ---------------------------------------------------------------------------
-- Rights
-- ---------------------------------------------------------------------------

do $$
declare fn text;
begin
  foreach fn in array array[
    'admin_find2(text, text)', 'admin_hero_more(uuid)', 'admin_give_resource(uuid, text, int)',
    'admin_give_consumable(uuid, text, int)', 'admin_give_rune(uuid, text, int, int, int)', 'admin_take_rune(uuid, bigint)',
    'admin_set_prof(uuid, text, int)', 'admin_teleport(uuid, text)', 'admin_fill_mana(uuid)',
    'admin_train_mount(uuid, bigint, int, int, int)', 'admin_overview()', 'admin_guilds()', 'admin_guild(uuid)',
    'admin_guild_gold(uuid, bigint)', 'admin_guild_resource(uuid, text, bigint)', 'admin_lands()',
    'admin_land_owner(text, uuid)', 'admin_land_economy(text, numeric, numeric, numeric)',
    'admin_settlement_set(bigint, int, int)', 'admin_settlement_delete(bigint)',
    'admin_city_facility(bigint, text, boolean)', 'admin_siege_cancel(bigint)', 'admin_announce(text)']
  loop
    execute format('revoke execute on function public.%s from public, anon', fn);
    execute format('grant execute on function public.%s to authenticated', fn);
  end loop;
end $$;
