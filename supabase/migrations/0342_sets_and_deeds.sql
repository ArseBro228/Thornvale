-- The hero keeps sets of gear, and a page of deeds with the titles they bring.
--
--   1. Saved sets (hero_sets): what is worn, the skills with their sigils and the belt, three of them and five from level 40. gearset_wear() puts one
--      on as far as it goes: what is missing is named and the rest goes on. What was worn before is kept as set 0, so that nobody loses the order of
--      their skills and sigils by a tap. Not in a fight, nor with a trade, a challenge of one's own or a battle at sea open. If the bag has no room
--      for what comes off, nothing is changed at all.
--   2. Deeds (deed_defs): 24 in six groups with three steps each, worked out from what the game counts anyway when somebody opens the page. Nothing
--      is written while a hero plays. deeds_seal() writes down the steps that are reached, and from then on they stay (hero_titles). A deed brings a
--      title, which the others see under the name. No power and no gold.
--   3. The evenings of the King's Night are kept for two years instead of sixty days, because a deed counts them.
--
-- It runs in one transaction and may be run again.
drop function if exists pg_temp.patch(regprocedure, text, text, text);
-- Puts b where a stands, unless the function says `mark` already (a second run, or another migration that changed the same line since).
create or replace function pg_temp.patch(fn regprocedure, mark text, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(mark in src) > 0 then return; end if;
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------------------------------------
-- 1. Saved sets
-- ------------------------------------------------------------------------------------------------

create table if not exists public.hero_sets (
  character_id uuid not null references public.characters(id) on delete cascade,
  no integer not null check (no between 0 and 5),   -- 0 = what was worn before the last set was put on
  tag text check (length(tag) <= 16),            -- the player's own name for it; without one it is called by its number
  gear jsonb not null default '{}'::jsonb,       -- {place: {"id": inventory id, "name": as it was called that day}}
  skills jsonb not null default '[]'::jsonb,     -- [{"id": skill, "name": …, "s": [sigils]}]
  belt jsonb not null default '{}'::jsonb,       -- {"heal": consumable, "mana": consumable}
  at timestamptz not null default now(),
  primary key (character_id, no)
);
alter table public.hero_sets enable row level security;

create or replace function public.gearset_max(lvl integer) returns integer language sql immutable as $$ select case when lvl >= 40 then 5 else 3 end $$;

create or replace function public.gearset_state() returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare c public.characters := public.my_character();
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  return jsonb_build_object('max', public.gearset_max(c.level), 'sets', coalesce((
    select jsonb_agg(jsonb_build_object('no', s.no, 'tag', s.tag, 'gear', s.gear, 'skills', s.skills, 'belt', s.belt) order by s.no)
      from public.hero_sets s where s.character_id = c.id), '[]'::jsonb));
end $$;

-- A place for a set: one of those the hero has.
create or replace function public.gearset_place(c public.characters, p_no integer) returns void language plpgsql stable set search_path to 'public' as $$
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if p_no is null or p_no < 1 or p_no > public.gearset_max(c.level) then
    raise exception 'You can keep % sets', public.gearset_max(c.level) using detail = public.err_ev('e_set_places', jsonb_build_array(public.gearset_max(c.level)));
  end if;
end $$;
create or replace function public.gearset_word(p text) returns text language sql immutable as $$ select nullif(left(btrim(regexp_replace(coalesce(p, ''), '[[:space:][:cntrl:]]+', ' ', 'g')), 16), '') $$;

-- What a hero wears now, as a set keeps it: {gear, skills, belt}. Camp gear has its own place and is not part of it.
create or replace function public.gearset_outfit(cid uuid) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare g jsonb; k jsonb; b jsonb;
begin
  select coalesce(jsonb_object_agg(i.equip_slot, jsonb_build_object('id', i.id, 'name', public.inv_name(i, t))), '{}'::jsonb) into g
    from public.inventory i join public.item_templates t on t.id = i.item_id
   where i.character_id = cid and i.equip_slot is not null and i.equip_slot not like 'camp\_%';
  select coalesce(jsonb_agg(jsonb_build_object('id', cs.skill_id, 'name', s.name, 's', to_jsonb(cs.sigils)) order by s.sort, s.id), '[]'::jsonb) into k
    from public.character_skills cs join public.skills s on s.id = cs.skill_id where cs.character_id = cid and cs.equipped;
  select jsonb_strip_nulls(jsonb_build_object('heal', x.consumable_id, 'mana', x.mana_id)) into b from public.character_belt x where x.character_id = cid;
  return jsonb_build_object('gear', g, 'skills', k, 'belt', coalesce(b, '{}'::jsonb));
end $$;

-- Writes what the hero wears now into set p_no. A name that is not given leaves the old one.
create or replace function public.gearset_save(p_no integer, p_tag text default null) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_hero(); o jsonb;
begin
  perform public.gearset_place(c, p_no);
  o := public.gearset_outfit(c.id);
  if o -> 'gear' = '{}'::jsonb and o -> 'skills' = '[]'::jsonb then raise exception 'You wear nothing that could be saved' using detail = public.err_ev('e_set_empty', '[]'::jsonb); end if;
  insert into public.hero_sets as h (character_id, no, tag, gear, skills, belt) values (c.id, p_no, public.gearset_word(p_tag), o -> 'gear', o -> 'skills', o -> 'belt')
    on conflict (character_id, no) do update set tag = coalesce(excluded.tag, h.tag), gear = excluded.gear, skills = excluded.skills, belt = excluded.belt, at = now();
  return public.gearset_state();
end $$;

-- Another name; an empty one goes back to the number.
create or replace function public.gearset_name(p_no integer, p_tag text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_hero();
begin
  perform public.gearset_place(c, p_no);
  update public.hero_sets set tag = public.gearset_word(p_tag) where character_id = c.id and no = p_no;
  return public.gearset_state();
end $$;

create or replace function public.gearset_drop(p_no integer) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_hero();
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  delete from public.hero_sets where character_id = c.id and no = p_no;
  return public.gearset_state();
end $$;

-- Nobody changes everything at once in a fight, with a trade open, while a challenge of their own waits, or at a post in a battle at sea.
create or replace function public.gearset_free(c public.characters) returns void language plpgsql stable security definer set search_path to 'public' as $$
begin
  if c.action in ('fight', 'pvp') or exists (select 1 from public.battles b where b.character_id = c.id and b.status = 'active') then
    raise exception 'You cannot change gear in the middle of a fight' using detail = public.err_ev('e_cannot_change_gear_in', '[]'::jsonb);
  end if;
  if exists (select 1 from public.trades t where t.status = 'open' and (t.a = c.id or t.b = c.id and t.b_joined) and t.updated_at > now() - public.trade_ttl()) then
    raise exception 'Finish your open trade first' using detail = public.err_ev('e_set_trade', '[]'::jsonb);
  end if;
  if exists (select 1 from public.pvp_fights p where p.challenger = c.id and p.status = 'pending' and p.created_at > now() - public.pvp_ttl()) then
    raise exception 'Your challenge is still open. Wait for the answer, or take it back' using detail = public.err_ev('e_set_duel', '[]'::jsonb);
  end if;
  if exists (select 1 from public.ship_aboard a join public.sea_battles s on s.ship_id = a.ship_id and s.status = 'active' where a.character_id = c.id)
     or exists (select 1 from public.ship_aboard a join public.sea_duels d on a.ship_id in (d.a_ship, d.b_ship) and d.status <> 'over' where a.character_id = c.id) then
    raise exception 'Not in the middle of a battle at sea' using detail = public.err_ev('e_set_sea', '[]'::jsonb);
  end if;
end $$;

-- Puts set p_no on, as far as it goes. Answers {no, on, of, skills, skills_of, missing: [{name, w}]}; w = why: gone, bank, home, need (it cannot be worn
-- now), gather (tools stay in the hand while gathering), skill (cannot be used now), sigil (not known any more), none (that drink is used up).
create or replace function public.gearset_wear(p_no integer) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare
  c public.characters := public.my_hero(); s public.hero_sets; busy boolean; before integer; now_in integer; room integer;
  todo bigint[]; later bigint[]; piece bigint; place text; r record; k jsonb; sig text; want text[]; good text[];
  miss jsonb := '[]'::jsonb; n_on integer := 0; n_of integer := 0; k_on integer; hands boolean; was jsonb;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into s from public.hero_sets h where h.character_id = c.id and h.no = p_no;
  if s.no is null then raise exception 'Nothing is saved there yet' using detail = public.err_ev('e_set_none', '[]'::jsonb); end if;
  perform public.gearset_free(c);
  busy := c.action is not distinct from 'gather';
  before := public.bag_used(c.id);
  was := public.gearset_outfit(c.id);
  perform public.set_hp(c.id, public.current_hp(c.id));

  -- The pieces, by the same rules as one by one. In rounds, because one may give the strength that another one asks for.
  todo := array(select i.id from jsonb_each(s.gear) e join public.inventory i on i.id = (e.value ->> 'id')::bigint and i.character_id = c.id
                 where i.equip_slot is distinct from e.key and not (busy and e.key like 'tool\_%') order by e.key);
  for round in 1 .. 4 loop
    later := '{}';
    foreach piece in array todo loop
      select e.key into place from jsonb_each(s.gear) e where (e.value ->> 'id')::bigint = piece;
      begin
        if place = 'mount' then perform public.equip_item(piece, place); else perform public.equip_item_v0206(piece, place); end if;
      exception when raise_exception then later := later || piece;
      end;
    end loop;
    exit when cardinality(later) in (0, cardinality(todo));
    todo := later;
  end loop;

  -- What the set leaves empty comes off. Tools, backpack and mount stay, and so does the other hand when a weapon of the set is missing.
  hands := not exists (select 1 from jsonb_each(s.gear) e where e.key in ('hand1', 'hand2')
                        and not exists (select 1 from public.inventory i where i.id = (e.value ->> 'id')::bigint and i.character_id = c.id and i.equip_slot is not null));
  update public.inventory i set equip_slot = null
   where i.character_id = c.id and not s.gear ? i.equip_slot
     and (i.equip_slot in ('head', 'shoulders', 'chest', 'hands', 'legs', 'feet', 'necklace', 'ring1', 'ring2', 'artifact', 'belt') or hands and i.equip_slot in ('hand1', 'hand2'));

  -- No room for what comes off: all of it is taken back.
  now_in := public.bag_used(c.id); room := public.bag_capacity(c.id);
  if now_in > room and now_in > before then
    raise exception 'Your bag needs % more free places for that', now_in - greatest(room, before) using detail = public.err_ev('e_set_bag', jsonb_build_array(now_in - greatest(room, before)));
  end if;

  -- The skills and their sigils.
  update public.character_skills cs set equipped = false
   where cs.character_id = c.id and cs.equipped and not exists (select 1 from jsonb_array_elements(s.skills) x where x.value ->> 'id' = cs.skill_id);
  for k in select x.value from jsonb_array_elements(s.skills) x loop
    begin
      if not exists (select 1 from public.character_skills cs where cs.character_id = c.id and cs.skill_id = k ->> 'id' and cs.equipped) then perform public.equip_skill(k ->> 'id', true); end if;
    exception when raise_exception then
      miss := miss || jsonb_build_object('name', k ->> 'name', 'w', 'skill');
      continue;
    end;
    want := array(select jsonb_array_elements_text(k -> 's'));
    if want is distinct from (select cs.sigils from public.character_skills cs where cs.character_id = c.id and cs.skill_id = k ->> 'id') then
      begin
        perform public.set_skill_sigils(k ->> 'id', want);
      exception when raise_exception then
        good := '{}';
        foreach sig in array want loop
          begin
            perform public.set_skill_sigils(k ->> 'id', good || sig);
            good := good || sig;
          exception when raise_exception then
            miss := miss || jsonb_build_object('name', coalesce((select g.name from public.sigils g where g.id = sig), sig), 'w', 'sigil');
          end;
        end loop;
      end;
    end if;
  end loop;
  select count(*) into k_on from public.character_skills cs where cs.character_id = c.id and cs.equipped;

  -- The belt, and what of it is used up.
  insert into public.character_belt (character_id, consumable_id, mana_id)
    select c.id, (select x.id from public.consumables x where x.id = s.belt ->> 'heal'), (select x.id from public.consumables x where x.id = s.belt ->> 'mana')
    on conflict (character_id) do update set consumable_id = excluded.consumable_id, mana_id = excluded.mana_id;
  for r in select x.id, x.name from public.consumables x where x.id in (s.belt ->> 'heal', s.belt ->> 'mana')
             and coalesce((select q.qty from public.character_consumables q where q.character_id = c.id and q.consumable_id = x.id), 0) <= 0 loop
    miss := miss || jsonb_build_object('name', r.name, 'w', 'none');
  end loop;

  -- What is not on, and why.
  for r in select e.key as place, e.value ->> 'name' as name, (e.value ->> 'id')::bigint as id, i.id as mine, i.equip_slot as worn
             from jsonb_each(s.gear) e left join public.inventory i on i.id = (e.value ->> 'id')::bigint and i.character_id = c.id order by e.key loop
    n_of := n_of + 1;
    if r.worn is not null then n_on := n_on + 1; continue; end if;
    miss := miss || jsonb_build_object('name', r.name, 'w', case
      when r.mine is not null then case when busy and r.place like 'tool\_%' then 'gather' else 'need' end
      when exists (select 1 from public.bank_items b where b.id = r.id and b.owner_id = c.id) then 'bank'
      when exists (select 1 from public.home_items h join public.homes o on o.id = h.home_id where h.id = r.id and o.owner_id = c.id) then 'home'
      else 'gone' end);
  end loop;
  -- What was worn until now stays as set 0, unless nothing has changed.
  if public.gearset_outfit(c.id) is distinct from was then
    insert into public.hero_sets as h (character_id, no, gear, skills, belt) values (c.id, 0, was -> 'gear', was -> 'skills', was -> 'belt')
      on conflict (character_id, no) do update set gear = excluded.gear, skills = excluded.skills, belt = excluded.belt, at = now();
  end if;
  perform public.quest_do(c.id, 'equip');
  perform public.quest_state_check(c.id);
  return jsonb_build_object('no', p_no, 'on', n_on, 'of', n_of, 'skills', k_on, 'skills_of', jsonb_array_length(s.skills), 'missing', miss);
end $$;

-- ------------------------------------------------------------------------------------------------
-- 2. Deeds and titles
-- ------------------------------------------------------------------------------------------------

create table if not exists public.deed_defs (
  id text primary key,
  grp text not null,
  sort integer not null,
  title text not null unique,        -- what stands under the name of whoever did it
  name text not null,                -- what is counted
  steps bigint[] not null check (cardinality(steps) = 3 and steps[1] < steps[2] and steps[2] < steps[3]),
  title_at integer not null default 1 check (title_at between 1 and 3)   -- the step that brings the title
);
alter table public.deed_defs enable row level security;
insert into public.deed_defs (id, grp, sort, title, name, steps, title_at) values
  ('kinds',    'hunt',   1, 'Keeper of the Bestiary',   'Kinds of monsters beaten',                     '{50,250,1000}', 1),
  ('rulers',   'hunt',   2, 'Unwelcome at Court',       'Rulers and guardians beaten',                  '{5,25,100}', 1),
  ('bottoms',  'hunt',   3, 'Lamp of the Deep',         'Dungeons beaten down to the last floor',       '{3,15,40}', 1),
  ('wins',     'hunt',   4, 'Still Standing',           'Fights won',                                   '{500,5000,50000}', 1),
  ('close',    'fight',  5, 'Hard to Kill',             'Fights won with less than a quarter of your health', '{10,75,300}', 1),
  ('clean',    'fight',  6, 'Not a Scratch',            'Fights won without losing any health',         '{25,250,2500}', 1),
  ('long',     'fight',  7, 'In No Hurry',              'Fights won in ten turns or more',              '{25,200,1000}', 1),
  ('grand',    'fight',  8, 'Reader of Riddles',        'Grand combos found',                           '{3,8,12}', 1),
  ('dishes',   'hearth', 9, 'Friend of the Kettle',     'Different dishes cooked',                      '{10,40,120}', 1),
  ('orders',   'hearth', 10, 'The Town''s Right Hand',  'Orders of towns filled',                       '{10,100,500}', 1),
  ('craft',    'hearth', 11, 'Master of One Thing',     'Level of your best trade',                     '{25,50,80}', 1),
  ('trophies', 'hearth', 12, 'Host of Many Heads',      'Trophies on the walls of your home',           '{3,10,25}', 1),
  ('rep',      'people', 13, 'Known at Every Gate',     'Reputation earned with the kingdoms',          '{500,3000,12000}', 1),
  ('duels',    'people', 14, 'Has the Last Word',       'Duels won',                                    '{5,25,100}', 1),
  ('firsts',   'people', 15, 'First in the Hall',       'Weeks among the first three of the Hall of Names', '{1,3,10}', 1),
  ('goods',    'people', 16, 'Never Paid Full Price',   'Gold turned over as a merchant',               '{25000,150000,750000}', 1),
  ('places',   'road',   17, 'Knows a Shorter Way',     'Places you have been to',                      '{25,100,300}', 1),
  ('miles',    'road',   18, 'Salt in the Boots',       'Miles sailed',                                 '{100,1000,10000}', 1),
  ('seawins',  'road',   19, 'Nobody''s Admiral',       'Battles at sea won',                           '{3,25,100}', 1),
  ('story',    'road',   20, 'Finished the Unfinished', 'Tasks done for Perpetua Thwaite',              '{5,10,15}', 3),
  ('embers',   'days',   21, 'Keeper of the Embers',    'Embers of the day lit',                   '{7,50,200}', 1),
  ('nights',   'days',   22, 'Kept the King Awake',     'King''s Nights you stood in',                  '{1,10,40}', 1),
  ('dark',     'days',   23, 'Home After Midnight',     'Fights won after dark',                        '{50,500,5000}', 1),
  ('past',     'days',   24, 'Further Than the Map',    'Experience won past the last level',           '{500000,3000000,12000000}', 1)
on conflict (id) do update set grp = excluded.grp, sort = excluded.sort, title = excluded.title, name = excluded.name, steps = excluded.steps, title_at = excluded.title_at;

-- What a hero has sealed: it stays, also when the number falls later (a trophy taken down, an old evening that is swept away).
create table if not exists public.hero_titles (
  character_id uuid not null references public.characters(id) on delete cascade,
  deed text not null references public.deed_defs(id) on delete cascade,
  step integer not null check (step between 1 and 3),
  at timestamptz not null default now(),
  primary key (character_id, deed)
);
alter table public.hero_titles enable row level security;
create index if not exists hero_titles_deed on public.hero_titles (deed);

-- The title a hero wears, in English as every name of the game: answers that carry it are translated like the others.
alter table public.characters add column if not exists title text;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'characters_title_fkey') then
    alter table public.characters add constraint characters_title_fkey foreign key (title) references public.deed_defs(title) on update cascade on delete set null;
  end if;
end $$;
create index if not exists characters_title on public.characters (title) where title is not null;

-- How far a hero is with every deed. Read from what is counted anyway, by the key of the hero.
create or replace function public.deed_counts(cid uuid) returns table (deed text, n bigint) language plpgsql stable security definer set search_path to 'public' as $$
#variable_conflict use_column
declare c public.characters; d jsonb; sea public.sea_log; beaten text[];
begin
  select * into c from public.characters x where x.id = cid;
  if c.id is null then return; end if;
  d := coalesce((select h.d from public.hero_deeds h where h.character_id = cid), '{}'::jsonb);
  select * into sea from public.sea_log l where l.character_id = cid;
  beaten := array(select r.monster_id from public.monster_records r where r.character_id = cid and r.kills > 0);
  return query values
    ('kinds', cardinality(beaten)::bigint),
    ('rulers', (select count(*) from public.monsters m where m.id = any (beaten) and m.kind = 'boss')),
    ('bottoms', (select count(*) from public.dungeons g where 'dg_' || g.id || '_' || g.floors || '_g' = any (beaten))),
    ('wins', c.kills::bigint),
    ('close', coalesce((d ->> 'close')::bigint, 0)), ('clean', coalesce((d ->> 'clean')::bigint, 0)), ('long', coalesce((d ->> 'long')::bigint, 0)),
    ('grand', (select count(*) from public.hero_combos h join public.grand_combos g on g.id = h.combo_id where h.character_id = cid)),
    ('dishes', (select count(*) from public.character_dishes x where x.character_id = cid and x.made > 0)),
    ('orders', coalesce((select f.filled from public.town_fame f where f.character_id = cid), 0)::bigint),
    ('craft', coalesce((select max(public.prof_level_of(p.xp)) from public.character_proficiencies p join public.proficiencies k on k.id = p.prof_id
                         where p.character_id = cid and k.kind in ('gathering', 'crafting')), 0)::bigint),
    ('trophies', (select count(*) from public.homes o join public.home_trophies t on t.home_id = o.id where o.owner_id = cid)),
    ('rep', coalesce((select sum(greatest(r.earned, 0)) from public.character_reputation r where r.character_id = cid), 0)::bigint),
    ('duels', c.pvp_wins::bigint),
    ('firsts', (select count(*) from public.ladder_firsts f where f.character_id = cid)),
    ('goods', coalesce((select m.volume from public.merchants m where m.character_id = cid), 0)),
    ('places', (select count(distinct x) from unnest(c.discovered) x)),
    ('miles', floor(coalesce(sea.miles, 0))::bigint), ('seawins', coalesce(sea.wins, 0)::bigint),
    ('story', case when exists (select 1 from public.story_ends e where e.character_id = cid) then 15
                   else (select least(14, count(*)) from public.character_quests q where q.character_id = cid and q.claimed_at is not null and q.quest_id ~ '^first_[a-z]+_(1[6-9]|2[0-9]|30)$') end),
    ('embers', coalesce((select e.total from public.hero_embers e where e.character_id = cid), 0)::bigint),
    ('nights', (select count(*) from public.king_night_hits k where k.character_id = cid and k.hits > 0)),
    ('dark', coalesce((d ->> 'night')::bigint, 0)),
    ('past', c.xp_over);
end $$;

-- The page: every deed with its three steps, how far the hero is, what is sealed and what waits for its seal.
create or replace function public.deeds_state() returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare c public.characters := public.my_character();
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  return jsonb_build_object('title', c.title, 'deeds', (
    select jsonb_agg(jsonb_build_object('id', f.id, 'grp', f.grp, 'name', f.name, 'title', f.title, 'at', f.title_at, 'steps', f.steps, 'n', k.n,
        'got', greatest(coalesce(t.step, 0), (select count(*) from unnest(f.steps) s where s <= k.n)), 'sealed', coalesce(t.step, 0)) order by f.sort)
      from public.deed_defs f join public.deed_counts(c.id) k on k.deed = f.id left join public.hero_titles t on t.deed = f.id and t.character_id = c.id));
end $$;

-- Writes down every step that is reached. Answers what is new: [{id, title, step, first: true when it brings the title}].
create or replace function public.deeds_seal() returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_hero(); fresh jsonb;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  with now_at as (
    select f.id, f.title, f.title_at, f.sort, (select count(*) from unnest(f.steps) s where s <= k.n)::int step, coalesce(t.step, 0) had
      from public.deed_defs f join public.deed_counts(c.id) k on k.deed = f.id left join public.hero_titles t on t.deed = f.id and t.character_id = c.id),
  put as (
    insert into public.hero_titles as h (character_id, deed, step) select c.id, x.id, x.step from now_at x where x.step > x.had
      on conflict (character_id, deed) do update set step = excluded.step, at = now() where h.step < excluded.step returning h.deed)
  select jsonb_agg(jsonb_build_object('id', x.id, 'title', x.title, 'step', x.step, 'first', x.had < x.title_at and x.step >= x.title_at) order by x.sort) into fresh
    from now_at x join put p on p.deed = x.id;
  return jsonb_build_object('new', coalesce(fresh, '[]'::jsonb), 'page', public.deeds_state());
end $$;

-- Wears the title of a deed, or none. Only what is sealed: nobody carries a title they have not earned.
create or replace function public.title_wear(p_deed text default null) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_hero(); f public.deed_defs;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if p_deed is not null then
    select d.* into f from public.deed_defs d join public.hero_titles t on t.deed = d.id and t.character_id = c.id and t.step >= d.title_at where d.id = p_deed;
    if f.id is null then raise exception 'You have not earned that title yet' using detail = public.err_ev('e_title_not_earned', '[]'::jsonb); end if;
  end if;
  update public.characters set title = f.title where id = c.id;
  return public.deeds_state();
end $$;

revoke all on function public.gearset_max(integer), public.gearset_state(), public.gearset_place(public.characters, integer), public.gearset_word(text), public.gearset_outfit(uuid), public.gearset_save(integer, text),
  public.gearset_name(integer, text), public.gearset_drop(integer), public.gearset_free(public.characters), public.gearset_wear(integer), public.deed_counts(uuid),
  public.deeds_state(), public.deeds_seal(), public.title_wear(text) from public, anon, authenticated;
grant execute on function public.gearset_state(), public.gearset_save(integer, text), public.gearset_name(integer, text), public.gearset_drop(integer), public.gearset_wear(integer),
  public.deeds_state(), public.deeds_seal(), public.title_wear(text) to authenticated;
insert into public.play_rules (fn, kind) values ('gearset_state', 'read'), ('gearset_save', 'act'), ('gearset_name', 'act'), ('gearset_drop', 'act'), ('gearset_wear', 'act'),
  ('deeds_state', 'read'), ('deeds_seal', 'act'), ('title_wear', 'act') on conflict (fn) do update set kind = excluded.kind;

-- Where the others see the title: the look of a hero, "Here now" and the party.
select pg_temp.patch('public.hero_look(text)'::regprocedure, '''title''',
  $a$'id', h.id, 'name', h.name, 'level', h.level,$a$,
  $b$'id', h.id, 'name', h.name, 'title', h.title,
    'title_step', (select t.step from public.hero_titles t join public.deed_defs d on d.id = t.deed where t.character_id = h.id and d.title = h.title), 'level', h.level,$b$);
select pg_temp.patch('public.nearby()'::regprocedure, '''title''', $a$'id', o.id, 'name', o.name, 'level', o.level,$a$, $b$'id', o.id, 'name', o.name, 'title', o.title, 'level', o.level,$b$);
select pg_temp.patch('public.nearby()'::regprocedure, 'x.title', $a$(select x.id, x.name, x.level,$a$, $b$(select x.id, x.name, x.title, x.level,$b$);
select pg_temp.patch('public.party_members_json(bigint)'::regprocedure, '''title''', $a$'id', c.id, 'name', c.name, 'class'$a$, $b$'id', c.id, 'name', c.name, 'title', c.title, 'class'$b$);

-- The names of the deeds and the titles are translated like every name of the game.
select pg_temp.patch('public.tr_content_rows()'::regprocedure, 'public.deed_defs',
  $a$    union all select 'Items', name, 'Keepsake: ' || id from public.story_relics$a$,
  $b$    union all select 'Hero & races', title, 'Title: ' || id from public.deed_defs
    union all select 'Hero & races', name, 'Deed: ' || title from public.deed_defs
    union all select 'Items', name, 'Keepsake: ' || id from public.story_relics$b$);
-- The copy of one's own data has both.
select pg_temp.patch('public.export_tables()'::regprocedure, 'hero_sets', $a$['deeds', 'hero_deeds', 'character_id'],$a$, $b$['deeds', 'hero_deeds', 'character_id'], ['titles', 'hero_titles', 'character_id'], ['sets', 'hero_sets', 'character_id'],$b$);

-- ------------------------------------------------------------------------------------------------
-- 3. The evenings of the King's Night stay for two years
-- ------------------------------------------------------------------------------------------------
select pg_temp.patch('public.retention_sweep(integer)'::regprocedure, '800 days', $a$where ends_at < now() - interval '60 days'$a$, $b$where ends_at < now() - interval '800 days'$b$);
