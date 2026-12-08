-- v0.3.5: cities are places you travel to, you walk to each service inside,
-- and classes are earned from trainers in the city's class hall.
--
-- Cities
--   * A city is a zone with city = true (Hearthmoor for now). It sits on the
--     travel map like any other place, next to Mossy Hollow and the Old Mill
--     Road. It has no monsters.
--   * Inside a city you stand at one spot (characters.city_spot). Arriving puts
--     you at the gate. Walking to another spot takes a few seconds
--     (action = 'walk', distance from the spots' x/y, 1 unit = 1 second).
--   * Every city service checks that you stand at the right spot and are not
--     busy: quests (the quest giver's spot), apothecary, smith (upgrades and
--     repairs), auction house, and the class trainers.
--   * To add a city later: insert a zone with city = true, its paths and its
--     city_spots rows. Trainers and quest givers are matched by npc, so a
--     Warden trainer in any city serves every Warden.
--
-- Classes
--   * New heroes start classless (class is null) with even stats and a plain
--     cudgel. They fight with basic attacks and universal skills.
--   * Each class has a trainer in the class hall. Their initiation quest is
--     doable at level 1. Handing it in makes you that class: stats go back to
--     the class's base and every stat point you spent is refunded, your skill
--     tree and path are cleared, class skills of any old class are forgotten
--     (their skill points come back), and you get the class's first skill and
--     starter weapon.
--   * Switching class (Arsen: allowed, but very expensive) is the same quest at
--     another trainer plus class_switch_cost() gold, paid on hand-in.
--   * Only your own class trainer resets stats or the skill tree (25 gold per
--     level each). reset_perks() is no longer callable by players.
--
-- Gating is done with thin wrappers: the old functions are renamed to *_core
-- (not callable by players) and the public name checks the spot first. A
-- later migration that redefines one of these public names must keep the
-- city_require() call.

-- ---------------------------------------------------------------------------
-- Schema
-- ---------------------------------------------------------------------------

alter table public.zones add column city boolean not null default false;

insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city) values
('hearthmoor', 'Hearthmoor', 'The last walls before the thorns. Smiths, healers, traders and the old class hall, behind a gate that still shuts at night.',
 1, 10, 0, true);

insert into public.zone_paths (a, b, seconds) values
('hearthmoor', 'mossy_hollow', 45),
('hearthmoor', 'old_mill_road', 90);

create table public.city_spots (
  id     text primary key,
  city   text not null references public.zones(id),
  name   text not null,
  kind   text not null check (kind in ('gate','quests','apothecary','smith','auction','trainer')),
  npc    text,                 -- quest giver or trainer: captain, mag, wren, board, warden, arcanist, ranger
  area   text not null default 'town' check (area in ('town','class_hall')),
  x      int  not null,
  y      int  not null,
  blurb  text,
  sort   int  not null default 0
);
alter table public.city_spots enable row level security;
create policy "content is public" on public.city_spots for select using (true);
grant select on public.city_spots to anon, authenticated;

insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort) values
('hm_gate',      'hearthmoor', 'City gate',        'gate',       null,       'town',       0,   0, 'Where the road comes in, and where it goes back out.', 1),
('hm_board',     'hearthmoor', 'Bounty board',     'quests',     'board',    'town',       4,   3, 'Nailed to the gatehouse wall, under a lantern.', 2),
('hm_watch',     'hearthmoor', 'Watch house',      'quests',     'captain',  'town',       7,  -5, 'Captain Brannoc keeps the Watch here.', 3),
('hm_apothecary','hearthmoor', 'Apothecary',       'apothecary', null,       'town',      11,   4, 'Bandages, salves and tonics for your belt.', 4),
('hm_herbs',     'hearthmoor', 'Herb garden',      'quests',     'mag',      'town',      13,   9, 'Old Mag''s garden behind the apothecary.', 5),
('hm_smithy',    'hearthmoor', 'Smithy',           'smith',      null,       'town',      15,  -7, 'Repairs and upgrades. Mind the sparks.', 6),
('hm_chapel',    'hearthmoor', 'Chapel steps',     'quests',     'wren',     'town',      19,  11, 'Sister Wren tends the city''s small chapel.', 7),
('hm_market',    'hearthmoor', 'Auction house',    'auction',    null,       'town',      21,   0, 'The market hall where adventurers trade their finds.', 8),
('hm_warden',    'hearthmoor', 'Warden trainer',   'trainer',    'warden',   'class_hall', 27,  -8, null, 9),
('hm_arcanist',  'hearthmoor', 'Arcanist trainer', 'trainer',    'arcanist', 'class_hall', 30,  -5, null, 10),
('hm_ranger',    'hearthmoor', 'Ranger trainer',   'trainer',    'ranger',   'class_hall', 33,  -8, null, 11);

