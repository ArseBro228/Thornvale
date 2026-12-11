-- 0105 (v0.15.7): quests brought up to date, bounties for every land, and the board of the fallen.
-- Re-runnable. Arsen's ask: a board at the Bounty Board that shows heroes who failed a quest by
-- being beaten by its target; rework all quests and fix the outdated ones.
--
-- * Quests gain a third kind, 'land': win N fights anywhere in one land. The Bounty Board now has
--   one such bounty for each of the open lands (the old board only knew the 13 places of the first
--   five lands) and a "Wanted" notice for the ruler boss of each of the 17 great lands. The 13 old
--   place bounties are retired: whoever holds one can still finish it, but they are no longer offered.
-- * The board only offers bounties near your level (up to 2 levels above you, 8 below).
-- * Rewards follow one formula tied to what a fight pays at the target's level (fight_income):
--   a counting quest pays 60% of its fights on top of them, a boss quest pays about 15 fights.
-- * Quest texts say which land a place is in when it is not the Vale, and that bosses sit in a lair.
-- * Board of the fallen: a hero beaten by a monster that one of their quests asks for is posted on
--   the board (hero, quest, monster, place). A Bounty Board contract is lost on the spot and must be
--   taken again (no waiting); quests from people keep their progress. Another hero who then beats
--   that same monster within a day avenges the fallen and is paid a purse by the Watch.
-- Every number is a first guess.

-- ---------------------------------------------------------------------------
-- Quest kind 'land'
-- ---------------------------------------------------------------------------
alter table public.quests drop constraint if exists quests_kind_check;
alter table public.quests add constraint quests_kind_check check (kind in ('kill', 'zone', 'land'));

create or replace function public.quest_gold(p_kind text, p_need int, p_level int, p_boss boolean) returns int
language sql immutable as $$
  select greatest(5, round(case when p_boss then public.fight_income(p_level) * 15
                               else p_need * public.fight_income(p_level) * 0.6 end))::int
$$;
create or replace function public.quest_xp(p_kind text, p_need int, p_level int, p_boss boolean) returns int
language sql immutable as $$
  select greatest(10, round(case when p_boss then (p_level * 12 + 6) * 10
                                else p_need * (p_level * 12 + 6) * 0.6 end))::int
$$;

-- ---------------------------------------------------------------------------
-- The fallen
-- ---------------------------------------------------------------------------
create table if not exists public.quest_failures (
  id            bigint generated always as identity primary key,
  character_id  uuid not null references public.characters(id) on delete cascade,
  hero_name     text not null,
  hero_level    int  not null,
  quest_id      text not null references public.quests(id) on delete cascade,
  quest_title   text not null,
  board         boolean not null default false,       -- a Bounty Board contract (it was lost)
  monster_id    text not null,
  monster_name  text not null,
  monster_level int  not null,
  place         text,
  land          text,
  purse         int  not null default 0,
  created_at    timestamptz not null default now(),
  avenged_by    text,
  avenged_at    timestamptz
);
create index if not exists quest_failures_recent on public.quest_failures (created_at desc);
create index if not exists quest_failures_open on public.quest_failures (monster_id) where avenged_by is null;
alter table public.quest_failures enable row level security;   -- no policies: read through fallen_board()

create or replace function public.fallen_purse(p_level int) returns int language sql immutable as $$
  select greatest(5, round(public.fight_income(p_level) * 3))::int
$$;

