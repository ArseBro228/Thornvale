-- v0.34.4: a Bounty board in every city, with bounties for the lands around it.
-- The only board in the world hung in Hearthmoor, on the isle nobody can sail back to: every bounty and Wanted notice was
-- out of reach from the moment a hero chose a banner, and so was the Royal Court's "Answer the board". The lands added
-- since v0.15.7 (217 of the kingdoms, 239 across the sea) had no bounty at all, so nothing repeatable was left past
-- level 43. Now:
-- 1. A board stands by the gate of every crown city and port (guild cities still build their own).
-- 2. Every land has its bounty (15 wins), and every land with a ruler or a lair its Wanted notice.
-- 3. A board posts what is near your level and near the road: lands of your own kingdom, of the kingdom whose city you
--    stand in, and lands without a crown, all on this side of the sea. Hearthmoor posts the isle only.
-- Re-runnable.

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------- the boards
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort)
select z.id || '_board', z.id, 'Bounty board', 'quests', 'board', 'town', 4, 3, 'Notices from three kingdoms'' worth of trouble, nailed up by the gate.', 2
  from public.zones z
 where z.city and z.settlement is null
   and not exists (select 1 from public.city_spots s where s.city = z.id and s.npc = 'board')
on conflict (id) do nothing;

-- ---------------------------------------------------------------- the bounties
alter table public.quests add column if not exists land text references public.regions(id);
comment on column public.quests.land is 'board quests: the land it is about (which boards post it)';

insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, land)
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
         when 'mountain' then 'Something knocks down the cairns in ' || r.name || ' as fast as they are built. Fifteen fewer of it, and the pass holds.'
         when 'fog'      then 'People walk into the fog of ' || r.name || ', and other things walk out. Send fifteen of those back.'
         else 'The Watch pays for every beast culled in ' || r.name || '.' end,
       greatest(1, r.min_level - 1), 'land', r.id, 15, r.min_level + 1,
       public.quest_gold('land', 15, r.min_level + 1, false), public.quest_xp('land', 15, r.min_level + 1, false),
       true, 100 + r.min_level, r.id
  from public.regions r
 where r.open and not r.water
   and exists (select 1 from public.zones z join public.monsters m on m.zone_id = z.id
                where z.region = r.id and z.dungeon is null and z.settlement is null and m.kind in ('normal', 'aggressive'))
   -- the land of a crown city is quiet; the hunting place at its gate belongs to the steward's quests
   and not exists (select 1 from public.zones c where c.region = r.id and c.city and c.settlement is null and c.id <> 'hearthmoor')
on conflict (id) do nothing;

insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, land)
select 'wanted_' || b.id, 'board', 'Wanted: ' || b.name,
       format('%s holds %s. The Watch has put a price on that head. Look for the lair; do not go alone if you can help it.', b.name, r.name),
       greatest(1, b.level - 2), 'kill', b.id, 1, b.level,
       public.quest_gold('kill', 1, b.level, true), public.quest_xp('kill', 1, b.level, true), true, 200 + b.level, r.id
  from public.regions r
  cross join lateral (select m.* from public.monsters m join public.zones z on z.id = m.zone_id
                       where z.region = r.id and z.dungeon is null and z.settlement is null and m.kind = 'boss'
                       order by m.level desc, m.id limit 1) b
 where r.open and not r.water
on conflict (id) do nothing;

-- The older ones learn which land they are about.
update public.quests q set land = q.target from public.regions r where q.npc = 'board' and q.kind = 'land' and r.id = q.target and q.land is null;
update public.quests q set land = z.region from public.monsters m join public.zones z on z.id = m.zone_id
 where q.npc = 'board' and q.kind = 'kill' and m.id = q.target and q.land is null;

-- ---------------------------------------------------------------- what a board posts
-- The 24 notices that suit a hero best: near their level first, then near on the map. A level 36 hero has a hundred lands
-- to choose from, and this list travels to the client with every look at the city.
create or replace function public.board_posts(p_level int, p_side text, p_here text) returns text[]
language plpgsql stable security definer set search_path = public as $$
declare hr public.regions;
begin
  select * into hr from public.regions where id = p_here;
  return coalesce((select array_agg(o.id) from (
    select q.id from public.quests q left join public.regions ql on ql.id = q.land
     where q.npc = 'board' and q.min_level <= p_level + 2 and (q.max_level is null or p_level <= q.max_level)
       and q.target_level >= p_level - 8
       and (ql.id is null or hr.id is null
            or (ql.continent is not distinct from hr.continent and public.on_isle(ql.id) = public.on_isle(hr.id)
                and (ql.side is null or ql.side = p_side or ql.side = hr.side)))
     order by abs(q.target_level - p_level) + coalesce(sqrt(power(ql.x - hr.x, 2) + power(ql.y - hr.y, 2)), 0) / 60.0, q.id
     limit 24) o), '{}');
end $$;
revoke all on function public.board_posts(int, text, text) from public, anon, authenticated;

select pg_temp.patch('public.get_city_state_core()', 'declare c public.characters; bs record;', 'declare c public.characters; bs record; posts text[]; /* v0344 */');
select pg_temp.patch('public.get_city_state_core()', '  select * into bs from public.belt_stats(c.id);
', '  select * into bs from public.belt_stats(c.id);
  posts := public.board_posts(c.level, c.side, (select z.region from public.zones z where z.id = c.location));   -- v0344
');
select pg_temp.patch('public.get_city_state_core()', 'and (q.npc <> ''board'' or q.target_level >= c.level - 8 /* v0157 near */)',
  'and (q.npc <> ''board'' or q.id = any(posts) /* v0344 */)');