alter table public.characters
  add column city_spot text references public.city_spots(id),
  add column walk_to   text references public.city_spots(id);
alter table public.characters drop constraint characters_action_check;
alter table public.characters add constraint characters_action_check
  check (action in ('hunt', 'fight', 'travel', 'walk'));
alter table public.characters alter column class drop not null;
alter table public.characters alter column location set default 'hearthmoor';
alter table public.characters alter column discovered set default '{hearthmoor}';

-- Everyone already knows where the city is.
update public.characters set discovered = discovered || 'hearthmoor'::text where not ('hearthmoor' = any(discovered));

-- Arriving in a city puts you at its gate; leaving forgets where you stood.
create or replace function public.city_spot_on_move() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.location is distinct from old.location then
    new.city_spot := (select s.id from public.city_spots s where s.city = new.location and s.kind = 'gate' order by s.sort limit 1);
    new.walk_to := null;
  end if;
  return new;
end $$;
create trigger city_spot_on_move before update of location on public.characters
  for each row execute function public.city_spot_on_move();

-- The plain weapon of a classless hero.
-- Sturdier than the class weapons, since a classless hero has no class bonus
-- (simulated: wins about 9 in 10 fights against level 1 monsters, none at level 2).
insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, vit, value, flavor) values
('oak_cudgel', 'Oak Cudgel', 'weapon', 'common', 1, 6, 3, 4, 2, 'A stout branch with a leather grip. It answers every question the same way.');

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

create or replace function public.class_base(cls text) returns int[]
language sql immutable as $$
  select case cls when 'warden' then array[7,3,2,7] when 'arcanist' then array[2,4,8,4]
                  when 'ranger' then array[3,8,2,5] else array[4,4,4,5] end
$$;

create or replace function public.class_weapon(cls text) returns text
language sql immutable as $$
  select case cls when 'warden' then 'rusty_sword' when 'arcanist' then 'ash_wand'
                  when 'ranger' then 'hunting_bow' else 'oak_cudgel' end
$$;

create or replace function public.class_name(cls text) returns text
language sql immutable as $$
  select case cls when 'warden' then 'Warden' when 'arcanist' then 'Arcanist' when 'ranger' then 'Ranger' else 'classless' end
$$;

-- 'a Warden', 'an Arcanist'
create or replace function public.class_a(cls text) returns text
language sql immutable as $$ select case cls when 'arcanist' then 'an ' else 'a ' end || public.class_name(cls) $$;

create or replace function public.reset_stats_cost(lvl int) returns int language sql immutable as $$ select 25 * lvl $$;
create or replace function public.reset_tree_cost(lvl int) returns int language sql immutable as $$ select 25 * lvl $$;
-- Arsen: switching class must cost very much.
create or replace function public.class_switch_cost(lvl int) returns int language sql immutable as $$ select 1000 * lvl $$;

create or replace function public.walk_seconds(a public.city_spots, b public.city_spots) returns int
language sql immutable as $$
  select greatest(3, round(sqrt(power(a.x - b.x, 2) + power(a.y - b.y, 2))))::int