-- Quest progress on a win; a posting on the board of the fallen on a defeat; a purse for the avenger.
create or replace function public.battle_quest_progress() returns trigger
language plpgsql security definer set search_path = public as $$
declare zid text; rid text; zname text; rname text; c public.characters; r record; f public.quest_failures; posted boolean := false;
begin
  if old.status <> 'active' or new.status not in ('won', 'lost') then return new; end if;
  select m.zone_id, z.region, z.name, rg.name into zid, rid, zname, rname
    from public.monsters m join public.zones z on z.id = m.zone_id join public.regions rg on rg.id = z.region
   where m.id = new.monster_id;
  if new.status = 'won' then
    update public.character_quests cq
       set progress = least(q.need, cq.progress + 1),
           status = case when cq.progress + 1 >= q.need then 'ready' else 'active' end
      from public.quests q
     where q.id = cq.quest_id and cq.character_id = new.character_id and cq.status = 'active'
       and ((q.kind = 'kill' and q.target = new.monster_id) or (q.kind = 'zone' and q.target = zid)
            or (q.kind = 'land' and q.target = rid));
    -- Avenge the oldest hero this monster put on the board (not yourself, within a day).
    select * into f from public.quest_failures
     where monster_id = new.monster_id and avenged_by is null and character_id <> new.character_id
       and created_at > now() - interval '24 hours'
     order by id limit 1 for update skip locked;
    if f.id is not null then
      select * into c from public.characters where id = new.character_id;
      update public.quest_failures set avenged_by = c.name, avenged_at = now() where id = f.id;
      update public.characters set gold = least(2000000000, gold::bigint + f.purse)::int where id = c.id;
      perform public.write_log(c.id, 'win', format('You avenged %s, who fell to %s. The Watch pays you a purse of %s gold.',
        f.hero_name, case when f.monster_name like 'The %' then f.monster_name else 'the ' || f.monster_name end, f.purse));
      perform public.write_log(f.character_id, 'info', format('%s avenged you: %s is dead.', c.name,
        case when f.monster_name like 'The %' then f.monster_name else 'the ' || f.monster_name end));
    end if;
    return new;
  end if;

  -- Defeat.
  select * into c from public.characters where id = new.character_id;
  for r in
    select q.* from public.character_quests cq join public.quests q on q.id = cq.quest_id
     where cq.character_id = new.character_id and cq.status = 'active'
       and ((q.kind = 'kill' and q.target = new.monster_id) or (q.kind = 'zone' and q.target = zid)
            or (q.kind = 'land' and q.target = rid))
     order by (q.npc = 'board') desc, q.sort
  loop
    -- One posting per defeat, and one per quest every six hours, so a night of Auto-Battle defeats
    -- does not flood the board.
    if not posted and not exists (select 1 from public.quest_failures x where x.character_id = c.id and x.quest_id = r.id
                      and x.created_at > now() - interval '6 hours') then
      insert into public.quest_failures (character_id, hero_name, hero_level, quest_id, quest_title, board,
                                         monster_id, monster_name, monster_level, place, land, purse)
      values (c.id, c.name, c.level, r.id, r.title, r.npc = 'board', new.monster_id, new.monster_name, new.monster_level,
              zname, rname, public.fallen_purse(new.monster_level));
      posted := true;
    end if;
    if r.npc = 'board' then
      -- The contract is lost. It can be taken again at once.
      delete from public.character_quests where character_id = c.id and quest_id = r.id and times_done = 0;
      update public.character_quests set status = 'claimed', progress = 0, claimed_at = now() - public.bounty_cooldown()
       where character_id = c.id and quest_id = r.id and status = 'active';
      perform public.write_log(c.id, 'loss', format('Bounty failed: %s. Your name goes up on the board of the fallen. Take the contract again at the Bounty Board.', r.title));
    else
      perform public.write_log(c.id, 'loss', format('Your defeat on the quest "%s" is posted on the board of the fallen.', r.title));
    end if;
  end loop;
  return new;
end $$;

-- The board: the last three days, newest first.
create or replace function public.fallen_board() returns json
language sql stable security definer set search_path = public as $$
  select coalesce(json_agg(json_build_object(
    'id', f.id, 'hero', f.hero_name, 'level', f.hero_level, 'quest', f.quest_title, 'board', f.board,
    'monster_id', f.monster_id, 'monster', f.monster_name, 'monster_level', f.monster_level,
    'place', f.place, 'land', f.land, 'purse', f.purse, 'at', f.created_at,
    'avenged_by', f.avenged_by, 'avenged_at', f.avenged_at,
    'open', f.avenged_by is null and f.created_at > now() - interval '24 hours',
    'mine', f.character_id = (select id from public.characters where user_id = auth.uid() limit 1)) order by f.id desc), '[]'::json)
  from (select * from public.quest_failures where created_at > now() - interval '3 days' order by id desc limit 40) f
