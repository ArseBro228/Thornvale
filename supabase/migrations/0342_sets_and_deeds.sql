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

-- Puts set p_no on, as far as it goes. Answers {no, on, of, skills, skills_of, before: the new set 0, missing: [{name, w}]}; w = why: gone, bank, home, need (it cannot be worn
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
  if public.gearset_outfit(c.id) = was then was := null; else
    insert into public.hero_sets as h (character_id, no, gear, skills, belt) values (c.id, 0, was -> 'gear', was -> 'skills', was -> 'belt')
      on conflict (character_id, no) do update set gear = excluded.gear, skills = excluded.skills, belt = excluded.belt, at = now();
  end if;
  perform public.quest_do(c.id, 'equip');
  perform public.quest_state_check(c.id);
  return jsonb_build_object('no', p_no, 'on', n_on, 'of', n_of, 'skills', k_on, 'skills_of', jsonb_array_length(s.skills), 'missing', miss,
    'before', was || '{"no": 0, "tag": null}'::jsonb);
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
  ('craft',    'hearth', 11, 'Master of One Thing',     'Level of your best profession',                '{25,50,80}', 1),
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
  ('nights',   'days',   22, 'Kept the King Awake',     'Chests carried home from the King''s Night',    '{1,10,40}', 1),
  ('dark',     'days',   23, 'Home After Midnight',     'Fights won after dark',                        '{50,500,5000}', 1),
  ('past',     'days',   24, 'Further Than the Map',    'Experience won past the last level',           '{500000,3000000,12000000}', 1)
on conflict (id) do update set grp = excluded.grp, sort = excluded.sort, title = excluded.title, name = excluded.name, steps = excluded.steps, title_at = excluded.title_at;

-- What a hero has sealed: it stays, also when the number falls later (a trophy taken down).
create table if not exists public.hero_titles (
  character_id uuid not null references public.characters(id) on delete cascade,
  deed text not null references public.deed_defs(id) on delete cascade,
  step integer not null check (step between 1 and 3),
  at timestamptz not null default now(),
  primary key (character_id, deed)
);
alter table public.hero_titles enable row level security;
create index if not exists hero_titles_deed on public.hero_titles (deed);

-- A bare number for a deed whose rows do not stay: who struck the King on which evening is swept away after 60 days, how many chests a hero carried home is not.
create table if not exists public.deed_tally (
  character_id uuid not null references public.characters(id) on delete cascade,
  deed text not null references public.deed_defs(id) on delete cascade,
  n bigint not null default 0 check (n >= 0),
  primary key (character_id, deed)
);
alter table public.deed_tally enable row level security;
create index if not exists deed_tally_deed on public.deed_tally (deed);
insert into public.deed_tally (character_id, deed, n) select h.character_id, 'nights', count(*) from public.king_night_hits h where h.paid is not null group by 1 on conflict do nothing;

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
declare c public.characters; d jsonb; sea public.sea_log; kinds bigint; rulers bigint;
begin
  select * into c from public.characters x where x.id = cid;
  if c.id is null then return; end if;
  d := coalesce((select h.d from public.hero_deeds h where h.character_id = cid), '{}'::jsonb);
  select * into sea from public.sea_log l where l.character_id = cid;
  select count(*), count(*) filter (where m.kind = 'boss') into kinds, rulers
    from public.monster_records r left join public.monsters m on m.id = r.monster_id where r.character_id = cid and r.kills > 0;
  return query values
    ('kinds', kinds), ('rulers', rulers),
    ('bottoms', (select count(*) from public.dungeons g where exists (select 1 from public.monster_records r where r.character_id = cid and r.monster_id = 'dg_' || g.id || '_' || g.floors || '_g' and r.kills > 0))),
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
    ('nights', coalesce((select t.n from public.deed_tally t where t.character_id = cid and t.deed = 'nights'), 0)),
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
select pg_temp.patch('public.export_tables()'::regprocedure, 'hero_sets', $a$['deeds', 'hero_deeds', 'character_id'],$a$, $b$['deeds', 'hero_deeds', 'character_id'], ['titles', 'hero_titles', 'character_id'], ['sets', 'hero_sets', 'character_id'], ['deed_counts', 'deed_tally', 'character_id'],$b$);
-- A chest from the King's Night is counted when it is paid, once.
select pg_temp.patch('public.king_chest_pay(date, uuid)'::regprocedure, 'deed_tally', $a$'cipher', got) where day = p_day and character_id = cid;$a$, $b$'cipher', got) where day = p_day and character_id = cid;
  insert into public.deed_tally as t (character_id, deed, n) values (cid, 'nights', 1) on conflict (character_id, deed) do update set n = t.n + 1;   /* v0342 */$b$);