$$;

-- Finishes a walk whose time is up.
create or replace function public.city_settle(cid uuid) returns void
language sql volatile security definer set search_path = public as $$
  update public.characters
     set city_spot = walk_to, walk_to = null, action = null, action_zone = null,
         action_started_at = null, action_ends_at = null
   where id = cid and action = 'walk' and action_ends_at <= now()
$$;

-- Raises unless the hero is idle in a city at a spot of this kind (and npc).
-- Returns the fresh character row.
create or replace function public.city_require(p_kind text, p_npc text default null)
returns public.characters language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; s public.city_spots; want text;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  perform public.city_settle(c.id);
  select * into c from public.characters where id = c.id;
  want := case p_kind
    when 'apothecary' then 'the apothecary' when 'smith' then 'the smithy' when 'auction' then 'the auction house'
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

-- ---------------------------------------------------------------------------
-- Walking inside a city
-- ---------------------------------------------------------------------------

create or replace function public.city_walk(p_spot text) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare c public.characters; a public.city_spots; b public.city_spots; secs int; ends timestamptz;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  perform public.city_settle(c.id);
  select * into c from public.characters where id = c.id;
  if c.action is not null and c.action <> 'walk' then raise exception 'You are busy'; end if;
  select * into b from public.city_spots where id = p_spot;
  if b.id is null or b.city <> c.location then raise exception 'That is not in this city'; end if;
  select * into a from public.city_spots where id = c.city_spot;
  if a.id is null then
    select * into a from public.city_spots where city = c.location and kind = 'gate' order by sort limit 1;
  end if;
  if a.id = b.id and c.action is null then raise exception 'You are already there'; end if;
  -- Changing your mind mid-walk: you set off again from where you started.
  secs := case when a.id = b.id then 1 else public.walk_seconds(a, b) end;
  ends := now() + make_interval(secs => secs);
  update public.characters
     set city_spot = a.id, walk_to = b.id, action = 'walk', action_zone = null,
         action_started_at = now(), action_ends_at = ends
   where id = c.id;
  return ends;
end $$;

-- sync() also finishes walks. The old body lives on as sync_core().
alter function public.sync() rename to sync_core;
create or replace function public.sync() returns json
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters;
begin
  c := public.my_character();
  if c.id is not null then perform public.city_settle(c.id); end if;
  return public.sync_core();
end $$;
-- finish_hunt() called public.sync() by name, so it now goes through the wrapper.

-- ---------------------------------------------------------------------------
-- New heroes: classless, at the gate of Hearthmoor
-- ---------------------------------------------------------------------------

create or replace function public.create_character(p_name text, p_class text)
returns uuid language plpgsql security definer set search_path = public as $$
declare cid uuid; s int[] := public.class_base(null);
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if exists (select 1 from public.characters where user_id = auth.uid()) then
    raise exception 'You already have a hero';
  end if;
  if p_name !~ '^[A-Za-z][A-Za-z0-9_]{2,15}$' then
    raise exception 'Name must be 3-16 letters, numbers or _ and start with a letter';
  end if;
  if exists (select 1 from public.characters where lower(name) = lower(p_name)) then
    raise exception 'That name is taken';
  end if;
  -- p_class is ignored: every hero starts classless and earns a class from a trainer.
  insert into public.characters (user_id, name, class, str, agi, intellect, vit, hp, location, discovered, city_spot)
  values (auth.uid(), p_name, null, s[1], s[2], s[3], s[4], 1, 'hearthmoor', '{hearthmoor}', 'hm_gate')
  returning id into cid;
  insert into public.inventory (character_id, item_id, equipped) values (cid, public.class_weapon(null), true);
  -- One universal skill to start with, free (class skills come with the class).
  insert into public.character_skills (character_id, skill_id, equipped, points_paid)
  select cid, s.id, true, 0 from public.skills s where s.id = 'heavy_blow'
  on conflict do nothing;
  update public.characters set hp = (select max_hp from public.char_stats(cid)) where id = cid;
  perform public.write_log(cid, 'info',
    'You arrive at the gate of Hearthmoor with a cudgel and your name. The trainers in the class hall are looking for recruits.');
  perform public.system_chat(format('%s has arrived in Thornvale.', p_name));
  return cid;