$$;
revoke all on function public.fallen_board() from public, anon;
grant execute on function public.fallen_board() to authenticated;

-- ---------------------------------------------------------------------------
-- The board offers what is near your level
-- ---------------------------------------------------------------------------
create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;          -- already patched
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

select pg_temp.patch('public.get_city_state_core()'::regprocedure,
  'or (q.min_level <= c.level + 2 and (q.max_level is null or c.level <= q.max_level)',
  'or (q.min_level <= c.level + 2 and (q.max_level is null or c.level <= q.max_level)
             and (q.npc <> ''board'' or q.target_level >= c.level - 8 /* v0157 near */)');

-- ---------------------------------------------------------------------------
-- Quests: rewards, texts, new bounties
-- ---------------------------------------------------------------------------
-- The 13 old place bounties are retired (max_level 0 = never offered; active ones can be finished).
update public.quests set max_level = 0 where npc = 'board' and kind = 'zone' and id like 'bounty\_%' and max_level is distinct from 0;

-- One bounty per open land.
insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort)
select 'land_' || r.id, 'board', 'Bounty: ' || r.name,
       case r.terrain
         when 'meadow'   then 'The Watch pays for every beast culled in ' || r.name || '. Fifteen will do.'
         when 'fen'      then 'Things crawl out of the water in ' || r.name || '. Send fifteen of them back.'
         when 'highland' then 'The thorns climb higher every night in ' || r.name || '. Cut down fifteen of what lives in them.'
         when 'ash'      then 'Embers on the wind from ' || r.name || '. Put out fifteen of whatever carries them.'
         when 'wither'   then 'Something grows in ' || r.name || ' where nothing should. Fifteen kills, paid on return.'
         when 'fungal'   then 'The spores of ' || r.name || ' are on the road again. Thin out fifteen of what sheds them.'
         when 'coast'    then 'Wreckers and worse along ' || r.name || '. The harbourmasters pay for fifteen.'
         when 'volcano'  then 'The ground in ' || r.name || ' spits things out. Fifteen of them, before they wander.'
         when 'desert'   then 'Caravans will not cross ' || r.name || ' until it is safer. Fifteen kills is a start.'
         when 'ice'      then 'The cold in ' || r.name || ' has teeth. Bring down fifteen of them.'
         when 'cavern'   then 'The miners will not go back into ' || r.name || '. Clear fifteen of what waits in the dark.'
         when 'storm'    then 'Something rides the thunder over ' || r.name || '. Ground fifteen of them.'
         when 'crystal'  then 'The singing in ' || r.name || ' gets louder. Silence fifteen of the singers.'
         else 'The Watch pays for every beast culled in ' || r.name || '.' end,
       greatest(1, r.min_level - 1), 'land', r.id, 15, r.min_level + 1,
       public.quest_gold('land', 15, r.min_level + 1, false), public.quest_xp('land', 15, r.min_level + 1, false),
       true, 100 + r.min_level
  from public.regions r
 where r.open and not r.water
   and exists (select 1 from public.zones z join public.monsters m on m.zone_id = z.id
                where z.region = r.id and m.kind in ('normal', 'aggressive'))
on conflict (id) do update set title = excluded.title, intro = excluded.intro, min_level = excluded.min_level,
    target_level = excluded.target_level, reward_gold = excluded.reward_gold, reward_xp = excluded.reward_xp, sort = excluded.sort;