-- ---- Ukrainian (written by npm run l10n -- 0342) ----
drop function if exists pg_temp.names(text, text);
create function pg_temp.names(p_lang text, t text) returns text language plpgsql as $$
declare m text;
begin
  for m in select distinct x[1] from regexp_matches(t, '\{\{([^}]+)\}\}', 'g') x loop
    t := replace(t, '{{' || m || '}}', coalesce((select tr.text from public.translations tr
           where tr.lang = p_lang and tr.section = 'content' and tr.key = m and tr.text <> ''), m));
  end loop;
  return t;
end $$;
-- Twenty texts and more by one hand within a second came with a file (Localization tab): they are corrected like those of a migration.
drop table if exists pg_temp.came_in_bulk;
create temp table came_in_bulk as
  select lang, updated_by as who, date_trunc('second', updated_at) as at from public.translations where updated_by is null or updated_by not like '%migration'
   group by 1, 2, 3 having count(*) >= 20;

-- Interface, patch notes and journal lines (62)
with t(k, uk, src) as (values
  ('Sets', 'Набори', 'Sets'),
  ('Saved sets', 'Збережені набори', 'Saved sets'),
  ('Keep what you wear as a set.', 'Збережи вдягнене як набір.', 'Keep what you wear as a set.'),
  ('Hunt', 'Полювання', 'Hunt'),
  ('Fourth set', 'Четвертий набір', 'Fourth set'),
  ('Fifth set', 'П’ятий набір', 'Fifth set'),
  ('Before', 'Попередній', 'Before'),
  ('What you wore before the last change', 'Те, що було на тобі до останньої зміни', 'What you wore before the last change'),
  ('A set is all that you wear (gear and tools), your skills with their Sigils, and what is on your belt.', 'Набір: це все вдягнене (спорядження й інструменти), твої вміння з Печатками і те, що на поясі.', 'A set is all that you wear (gear and tools), your skills with their Sigils, and what is on your belt.'),
  ('Putting it on never fails for one piece: what is missing is named, and the rest goes on. What you wore until then stays as "Before", so a tap loses nothing.', 'Одна річ ніколи не зупинить решту: чого бракує, буде названо, а все інше вдягнеться. Те, що було на тобі досі, лишається як «Попередній», тож один дотик нічого не зіпсує.', 'Putting it on never fails for one piece: what is missing is named, and the rest goes on. What you wore until then stays as "Before", so a tap loses nothing.'),
  ('Not in a fight, while a trade or your own challenge is open, or in a battle at sea.', 'Не можна в бою, поки відкритий обмін чи твій виклик на дуель, і під час морської битви.', 'Not in a fight, while a trade or your own challenge is open, or in a battle at sea.'),
  ('worn now', 'вдягнено зараз', 'worn now'),
  ('Put on', 'Вдягнути', 'Put on'),
  ('Put on: {0}', 'Вдягнути: {0}', 'Put on: {0}'),
  ('Save what I wear', 'Зберегти вдягнене', 'Save what I wear'),
  ('Save over', 'Перезаписати', 'Save over'),
  ('Save what you wear now as {0}? What was saved there is gone.', 'Зберегти те, що на тобі зараз, у набір «{0}»? Того, що було в ньому, вже не буде.', 'Save what you wear now as {0}? What was saved there is gone.'),
  ('Forget', 'Забути', 'Forget'),
  ('Forget the set {0}? Your gear stays with you.', 'Забути набір «{0}»? Спорядження лишиться в тебе.', 'Forget the set {0}? Your gear stays with you.'),
  ('A name for this set (up to 16 letters)', 'Назва набору (до 16 літер)', 'A name for this set (up to 16 letters)'),
  ('Nothing is saved here yet.', 'Тут ще нічого не збережено.', 'Nothing is saved here yet.'),
  ('No longer in your bag: {0}', 'Уже не в сумці: {0}', 'No longer in your bag: {0}'),
  ('From level {0} you can keep five sets.', 'Від {0} рівня можна мати п’ять наборів.', 'From level {0} you can keep five sets.'),
  ('Not in the middle of a fight', 'Не посеред бою', 'Not in the middle of a fight'),
  ('piece of gear|pieces of gear', 'річ|речі|речей', 'piece of gear|pieces of gear'),
  ('skill|skills', 'уміння|уміння|умінь', 'skill|skills'),
  ('{0}: {1} and {2} on', '{0}: вдягнено {1}, {2}', '{0}: {1} and {2} on'),
  ('Saved: {0}', 'Збережено: {0}', 'Saved: {0}'),
  ('Not put on:', 'Не вдягнено:', 'Not put on:'),
  ('no longer yours', 'уже не твоє', 'no longer yours'),
  ('in the bank', 'у банку', 'in the bank'),
  ('in the chest at home', 'у скрині вдома', 'in the chest at home'),
  ('cannot be worn now', 'зараз не вдягнути', 'cannot be worn now'),
  ('waits until you finish gathering', 'чекає, доки ти закінчиш збирати', 'waits until you finish gathering'),
  ('cannot be used now', 'зараз недоступне', 'cannot be used now'),
  ('this Sigil is not known any more', 'цієї Печатки ти вже не знаєш', 'this Sigil is not known any more'),
  ('used up', 'скінчилося', 'used up'),
  ('On the Hero page, tap the empty Chest slot (or a piece in your bag) and press Equip.', 'На сторінці «Герой» торкнися порожнього місця «Груди» (або речі в сумці) і натисни «Вдягнути».', 'On the Hero page, tap the empty Chest slot (or a piece in your bag) and press Equip.'),
  ('Feats', 'Звитяги', 'Feats'),
  ('Everything you have done since your first day counts, also from before this page was made. Each feat has three seals.', 'Рахується все, що ти робиш від першого дня, і те, що було до появи цієї сторінки, теж. У кожної звитяги три ступені.', 'Everything you have done since your first day counts, also from before this page was made. Each feat has three seals.'),
  ('A seal that is ready waits here for you. Once it is on the page it stays, whatever happens later.', 'Готовий ступінь чекає на тебе тут. Щойно ти його візьмеш, він лишиться назавжди, хоч би що сталося згодом.', 'A seal that is ready waits here for you. Once it is on the page it stays, whatever happens later.'),
  ('A feat brings a title. You wear one of them under your name, and others see it when they look at you, in "Here now" and in the party. Titles give no power.', 'Звитяга приносить титул. Один із них ти носиш під своїм ім’ям, і інші бачать його, коли розглядають твого героя, у «Зараз тут» і в загоні. Сили титули не дають.', 'A feat brings a title. You wear one of them under your name, and others see it when they look at you, in "Here now" and in the party. Titles give no power.'),
  ('wears no title', 'без титулу', 'wears no title'),
  ('of {0} seals', 'із {0} ступенів', 'of {0} seals'),
  ('{0} of 3 seals', 'Ступенів: {0} із 3', '{0} of 3 seals'),
  ('Take {0}', 'Взяти {0}', 'Take {0}'),
  ('new seal|new seals', 'новий ступінь|нові ступені|нових ступенів', 'new seal|new seals'),
  ('Title:', 'Титул:', 'Title:'),
  ('(with the third seal)', '(з третім ступенем)', '(with the third seal)'),
  ('Wear it', 'Носити', 'Wear it'),
  ('Your title', 'Твій титул', 'Your title'),
  ('Wear the title {0}', 'Носити титул «{0}»', 'Wear the title {0}'),
  ('Take the title off', 'Зняти титул', 'Take the title off'),
  ('The first title comes with the first seal of nearly every feat.', 'Майже кожна звитяга дає титул уже з першим ступенем.', 'The first title comes with the first seal of nearly every feat.'),
  ('The others now read under your name: {0}', 'Тепер під твоїм ім’ям інші читають: {0}', 'The others now read under your name: {0}'),
  ('You wear no title now.', 'Тепер ти без титулу.', 'You wear no title now.'),
  ('The hunt', 'Полювання', 'The hunt'),
  ('In a fight', 'У бою', 'In a fight'),
  ('Hearth and craft', 'Вогнище й ремесло', 'Hearth and craft'),
  ('Among people', 'Серед людей', 'Among people'),
  ('Roads and seas', 'Дороги й моря', 'Roads and seas'),
  ('Days and nights', 'Дні й ночі', 'Days and nights')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0342 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.text is distinct from excluded.text      -- or whose wording was corrected here; what an admin typed stays
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (8)
with t(k, uk, src) as (values
  ('e_set_places', 'Наборів у тебе може бути {0}', 'You can keep {0} sets'),
  ('e_set_empty', 'На тобі немає нічого, що можна зберегти', 'You wear nothing that could be saved'),
  ('e_set_none', 'Тут ще нічого не збережено', 'Nothing is saved there yet'),
  ('e_set_trade', 'Спершу заверши відкритий обмін', 'Finish your open trade first'),
  ('e_set_duel', 'Твій виклик ще відкритий. Дочекайся відповіді або відклич його', 'Your challenge is still open. Wait for the answer, or take it back'),
  ('e_set_sea', 'Не посеред морської битви', 'Not in the middle of a battle at sea'),
  ('e_set_bag', 'Для цього в сумці бракує вільних місць: {0}', 'Your bag needs {0} more free places for that'),
  ('e_title_not_earned', 'Цього титулу в тебе ще немає', 'You have not earned that title yet')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, pg_temp.names(l.code, t.uk), t.src, '0342 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.text is distinct from excluded.text      -- or whose wording was corrected here; what an admin typed stays
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (48)
with t(k, uk, src) as (values
  ('Keeper of the Bestiary', 'Живий бестіарій', 'Keeper of the Bestiary'),
  ('Unwelcome at Court', 'Небажана персона', 'Unwelcome at Court'),
  ('Lamp of the Deep', 'Світоч глибин', 'Lamp of the Deep'),
  ('Still Standing', 'Досі на ногах', 'Still Standing'),
  ('Hard to Kill', 'Міцний горішок', 'Hard to Kill'),
  ('Not a Scratch', 'Жодної подряпини', 'Not a Scratch'),
  ('In No Hurry', 'Нікуди не поспішає', 'In No Hurry'),
  ('Reader of Riddles', 'На ти із загадками', 'Reader of Riddles'),
  ('Friend of the Kettle', 'Душа кухні', 'Friend of the Kettle'),
  ('The Town''s Right Hand', 'Права рука міста', 'The Town''s Right Hand'),
  ('Master of One Thing', 'Золоті руки', 'Master of One Thing'),
  ('Host of Many Heads', 'Рогата вітальня', 'Host of Many Heads'),
  ('Known at Every Gate', 'Відоме ім’я', 'Known at Every Gate'),
  ('Has the Last Word', 'Останнє слово', 'Has the Last Word'),
  ('First in the Hall', 'Перше ім’я Зали', 'First in the Hall'),
  ('Never Paid Full Price', 'Купує за півціни', 'Never Paid Full Price'),
  ('Knows a Shorter Way', 'Знає коротший шлях', 'Knows a Shorter Way'),
  ('Salt in the Boots', 'Сіль у чоботях', 'Salt in the Boots'),
  ('Nobody''s Admiral', 'Нічий адмірал', 'Nobody''s Admiral'),
  ('Finished the Unfinished', 'Крапка в Недоробленому', 'Finished the Unfinished'),
  ('Keeper of the Embers', 'Жарина в долонях', 'Keeper of the Embers'),
  ('Kept the King Awake', 'Безсоння Короля', 'Kept the King Awake'),
  ('Home After Midnight', 'Додому за північ', 'Home After Midnight'),
  ('Further Than the Map', 'Далі, ніж мапа', 'Further Than the Map'),
  ('Kinds of monsters beaten', 'Подолані види монстрів', 'Kinds of monsters beaten'),
  ('Rulers and guardians beaten', 'Подолані володарі й вартові', 'Rulers and guardians beaten'),
  ('Dungeons beaten down to the last floor', 'Підземелля, пройдені до останнього ярусу', 'Dungeons beaten down to the last floor'),
  ('Fights won', 'Виграні бої', 'Fights won'),
  ('Fights won with less than a quarter of your health', 'Бої, виграні з менш ніж чвертю здоров’я', 'Fights won with less than a quarter of your health'),
  ('Fights won without losing any health', 'Бої, виграні без втрати здоров’я', 'Fights won without losing any health'),
  ('Fights won in ten turns or more', 'Бої, виграні за десять ходів і довше', 'Fights won in ten turns or more'),
  ('Grand combos found', 'Знайдені великі комбо', 'Grand combos found'),
  ('Different dishes cooked', 'Різні приготовані страви', 'Different dishes cooked'),
  ('Orders of towns filled', 'Виконані замовлення міст', 'Orders of towns filled'),
  ('Level of your best profession', 'Рівень твоєї найкращої професії', 'Level of your best profession'),
  ('Trophies on the walls of your home', 'Трофеї на стінах твого дому', 'Trophies on the walls of your home'),
  ('Reputation earned with the kingdoms', 'Репутація, здобута в королівствах', 'Reputation earned with the kingdoms'),
  ('Duels won', 'Виграні дуелі', 'Duels won'),
  ('Weeks among the first three of the Hall of Names', 'Тижні в першій трійці Зали імен', 'Weeks among the first three of the Hall of Names'),
  ('Gold turned over as a merchant', 'Золото, що пройшло через твою торгівлю', 'Gold turned over as a merchant'),
  ('Places you have been to', 'Відвідані місця', 'Places you have been to'),
  ('Miles sailed', 'Милі під вітрилом', 'Miles sailed'),
  ('Battles at sea won', 'Виграні морські битви', 'Battles at sea won'),
  ('Tasks done for Perpetua Thwaite', 'Виконані завдання Перпетуї Твейт', 'Tasks done for Perpetua Thwaite'),
  ('Embers of the day lit', 'Запалені жарини дня', 'Embers of the day lit'),
  ('Chests carried home from the King''s Night', 'Скрині, принесені з Ночі Короля', 'Chests carried home from the King''s Night'),
  ('Fights won after dark', 'Бої, виграні вночі', 'Fights won after dark'),
  ('Experience won past the last level', 'Досвід понад останній рівень', 'Experience won past the last level')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, pg_temp.names(l.code, t.uk), t.src, '0342 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.text is distinct from excluded.text      -- or whose wording was corrected here; what an admin typed stays
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

drop table if exists pg_temp.came_in_bulk;
notify pgrst, 'reload schema';