end $$;

-- ---------------------------------------------------------------------------
-- Classless heroes can't touch class trees, paths or skills
-- ---------------------------------------------------------------------------

create or replace function public.skill_open(c public.characters, s public.skills) returns boolean
language sql immutable as $$
  select coalesce(s.scope = 'universal' or (s.scope = 'class' and s.class = c.class)
      or (s.scope = 'subclass' and s.subclass is not distinct from c.subclass and c.subclass is not null), false)
$$;

alter function public.learn_perk(text) rename to learn_perk_core;
create or replace function public.learn_perk(p_perk text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.class is null then raise exception 'You have no class yet. Visit a trainer in the class hall'; end if;
  if (select p.class from public.perks p where p.id = p_perk) is distinct from c.class then
    raise exception 'That perk is not in your tree';
  end if;
  perform public.learn_perk_core(p_perk);
end $$;

alter function public.choose_subclass(text) rename to choose_subclass_core;
create or replace function public.choose_subclass(p_subclass text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.class is null then raise exception 'You have no class yet. Visit a trainer in the class hall'; end if;
  perform public.choose_subclass_core(p_subclass);
end $$;

-- ---------------------------------------------------------------------------
-- City services, now only at their spot
-- ---------------------------------------------------------------------------

alter function public.buy_consumable(text, int) rename to buy_consumable_core;
create or replace function public.buy_consumable(p_id text, p_qty int) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.city_require('apothecary');
  perform public.buy_consumable_core(p_id, p_qty);
end $$;

alter function public.upgrade_item(bigint) rename to upgrade_item_core;
create or replace function public.upgrade_item(p_inventory_id bigint) returns int
language plpgsql security definer set search_path = public as $$
begin
  perform public.city_require('smith');
  return public.upgrade_item_core(p_inventory_id);
end $$;

alter function public.repair_items(bigint) rename to repair_items_core;
create or replace function public.repair_items(p_inventory_id bigint default null) returns int
language plpgsql security definer set search_path = public as $$
begin
  perform public.city_require('smith');
  return public.repair_items_core(p_inventory_id);
end $$;

alter function public.auction_list(bigint, int) rename to auction_list_core;
create or replace function public.auction_list(p_inventory_id bigint, p_price int) returns bigint
language plpgsql security definer set search_path = public as $$
begin
  perform public.city_require('auction');
  return public.auction_list_core(p_inventory_id, p_price);
end $$;

alter function public.auction_buy(bigint) rename to auction_buy_core;
create or replace function public.auction_buy(p_listing bigint) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.city_require('auction');
  perform public.auction_buy_core(p_listing);
end $$;

alter function public.auction_cancel(bigint) rename to auction_cancel_core;
create or replace function public.auction_cancel(p_listing bigint) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.city_require('auction');
  perform public.auction_cancel_core(p_listing);
end $$;

-- Browsing stays open from anywhere (it is only a look), buying is not.

-- ---------------------------------------------------------------------------
-- Class trainers: initiation quests
-- ---------------------------------------------------------------------------

alter table public.quests add column reward_class text check (reward_class in ('warden','arcanist','ranger'));

insert into public.quests (id, npc, title, intro, min_level, max_level, requires, kind, target, need, target_level,
                           reward_gold, reward_xp, reward_class, repeatable, sort) values
('init_warden', 'warden', 'The Shield Oath',
 'A Warden stands where others run. Go to Mossy Hollow and break five Moss Beetles. They are slow and hard, like the work. Come back with your arms aching.',
 1, null, null, 'kill', 'moss_beetle', 5, 1, 15, 30, 'warden', true, 1),
('init_arcanist', 'arcanist', 'Sap of the Thorn',
 'The thorns carry an old fire in their sap, and so does everything that feeds on them. Win five fights in Mossy Hollow and let me see if the ember takes to you.',
 1, null, null, 'zone', 'mossy_hollow', 5, 1, 15, 30, 'arcanist', true, 1),
('init_ranger', 'ranger', 'The First Hunt',
 'Every Ranger starts with rats. Track down six Thornrats in Mossy Hollow, clean kills only, and we will talk about the bow.',
 1, null, null, 'kill', 'thornrat', 6, 1, 15, 30, 'ranger', true, 1);

-- Makes a hero a member of a class (from classless or from another class).
create or replace function public.initiate_class(cid uuid, cls text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; old_base int[]; nb int[]; refund int; used int;
begin
  select * into c from public.characters where id = cid for update;
  old_base := public.class_base(c.class);
  nb := public.class_base(cls);
  refund := greatest(0, (c.str + c.agi + c.intellect + c.vit) - (old_base[1] + old_base[2] + old_base[3] + old_base[4]));
  delete from public.character_perks where character_id = cid;
  -- Class and path skills of the old class go; their skill points come back.
  delete from public.character_skills cs using public.skills s
   where s.id = cs.skill_id and cs.character_id = cid and s.scope <> 'universal';
  update public.characters
     set class = cls, subclass = null, str = nb[1], agi = nb[2], intellect = nb[3], vit = nb[4],
         stat_points = stat_points + refund
   where id = cid;
  select count(*) into used from public.character_skills where character_id = cid and equipped;
  insert into public.character_skills (character_id, skill_id, equipped, points_paid)
  select cid, s.id, used < public.skill_slots(c.level), 0 from public.skills s
   where s.scope = 'class' and s.class = cls and s.min_level = 1
  on conflict do nothing;
  -- The class's weapon, in hand. Whatever you held goes back in your bag.
  update public.inventory i set equipped = false
    from public.item_templates t
   where t.id = i.item_id and i.character_id = cid and i.equipped and t.slot = 'weapon';
  insert into public.inventory (character_id, item_id, equipped) values (cid, public.class_weapon(cls), true);
  update public.characters set hp = least(hp, (select max_hp from public.char_stats(cid))) where id = cid;
  -- Other initiations you had going are dropped.
  delete from public.character_quests cq using public.quests q
   where q.id = cq.quest_id and cq.character_id = cid and q.reward_class is not null and cq.status in ('active','ready');
  perform public.write_log(cid, 'level', format(
    'You are now %s. Your stats are set to the %s base and %s stat point%s are yours to spend again. Your skill tree is empty and ready.',
    public.class_a(cls), public.class_name(cls), refund, case when refund = 1 then '' else 's' end));
end $$;

alter function public.accept_quest(text) rename to accept_quest_core;
create or replace function public.accept_quest(p_id text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; q public.quests;
begin
  select * into q from public.quests where id = p_id;
  if q.id is null then raise exception 'Unknown quest'; end if;
  c := public.city_require(case when q.reward_class is not null then 'trainer' else 'quests' end, q.npc);
  if q.reward_class is not null then
    if c.class = q.reward_class then raise exception 'You are already %', public.class_a(c.class); end if;
    -- Initiations can be taken again (to switch back later); no bounty cooldown.
    delete from public.character_quests where character_id = c.id and quest_id = q.id and status = 'claimed';
  end if;
  perform public.accept_quest_core(p_id);
end $$;

alter function public.claim_quest(text) rename to claim_quest_core;
create or replace function public.claim_quest(p_id text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; q public.quests; cost int := 0;
begin
  select * into q from public.quests where id = p_id;
  if q.id is null then raise exception 'Unknown quest'; end if;
  c := public.city_require(case when q.reward_class is not null then 'trainer' else 'quests' end, q.npc);
  if q.reward_class is not null then
    if c.class = q.reward_class then raise exception 'You are already %', public.class_a(c.class); end if;
    if c.class is not null then
      cost := public.class_switch_cost(c.level);
      if c.gold < cost then
        raise exception 'Switching from % to % costs % gold', public.class_name(c.class), public.class_name(q.reward_class), cost;
      end if;
    end if;
  end if;
  perform public.claim_quest_core(p_id);
  if q.reward_class is not null then
    if cost > 0 then
      update public.characters set gold = gold - cost where id = c.id;
      perform public.write_log(c.id, 'info', format('You paid %s gold to leave the ways of the %s.', cost, public.class_name(c.class)));
    end if;
    perform public.initiate_class(c.id, q.reward_class);
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- Resets, only at your own class trainer
-- ---------------------------------------------------------------------------

create or replace function public.trainer_reset_stats() returns int
language plpgsql security definer set search_path = public as $$
declare c public.characters; b int[]; refund int; cost int;
begin
  c := public.city_require('trainer', null);
  if c.class is not null and (select npc from public.city_spots where id = c.city_spot) is distinct from c.class then
    raise exception 'Only the % trainer can reset %', public.class_name(c.class), public.class_a(c.class);
  end if;
  b := public.class_base(c.class);
  refund := (c.str + c.agi + c.intellect + c.vit) - (b[1] + b[2] + b[3] + b[4]);
  if refund <= 0 then raise exception 'Nothing to reset. Your stats are already at the base'; end if;
  cost := public.reset_stats_cost(c.level);
  if c.gold < cost then raise exception 'Resetting your stats costs % gold', cost; end if;
  perform public.set_hp(c.id, public.current_hp(c.id));
  update public.characters
     set str = b[1], agi = b[2], intellect = b[3], vit = b[4], stat_points = stat_points + refund, gold = gold - cost
   where id = c.id;
  update public.characters set hp = least(hp, (select max_hp from public.char_stats(c.id))) where id = c.id;
  perform public.write_log(c.id, 'info', format('Your trainer works the habits out of you. %s stat points to spend again (%s gold).', refund, cost));
  return cost;
end $$;

create or replace function public.trainer_reset_tree() returns int
language plpgsql security definer set search_path = public as $$
declare c public.characters;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.class is null then raise exception 'You have no class, so you have no tree to reset'; end if;
  perform public.city_require('trainer', c.class);
  return public.reset_perks();
end $$;

-- ---------------------------------------------------------------------------
-- What the City tab needs besides get_city_state()
-- ---------------------------------------------------------------------------

create or replace function public.get_town() returns json
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; b int[];
begin
  c := public.my_character();
  if c.id is null then return null; end if;
  perform public.city_settle(c.id);
  select * into c from public.characters where id = c.id;
  b := public.class_base(c.class);
  return json_build_object(
    'spot', c.city_spot,
    'walk_to', c.walk_to,
    'reset_stats_cost', public.reset_stats_cost(c.level),
    'reset_tree_cost', public.reset_tree_cost(c.level),
    'class_switch_cost', public.class_switch_cost(c.level),
    'stats_spent', greatest(0, (c.str + c.agi + c.intellect + c.vit) - (b[1] + b[2] + b[3] + b[4])),
    'tree_spent', coalesce((select sum(rank) from public.character_perks where character_id = c.id), 0),
    'initiations', coalesce((select json_agg(json_build_object(
        'id', q.id, 'npc', q.npc, 'title', q.title, 'intro', q.intro, 'kind', q.kind, 'target', q.target,
        'need', q.need, 'reward_gold', q.reward_gold, 'reward_xp', q.reward_xp, 'reward_class', q.reward_class,
        'status', case when cq.status in ('active','ready') then cq.status end,
        'progress', case when cq.status in ('active','ready') then cq.progress else 0 end) order by q.sort, q.id)
      from public.quests q
      left join public.character_quests cq on cq.quest_id = q.id and cq.character_id = c.id
      where q.reward_class is not null), '[]'::json)
  );
end $$;

-- ---------------------------------------------------------------------------
-- Existing heroes become classless too (Arsen: "reset all")
-- Levels, XP, gold, gear and quests stay. Every stat point above the class
-- base, every passive point and the skill points paid for class and path
-- skills come back. Gold paid for those skills does not.
-- ---------------------------------------------------------------------------

update public.characters c set
  stat_points = c.stat_points + greatest(0, (c.str + c.agi + c.intellect + c.vit)
                - (select b[1] + b[2] + b[3] + b[4] from (select public.class_base(c.class) b) x)),
  str = 4, agi = 4, intellect = 4, vit = 5, class = null, subclass = null
 where c.class is not null;
delete from public.character_perks;
delete from public.character_skills cs using public.skills s
 where s.id = cs.skill_id and s.scope <> 'universal';
insert into public.character_skills (character_id, skill_id, equipped, points_paid)
select c.id, 'heavy_blow', (select count(*) from public.character_skills x where x.character_id = c.id and x.equipped) < public.skill_slots(c.level), 0
  from public.characters c
 where exists (select 1 from public.skills where id = 'heavy_blow')
on conflict do nothing;
insert into public.inventory (character_id, item_id, equipped)
select c.id, 'oak_cudgel', false from public.characters c;
update public.characters c set hp = least(c.hp, (select max_hp from public.char_stats(c.id)));
insert into public.adventure_log (character_id, kind, body)
select id, 'level', 'The old orders have closed their doors. You are classless again: your stat, passive and class skill points were refunded and an Oak Cudgel is in your bag. Visit the class hall in Hearthmoor to be initiated again.'
  from public.characters;

-- ---------------------------------------------------------------------------
-- Tell everyone
-- ---------------------------------------------------------------------------

insert into public.adventure_log (character_id, kind, body)
select id, 'info', 'Hearthmoor is now a place on the map, next to Mossy Hollow. Travel there to shop, take quests and visit the class trainers, who now handle every stat and skill tree reset.'
  from public.characters;
select public.system_chat('Hearthmoor has opened its gates on the map. The class hall is taking recruits.');

-- ---------------------------------------------------------------------------
-- Permissions
-- ---------------------------------------------------------------------------

revoke execute on function public.sync_core(), public.learn_perk_core(text), public.choose_subclass_core(text),
  public.buy_consumable_core(text, int), public.upgrade_item_core(bigint), public.repair_items_core(bigint),
  public.auction_list_core(bigint, int), public.auction_buy_core(bigint), public.auction_cancel_core(bigint),
  public.accept_quest_core(text), public.claim_quest_core(text), public.reset_perks(),
  public.city_settle(uuid), public.city_require(text, text), public.initiate_class(uuid, text),
  public.city_spot_on_move()
  from public, anon, authenticated;

revoke execute on function public.sync(), public.learn_perk(text), public.choose_subclass(text),
  public.buy_consumable(text, int), public.upgrade_item(bigint), public.repair_items(bigint),
  public.auction_list(bigint, int), public.auction_buy(bigint), public.auction_cancel(bigint),
  public.accept_quest(text), public.claim_quest(text), public.city_walk(text),
  public.trainer_reset_stats(), public.trainer_reset_tree(), public.get_town(), public.create_character(text, text)
  from public, anon;
grant execute on function public.sync(), public.learn_perk(text), public.choose_subclass(text),
  public.buy_consumable(text, int), public.upgrade_item(bigint), public.repair_items(bigint),
  public.auction_list(bigint, int), public.auction_buy(bigint), public.auction_cancel(bigint),
  public.accept_quest(text), public.claim_quest(text), public.city_walk(text),
  public.trainer_reset_stats(), public.trainer_reset_tree(), public.get_town(), public.create_character(text, text)
  to authenticated;