-- A Wanted notice for the strongest boss of each great land.
insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort)
select 'wanted_' || b.id, 'board', 'Wanted: ' || b.name,
       format('%s holds %s. The Watch has put a price on that head. Look for the lair; do not go alone if you can help it.',
              b.name, r.name),
       greatest(1, b.level - 2), 'kill', b.id, 1, b.level,
       public.quest_gold('kill', 1, b.level, true), public.quest_xp('kill', 1, b.level, true), true, 200 + b.level
  from public.regions r
  cross join lateral (select m.* from public.monsters m join public.zones z on z.id = m.zone_id
                       where z.region = r.id and m.kind = 'boss' order by m.level desc, m.id limit 1) b
 where r.parent is null and r.open and not r.water
on conflict (id) do update set title = excluded.title, intro = excluded.intro, min_level = excluded.min_level,
    target_level = excluded.target_level, reward_gold = excluded.reward_gold, reward_xp = excluded.reward_xp, sort = excluded.sort;

-- Rewards of the older quests on the same formula (initiations keep their token pay).
update public.quests q
   set reward_gold = public.quest_gold(q.kind, q.need, q.target_level, coalesce(m.kind = 'boss', false)),
       reward_xp   = public.quest_xp(q.kind, q.need, q.target_level, coalesce(m.kind = 'boss', false))
  from public.quests q2 left join public.monsters m on q2.kind = 'kill' and m.id = q2.target
 where q2.id = q.id and q.reward_class is null and q.npc in ('captain', 'mag', 'wren');

-- A kill quest's level is its monster's level (three had drifted).
update public.quests q set target_level = m.level
  from public.monsters m where q.kind = 'kill' and m.id = q.target and q.reward_class is null and q.target_level <> m.level;

-- Texts: name the land when it is not the Vale, and the lair when the target is a boss.
update public.quests q set intro = v.intro
  from (values
    ('cap_mother',   'Everything in Mossy Hollow grows from one root. Old Mother Bramble keeps a lair at the back of the hollow. Cut her down, and the hollow breathes again.'),
    ('cap_ghast',    'The old miller still grinds at night, in his lair off the Old Mill Road. Whatever he grinds now, it is not grain.'),
    ('cap_colossus', 'Something in the Sunken Quarry wears the mountain as armor. It has a lair at the bottom of the pit. Break it.'),
    ('cap_warden',   'North-west, in the Thornspire Heights, the Thornwarden guards the ruins the way I guard this city. One of us has to go. Find the lair in Thornspire Ruins.'),
    ('cap_khan',     'The Charred Khan rides again on the Ashen Steppe, far out in the Ashen Marches. The steppe needs a better ruler. Fewer would do.'),
    ('mag_fen',      'The good lilies only grow where the fen is angriest: the Weeping Fen, in the Lisle Fens, a long road from here. Make it a little less angry.'),
    ('mag_witch',    'The bog witches of the Weeping Fen, out in the Lisle Fens, sell bad medicine and give my trade a bad name. Close their shops.'),
    ('mag_heart',    'Briarblood comes from the Heart of the Briars, up in the Thornspire Heights. Bring me peace there long enough to tap it.'),
    ('mag_mire',     'Glasswater Mire, in the Ashen Marches, shows things that are not there yet. I would like to see less of them.'),
    ('wren_chapel',  'My old chapel lies under the water now, in the Lisle Fens, and its faithful still come to prayers. Free them.'),
    ('wren_morwen',  'Morwen was a healer once. She drowned saving a child. Now she drowns children, from a lair in the Weeping Fen of the Lisle Fens. End it.'),
    ('wren_barrow',  'In Hollowcrown Barrow, out in the Ashen Marches, the old kings'' guards never stopped their watch. Relieve them.'),
    ('wren_king',    'The Barrow King still wears his crown, in his lair under Hollowcrown Barrow in the Ashen Marches. Take it off him, and his head if it comes too.')
  ) v(id, intro)
 where q.id = v.id and q.intro is distinct from v.intro;
