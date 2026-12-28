-- Goals for the higher levels: a story from level 31 to 70, and the Hall of Names.
--
--   1. "The Unfinished": fifteen quests for every side, first_<side>_16 to _30, so that they follow the steward's story by themselves: the offer
--      of get_city_state_core(), the "Next step" and the Chronicle all look for that name. The first four are done at home and differ by side, the
--      others are the same for everybody and lead over the sea. Perpetua Thwaite gives them, at a table in the seven capitals and beside the
--      envoys' halls. They are handed in where the hero stands. Whoever changes sides goes on where they were. story_ends says who finished it.
--   2. Experience won past the highest level is counted (characters.xp_over); nothing is paid for it.
--   3. The Hall of Names: ladder('week' | 'level' | 'duels' | 'guilds'). A list is worked out when somebody looks and it is older than ten
--      minutes, and kept in ladder_places. The week counts experience in wins at the hero's own level, from their first visit since Monday
--      (UTC, as hero_days). The three first of every week stay in ladder_firsts.
--
-- Pages of older versions know no giver of quests by the name of 'surveyor', so her tables have a kind of their own ('survey'), which those
-- pages pass over; the game reads it as a place with quests (loadTown() in src/lib/city.svelte.ts).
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
-- 1. The Unfinished
-- ------------------------------------------------------------------------------------------------

insert into public.story_relics (id, name, flavor, kind, amount, icon, sort) values
  ('relic_lamp', 'The Surveyor''s Lamp', 'It has been one floor deeper than she has. She would like to know what it saw, and she will never ask.', 'perk', 1, '🪔', 13),
  ('relic_candle', 'Stub of the Last Candle', 'It burned through forty years of one midnight. There is exactly one morning left in it.', 'stat', 2, '🕯️', 14),
  ('relic_blankcoin', 'Coin Without a Face', 'Struck for an emperor who was not there. Which side is heads has to be agreed on first.', 'perk', 1, '🪙', 15),
  ('relic_gloves', 'The Mourner''s Gloves', 'The first who ran left them on the stair. They are still warm. That is not on the map.', 'stat', 2, '🧤', 16)
on conflict (id) do update set name = excluded.name, flavor = excluded.flavor, kind = excluded.kind, amount = excluded.amount, icon = excluded.icon, sort = excluded.sort;

drop table if exists pg_temp.unf_home, pg_temp.unf;
-- What the first four are about: a land of their own side (or one that is nobody's, at its border), its ruler, and a dungeon.
create temp table unf_home (side text primary key, land text, ruler text, dungeon text);
insert into unf_home values
 ('kaldmark',  'kl_rimespire',       'jotun_ragna',                 'glaciers_gullet'),
 ('valdremar', 'kl_holy_shrines',    'edmund_the_black_saint',      'halls_of_the_brass_oath'),
 ('sunreach',  'kl_honey_firesands', 'djinn_lord_livia',            'imperial_undercourt'),
 ('duskmere',  'kl_tidesump',        'kenver_the_corpse_collector', 'sea_kings_cellar'),
 ('sylvarran', 'kl_moss_sedgemarsh', 'thandril_reedmother',         'mothers_larder'),
 ('varnholt',  'kl_withermoor',      'huntsman_bramwell',           'slag_deeps'),
 ('ashcross',  'kl_witherfall',      'malkin_the_last_mayor',       'cistern_of_a_thousand_steps');

-- fare: gold for the next ship, on top of the pay
create temp table unf (n int primary key, lv int, kind text, target text, need int, fare int, relic text, title text, intro text);
insert into unf values
 (16, 31, 'land', '@land', 10, 0, null, 'A map of what is missing',
  '"An old woman on your isle writes to me that thorns grow where something was left unfinished. I have measured them for eleven years, and I cannot prove her wrong. Nor right." Perpetua Thwaite, surveyor of the Accord, hands you one end of her chain. Win 10 fights in the land she has marked, so that somebody can measure it and come back.'),
 (17, 33, 'kill', '@ruler', 1, 0, null, 'Still at their post',
  '"Every land on my sheet has one who was told to hold it until somebody came back. Nobody came back. They are still holding." She draws a very small cross. "Go and tell them it is over. They will take it badly." Beat the ruler of the land you have measured.'),
 (18, 35, 'kill', '@floor1', 1, 0, null, 'A door nobody closed',
  '"The last people who went down there meant to be back for supper. That was the night of the Thornfall." She does not look up from her sheet. "The door is still open, and something has taken to guarding it." Beat the guardian of the first floor.'),
 (19, 38, 'kill', '@floor2', 1, 400, 'relic_lamp', 'One floor further down',
  '"You closed the door. Good. Now they come up through the floor." She pushes her lamp over to you. "Somebody always stops one floor too early. That is the whole of my science." Beat the guardian of the second floor. The fare to Varrow Landing lies under the lamp: she will be there before you.'),
 (20, 41, 'land', 'cl_ember_reefs', 10, 0, null, 'A coast without a king',
  '"No crown ever finished taking this shore, so nobody ever finished leaving it." On her table lies the coast behind Varrow Landing now, with a stone on every corner against its wind. Win 10 fights on the Ember Reefs, where the corsairs careen their ships. She would like to land a boat there. Once would do.'),
 (21, 43, 'kill', 'admiral_hadrix_of_no_nation', 1, 0, null, 'Admiral of nobody',
  '"He had a fleet, a flag and an order to sail home. The country that gave the order was gone before the tide turned. He has been at sea ever since, and he sends everybody the bill." Beat Admiral Hadrix of No Nation, and strike his flag. Bring it, if it comes off.'),
 (22, 45, 'kill', 'dg_saltmaw_caves_3_g', 1, 0, null, 'The half that is the tide''s',
  '"Half of Saltmaw belongs to the tide, and the other half to what the tide brought in. My best rod went in with it, with twenty years of notches on it." Beat the Wreck Hoarder on the third floor of the Saltmaw Caves. If you see a rod with brass ends, it is hers.'),
 (23, 48, 'kill', 'dg_vaults_of_the_last_vigil_1_g', 1, 1200, 'relic_candle', 'The last vigil',
  '"They swore to watch over their dead until dawn. The thorns came at midnight, and by their own count it is midnight still." Beat the Lych Warden at the gate of the Vaults of the Last Vigil. Then say aloud that it is morning; somebody ought to. The fare to Dustwater is in the envelope.'),
 (24, 50, 'kill', 'harun_wellkeeper', 1, 0, null, 'Wells that remember',
  '"Harun''s people dug eleven wells and stopped at the twelfth, because the twelfth one answered. He has told nobody what it said." There is sand in her hair and in her ink. Beat Harun Wellkeeper: he has never told anything to anybody who had not.'),
 (25, 53, 'kill', 'dg_emberwrights_descent_3_g', 1, 0, null, 'Somebody lit these on purpose',
  '"Those fires were lit for one casting. The bell was poured, nobody came to ring it, and so nobody ever told the fires to stop." Beat the Master Caster on the third floor of the Emberwright''s Descent. She would like one thing on this map to be finished, and she has decided on the bell.'),
 (26, 56, 'kill', 'dg_lost_mint_1_g', 1, 3000, 'relic_blankcoin', 'Coins for a dead man',
  '"The Empire went on striking coins for eleven days after it had no emperor to put on them. Where the face belongs, they are blank. I should like one for my sheet." Beat the Gate Sentinel of the Lost Mint. The fare to Last Wharf she pays in coins that do have a face.'),
 (27, 60, 'land', 'cl_elder_briar_wastes', 10, 0, null, 'Where the paper ends',
  '"Everybody knows where the thorns came out. I should like to know where they went in." In Last Wharf she keeps her back to the wall and the shutters closed. Win 10 fights in the Elder Briar Wastes, and count your steps. Beyond them she has no more paper, only an opinion.'),
 (28, 64, 'kill', 'hesper_the_bloom', 1, 0, null, 'The bloom',
  '"Those gardens were planted by somebody who meant to come back and weed. What came up has a name by now, and it thinks with every root at once." Beat Hesper the Bloom. "Cut it where it flowers," Perpetua says. "That is the part that wants something."'),
 (29, 67, 'kill', 'dg_barrow_of_cold_hands_1_g', 1, 0, 'relic_gloves', 'Cold hands',
  '"Somebody lies down there with both hands stretched out. The mourners ran before they could be folded. I made the drawing. I have not slept well since." Beat the Lych Warden at the gate of the Barrow of Cold Hands, so that somebody may go down and fold them.'),
 (30, 70, 'do', 'king', 10, 0, null, 'What Aldric Vane did not finish',
  '"All my lines run through one man. He rode into the briars to make a bargain, and he came out wearing it. Nobody has ever heard the end of his sentence." Perpetua Thwaite rolls up the map and gives it to you. "I am sixty-one. Go and interrupt him." Strike the Briar King 10 times.');

insert into public.quests as q (id, npc, title, intro, min_level, requires, kind, target, need, target_level, reward_gold, reward_xp, reward_qty, repeatable, sort, reward_relic)
select 'first_' || h.side || '_' || u.n, 'surveyor', u.title, u.intro, u.lv, 'first_' || h.side || '_' || (u.n - 1), u.kind,
       case u.target when '@land' then h.land when '@ruler' then h.ruler when '@floor1' then 'dg_' || h.dungeon || '_1_g' when '@floor2' then 'dg_' || h.dungeon || '_2_g' else u.target end,
       u.need, u.lv,
       -- paid like the steward's: a land the income of 20 fights and a tenth of the level, a ruler or a guardian 33 fights and 13%
       round(public.fight_income(u.lv) * case u.kind when 'land' then 20 else 33 end)::int + u.fare,
       round(public.xp_to_next(u.lv) * case u.kind when 'land' then 0.10 else 0.13 end, -2)::int,
       0, false, -93 + u.n, u.relic
  from unf u cross join unf_home h order by h.side, u.n
on conflict (id) do update set title = excluded.title, intro = excluded.intro, min_level = excluded.min_level, kind = excluded.kind, target = excluded.target, need = excluded.need,
  target_level = excluded.target_level, reward_gold = excluded.reward_gold, reward_xp = excluded.reward_xp, sort = excluded.sort, reward_relic = excluded.reward_relic;

-- Her tables: where a steward sits, and where the envoys keep a hall.
do $$ declare d text := (select pg_get_constraintdef(oid) from pg_constraint where conrelid = 'public.city_spots'::regclass and conname = 'city_spots_kind_check'); begin
  if position('''survey''' in d) > 0 then return; end if;
  alter table public.city_spots drop constraint city_spots_kind_check;
  execute 'alter table public.city_spots add constraint city_spots_kind_check ' || replace(d, 'ARRAY[', 'ARRAY[''survey''::text, ');
end $$;
insert into public.city_spots as s (id, city, name, kind, npc, area, x, y, blurb, sort)
select c.city || '_surveyor', c.city, 'Surveyor''s table', 'survey', 'surveyor', 'town', 9, -3,
       'Perpetua Thwaite, surveyor of the Accord, and a map with more white on it than ink.', 4
  from (select distinct city from public.city_spots where npc in ('steward', 'envoys')) c
on conflict (id) do update set name = excluded.name, kind = excluded.kind, npc = excluded.npc, x = excluded.x, y = excluded.y, blurb = excluded.blurb, sort = excluded.sort;

select pg_temp.patch('public.quest_giver_require(quests)'::regprocedure, '''surveyor''',
$a$case when q.reward_class is not null then 'trainer' else 'quests' end$a$,
$b$case when q.reward_class is not null then 'trainer' when q.npc = 'surveyor' then 'survey' else 'quests' end$b$);

-- Taken at one of her tables, handed in wherever the hero stands.
select pg_temp.patch('public.quest_afar(quests)'::regprocedure, '''surveyor''',
$a$  if not (q.npc = 'steward'$a$,
$b$  if q.npc = 'surveyor' then return true; end if;   /* v0338 */
  if not (q.npc = 'steward'$b$);
select pg_temp.patch('public.get_city_state_core()'::regprocedure, '''surveyor''',
$a$'afar', q.npc = 'steward' and public.quest_afar(q)$a$,
$b$'afar', q.npc in ('steward', 'surveyor') and public.quest_afar(q)$b$);
-- The next part is named up to six levels ahead, like the steward's.
select pg_temp.patch('public.get_city_state_core()'::regprocedure, 'case when q.npc in (''steward'', ''surveyor'') then 6',
$a$case when q.npc = 'steward' then 6$a$,
$b$case when q.npc in ('steward', 'surveyor') then 6$b$);

-- A strike at the Briar King is a deed that quests can count (quest_do() tells the embers of the day as well).
select pg_temp.patch('public.attack_boss(text)'::regprocedure, 'quest_do(c.id, ''king'')', $a$public.ember_do(c.id, 'king');$a$, $b$public.quest_do(c.id, 'king');$b$);

-- Who finished the story, and when. Nothing else is said about it here.
create table if not exists public.story_ends (
  character_id uuid primary key references public.characters(id) on delete cascade,
  at timestamptz not null default now()
);
alter table public.story_ends enable row level security;
select pg_temp.patch('public.claim_quest(text)'::regprocedure, 'story_ends',
$a$  if rel is not null then perform public.relic_grant(cid, rel); end if;   /* v0211 keepsakes */$a$,
$b$  if rel is not null then perform public.relic_grant(cid, rel); end if;   /* v0211 keepsakes */
  if p_id like 'first\_%\_30' then insert into public.story_ends (character_id) values (cid) on conflict do nothing; end if;   /* v0338 */$b$);

-- Another banner, the same surveyor: what a hero has of her goes along. Only what is under way at home (no. 1 to 4 lie in other lands for
-- another side) begins again; what is done stays done.
select pg_temp.patch('public.side_set(characters,text)'::regprocedure, '''surveyor''',
$a$  update public.characters set side = s.id, side_since = now() where id = c.id;$a$,
$b$  update public.characters set side = s.id, side_since = now() where id = c.id;
  update public.character_quests cq set quest_id = hers.new_id, progress = case when cq.status = 'active' and hers.n < 20 then 0 else cq.progress end   /* v0338 */
    from (select q.id, 'first_' || s.id || '_' || split_part(q.id, '_', 3) as new_id, split_part(q.id, '_', 3)::int as n from public.quests q where q.npc = 'surveyor') hers
   where cq.character_id = c.id and cq.quest_id = hers.id and hers.new_id <> hers.id
     and not exists (select 1 from public.character_quests x where x.character_id = c.id and x.quest_id = hers.new_id);$b$);

-- ------------------------------------------------------------------------------------------------
-- 2. Experience past the highest level
-- ------------------------------------------------------------------------------------------------

alter table public.characters add column if not exists xp_over bigint not null default 0;
select pg_temp.patch('public.give_xp_v0206(uuid,integer)'::regprocedure, 'past int', $a$gained int := 0;$a$, $b$gained int := 0; past int := 0;$b$);
select pg_temp.patch('public.give_xp_v0206(uuid,integer)'::regprocedure, 'xp_over',
$a$  if c.level >= public.max_level() then c.xp := least(c.xp, public.xp_to_next(public.max_level())); end if;
  update public.characters
     set xp = c.xp, level = c.level,$a$,
$b$  if c.level >= public.max_level() then past := greatest(0, c.xp - public.xp_to_next(public.max_level())); c.xp := c.xp - past; end if;   /* v0338 */
  update public.characters
     set xp = c.xp, xp_over = xp_over + past, level = c.level,$b$);

-- Where a hero stood when they came on a day: the level, and the experience in it (past the highest level all of it).
alter table public.hero_days add column if not exists xp bigint;
select pg_temp.patch('public.hero_visit(uuid)'::regprocedure, 'xp_over',
$a$  insert into public.hero_days (day, character_id, level)
    select (now() at time zone 'utc')::date, c.id, c.level from$a$,
$b$  insert into public.hero_days (day, character_id, level, xp)
    select (now() at time zone 'utc')::date, c.id, c.level, c.xp + c.xp_over from$b$);
-- Whoever was here today already counts from now on.
update public.hero_days d set level = c.level, xp = c.xp + c.xp_over from public.characters c
 where c.id = d.character_id and d.day = (now() at time zone 'utc')::date and d.xp is null;

-- ------------------------------------------------------------------------------------------------
-- 3. The Hall of Names
-- ------------------------------------------------------------------------------------------------

create table if not exists public.ladders (
  kind text primary key,
  at timestamptz not null default '-infinity',      -- when the list was worked out
  week date not null                                -- the Monday of the week it was worked out in
);
create table if not exists public.ladder_places (
  kind text not null references public.ladders(kind) on delete cascade,
  who uuid not null,                                -- the hero or the guild: the same id as in one of the next two
  place int not null,
  character_id uuid references public.characters(id) on delete cascade,
  guild_id uuid references public.guilds(id) on delete cascade,
  v numeric not null,                               -- week: wins; level: the level; duels: rating; guilds: Glory
  x bigint,                                         -- level: experience in it; duels: won; guilds: members
  y bigint,                                         -- duels: lost; guilds: lands
  primary key (kind, who),
  constraint ladder_places_one check (num_nonnulls(character_id, guild_id) = 1 and who = coalesce(character_id, guild_id))
);
create index if not exists ladder_places_order on public.ladder_places (kind, place);
create index if not exists ladder_places_hero on public.ladder_places (character_id) where character_id is not null;
create index if not exists ladder_places_guild on public.ladder_places (guild_id) where guild_id is not null;
-- The three first of a week that is over.
create table if not exists public.ladder_firsts (
  week date not null,
  place int not null check (place between 1 and 3),
  character_id uuid not null references public.characters(id) on delete cascade,
  wins int not null,
  primary key (week, place)
);
create index if not exists ladder_firsts_hero on public.ladder_firsts (character_id);
alter table public.ladders enable row level security;
alter table public.ladder_places enable row level security;
alter table public.ladder_firsts enable row level security;

create or replace function public.ladder_week() returns date language plpgsql stable set search_path to 'public' as $$
begin
  return date_trunc('week', now() at time zone 'utc')::date;
end $$;

-- What these heroes won in a week, in wins at their own level: every bit of experience counts by the level at which it was won (a win over a
-- monster of the hero's level gives 12 for each level, and 6). From their first visit in that week to now, or to their first visit after it.
-- Test heroes and banned ones are left out.
create or replace function public.ladder_week_wins(p_week date, p_heroes uuid[]) returns table (hero uuid, wins double precision)
language plpgsql stable set search_path to 'public' as $$
#variable_conflict use_column
declare below float8[];   -- how many wins it takes to come to each level
begin
  select array_agg(s.b order by s.l) into below
    from (select l.g as l, coalesce(sum(public.xp_to_next(l.g)::float8 / (l.g * 12 + 6)) over (order by l.g rows between unbounded preceding and 1 preceding), 0) as b from generate_series(1, public.max_level()) l(g)) s;
  return query
  select c.id, (below[coalesce(z.level, c.level)] + coalesce(z.xp, c.xp + c.xp_over)::float8 / (coalesce(z.level, c.level) * 12 + 6)) - (below[f.level] + f.xp::float8 / (f.level * 12 + 6))
    from public.characters c
    cross join lateral (select d.level, d.xp from public.hero_days d where d.character_id = c.id and d.day >= p_week and d.day < p_week + 7 and d.xp is not null order by d.day limit 1) f
    left join lateral (select d.level, d.xp from public.hero_days d where d.character_id = c.id and d.day >= p_week + 7 and d.xp is not null order by d.day limit 1) z on true
   where c.id = any(p_heroes) and (c.banned_until is null or c.banned_until <= now()) and not exists (select 1 from public.lab_bots t where t.character_id = c.id);
end $$;

-- A new week: the three first of the last one are written down, and its list ends. (Every minute from tick_parts(), and before anybody sees a list.)
create or replace function public.ladder_week_turn() returns boolean language plpgsql security definer set search_path to 'public' as $$
declare w date := public.ladder_week(); old date;
begin
  if not exists (select 1 from public.ladders where kind = 'week' and week < w) then return false; end if;
  select l.week into old from public.ladders l where l.kind = 'week' and l.week < w for update skip locked;
  if old is null then return false; end if;
  insert into public.ladder_firsts (week, place, character_id, wins)
  select old, row_number() over (order by r.wins desc, r.hero), r.hero, floor(r.wins + 0.000001)
    from (select x.hero, x.wins from public.ladder_week_wins(old, array(select id from public.characters)) x
           where x.wins >= 0.999999 order by x.wins desc, x.hero limit 3) r
  on conflict do nothing;
  delete from public.ladder_places where kind = 'week';
  update public.ladders set week = w, at = '-infinity' where kind = 'week';
  return true;
end $$;

-- A list as it would be now: who, what the ladder counts, and two numbers beside it (see ladder_places).
create or replace function public.ladder_rank(p_kind text) returns table (who uuid, place int, v numeric, x bigint, y bigint)
language plpgsql stable set search_path to 'public' as $$
#variable_conflict use_column
begin
  if p_kind = 'week' then
    return query select r.hero, row_number() over (order by r.wins desc, r.hero)::int, floor(r.wins + 0.000001)::numeric, null::bigint, null::bigint
      from public.ladder_week_wins(public.ladder_week(), array(select id from public.characters)) r where r.wins >= 0.999999;
  elsif p_kind = 'level' then
    return query select c.id, row_number() over (order by c.level desc, c.xp + c.xp_over desc, c.created_at, c.id)::int, c.level::numeric, c.xp + c.xp_over, null::bigint
      from public.characters c
     where (c.banned_until is null or c.banned_until <= now()) and not exists (select 1 from public.lab_bots t where t.character_id = c.id);
  elsif p_kind = 'duels' then   -- whoever has fought one that counts: one against one, live, to its end
    return query select c.id, row_number() over (order by c.pvp_rating desc, c.pvp_wins desc, c.created_at, c.id)::int, c.pvp_rating::numeric, c.pvp_wins::bigint, c.pvp_losses::bigint
      from public.characters c
     where c.id = any (array(select distinct u from public.pvp_fights p cross join unnest(p.side_a || p.side_b) u where p.live and p.status = 'done' and p.kind = '1v1'))
       and (c.banned_until is null or c.banned_until <= now()) and not exists (select 1 from public.lab_bots t where t.character_id = c.id);
  elsif p_kind = 'guilds' then
    return query select g.id, row_number() over (order by g.glory desc, g.name)::int, round(g.glory, 1),
           (select count(*) from public.guild_members m where m.guild_id = g.id), (select count(*) from public.regions r where r.owner_kind = 'guild' and r.owner_ref = g.id::text)
      from public.guilds g
     where (g.glory > 0 or g.wars_won + g.wars_lost + g.sieges_won + g.sieges_held > 0)
       and exists (select 1 from public.guild_members m where m.guild_id = g.id and not exists (select 1 from public.lab_bots t where t.character_id = m.character_id));
  end if;
end $$;

-- Works a list out anew when it is older than ten minutes, and writes only the lines that changed. One request does it; whoever asks
-- meanwhile reads the list as it stands.
create or replace function public.ladder_fill(p_kind text) returns void language plpgsql security definer set search_path to 'public' as $$
begin
  perform 1 from public.ladders where kind = p_kind and at < now() - interval '10 minutes' for update skip locked;
  if not found then return; end if;
  with r as materialized (select * from public.ladder_rank(p_kind)),
       gone as (delete from public.ladder_places p where p.kind = p_kind and not exists (select 1 from r where r.who = p.who))
  insert into public.ladder_places as p (kind, who, place, character_id, guild_id, v, x, y)
  select p_kind, r.who, r.place, case when p_kind <> 'guilds' then r.who end, case when p_kind = 'guilds' then r.who end, r.v, r.x, r.y from r
  on conflict (kind, who) do update set place = excluded.place, v = excluded.v, x = excluded.x, y = excluded.y
    where (p.place, p.v, p.x, p.y) is distinct from (excluded.place, excluded.v, excluded.x, excluded.y);
  update public.ladders set at = now(), week = public.ladder_week() where kind = p_kind;
end $$;

-- A ladder of the Hall of Names, as the game shows it: the first fifty, and the caller's own line whatever their place. The names are read
-- when somebody looks, so a new name shows at once, and whoever left is gone from the list. By level the second number is how far the hero is
-- through the level, in percent; past the last level it goes on over a hundred.
create or replace function public.ladder(p_kind text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_character(); l public.ladders; g public.guilds; o jsonb; mine int; rows_ jsonb; me jsonb;
begin
  if c.id is null then return null; end if;
  if p_kind = 'week' then perform public.ladder_week_turn(); end if;
  perform public.ladder_fill(p_kind);
  select * into l from public.ladders where kind = p_kind;
  if l.kind is null then return null; end if;
  if p_kind = 'guilds' then
    select x.* into g from public.guilds x join public.guild_members m on m.guild_id = x.id where m.character_id = c.id;
    select jsonb_agg(jsonb_build_object('guild_name', q.name, 'tag', q.tag, 'color', q.color, 'side', q.side, 'v', q.v, 'stars', public.guild_stars(q.v), 'x', q.x, 'y', q.y) order by q.place) into rows_
      from (select p.place, x.name, x.tag, x.color, x.side, p.v, p.x, p.y from public.ladder_places p join public.guilds x on x.id = p.guild_id where p.kind = p_kind order by p.place limit 50) q;
    select p.place into mine from public.ladder_places p where p.kind = p_kind and p.who = g.id;
    if g.id is not null then
      me := jsonb_build_object('guild_name', g.name, 'tag', g.tag, 'color', g.color, 'side', g.side, 'v', round(g.glory, 1), 'stars', public.guild_stars(g.glory),
        'x', (select count(*) from public.guild_members m where m.guild_id = g.id), 'y', (select count(*) from public.regions r where r.owner_kind = 'guild' and r.owner_ref = g.id::text));
    end if;
  else
    select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('hero_name', q.name, 'class', q.class, 'level', q.level, 'side', q.side, 'v', q.v,
        'x', case when p_kind = 'level' then floor(100.0 * q.x / public.xp_to_next(q.v::int)) else q.x end, 'y', q.y)) order by q.place) into rows_
      from (select p.place, x.name, x.class, x.level, x.side, p.v, p.x, p.y from public.ladder_places p join public.characters x on x.id = p.character_id where p.kind = p_kind order by p.place limit 50) q;
    select p.place into mine from public.ladder_places p where p.kind = p_kind and p.who = c.id;
    me := jsonb_strip_nulls(jsonb_build_object('hero_name', c.name, 'class', c.class, 'level', c.level, 'side', c.side,
      'v', case p_kind when 'week' then (select floor(w.wins + 0.000001) from public.ladder_week_wins(public.ladder_week(), array[c.id]) w) when 'level' then c.level else c.pvp_rating end,
      'x', case p_kind when 'level' then floor(100.0 * (c.xp + c.xp_over) / public.xp_to_next(c.level)) when 'duels' then c.pvp_wins end, 'y', case when p_kind = 'duels' then c.pvp_losses end));
  end if;
  -- the place among those who are still here
  if mine is not null then me := me || jsonb_build_object('place', (select count(*) from public.ladder_places p where p.kind = p_kind and p.place <= mine)); end if;
  o := jsonb_build_object('kind', p_kind, 'at', nullif(l.at, '-infinity'), 'n', (select count(*) from public.ladder_places p where p.kind = p_kind), 'rows', coalesce(rows_, '[]'), 'me', me);
  if p_kind = 'week' then
    o := o || jsonb_build_object('ends_at', (l.week + 7)::timestamp at time zone 'utc',
      'last', (select coalesce(jsonb_agg(jsonb_build_object('hero_name', x.name, 'class', x.class, 'level', x.level, 'v', f.wins) order by f.place), '[]') from public.ladder_firsts f join public.characters x on x.id = f.character_id where f.week = l.week - 7));
  end if;
  return o;
end $$;
revoke all on function public.ladder(text), public.ladder_fill(text), public.ladder_rank(text), public.ladder_week(), public.ladder_week_turn(), public.ladder_week_wins(date, uuid[]) from public, anon, authenticated;
grant execute on function public.ladder(text) to authenticated;
insert into public.play_rules (fn, kind) values ('ladder', 'read') on conflict (fn) do update set kind = excluded.kind;

insert into public.ladders (kind, week) select k, public.ladder_week() from unnest(array['week', 'level', 'duels', 'guilds']) k on conflict (kind) do nothing;
select public.ladder_fill(k) from unnest(array['week', 'level', 'duels', 'guilds']) k;

select pg_temp.patch('public.tick_parts()'::regprocedure, 'ladder_week_turn',
$a$['sweep', 'select public.minute_sweep()']$a$,
$b$['ladders', 'select public.ladder_week_turn()'], ['sweep', 'select public.minute_sweep()']$b$);
select pg_temp.patch('public.export_tables()'::regprocedure, 'ladder_places',
$a$array[['items', 'inventory', 'character_id'],$a$,
$b$array[['items', 'inventory', 'character_id'], ['story_end', 'story_ends', 'character_id'], ['ladders', 'ladder_places', 'character_id'], ['ladder_firsts', 'ladder_firsts', 'character_id'],$b$);

-- ---- Ukrainian (written by npm run l10n -- 0338) ----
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

-- Interface, patch notes and journal lines (24)
with t(k, uk, src) as (values
  ('Perpetua Thwaite', 'Перпетуа Твейт', 'Perpetua Thwaite'),
  ('Surveyor of the Accord', 'Землемірка Угоди', 'Surveyor of the Accord'),
  ('Has measured thorns for eleven years, for every crown that pays and for two that do not.', 'Одинадцять років міряє терни для кожної корони, яка платить, і для двох, які не платять.', 'Has measured thorns for eleven years, for every crown that pays and for two that do not.'),
  ('You hand this one in from where you stand: {0} gets a letter.', 'Це завдання можна здати просто звідси: лист отримає {0}.', 'You hand this one in from where you stand: {0} gets a letter.'),
  ('Done. You hand this one in from where you stand: {0} gets a letter.', 'Виконано. Це завдання можна здати просто звідси: лист отримає {0}.', 'Done. You hand this one in from where you stand: {0} gets a letter.'),
  ('Strike the Briar King {0} times', 'Вдар Тернового короля {0} разів', 'Strike the Briar King {0} times'),
  ('Every strike counts, from wherever you are. Between two of them you catch your breath for half a minute.', 'Рахується кожен удар, хоч би де ти був. Між двома ударами треба пів хвилини перевести подих.', 'Every strike counts, from wherever you are. Between two of them you catch your breath for half a minute.'),
  ('A white place', 'Біле місце', 'A white place'),
  ('Her answer comes with the next post. "Ten times, you write, and he still has not finished his sentence. Nor have I. I have rolled up the map. There is one white place left on it, about the size of a hand, and I am leaving it white. Somebody must have something to come back for." Under it, in smaller ink: "A thorn has come up between the stones of my doorstep. I step over it."', 'Її відповідь приходить наступною поштою. «Пишеш, десять разів, а він так і не договорив свого речення. Я свого теж. Мапу я згорнула. На ній лишилося одне біле місце, завбільшки з долоню, і я лишаю його білим. Треба ж комусь мати по що вертатися». А нижче, дрібнішим чорнилом: «Між каменями мого порога зійшов терен. Я його переступаю».', 'Her answer comes with the next post. "Ten times, you write, and he still has not finished his sentence. Nor have I. I have rolled up the map. There is one white place left on it, about the size of a hand, and I am leaving it white. Somebody must have something to come back for." Under it, in smaller ink: "A thorn has come up between the stones of my doorstep. I step over it."'),
  ('<strong>The Unfinished.</strong> From level 31 the story goes on with Perpetua Thwaite, surveyor of the Accord. Her table stands in every capital and in every city where the envoys keep a hall. Fifteen quests, each after the one before, lead over Varrow Landing, Dustwater and Last Wharf to the Briar King at level 70. The fare for the next ship comes with the pay, and you hand every one of them in wherever you stand.', '<strong>Недороблене.</strong> Від 31 рівня історію продовжує Перпетуа Твейт, землемірка Угоди. Її стіл стоїть у кожній столиці та в кожному місті, де є Зала посланців. П’ятнадцять завдань, одне за одним, ведуть через Варровську Пристань, Пилову Воду й Останню Пристань до Тернового короля на 70 рівні. Гроші на наступний корабель ідуть разом із платнею, а здати кожне завдання можна просто звідти, де ти стоїш.', '<strong>The Unfinished.</strong> From level 31 the story goes on with Perpetua Thwaite, surveyor of the Accord. Her table stands in every capital and in every city where the envoys keep a hall. Fifteen quests, each after the one before, lead over Varrow Landing, Dustwater and Last Wharf to the Briar King at level 70. The fare for the next ship comes with the pay, and you hand every one of them in wherever you stand.'),
  ('The Hall of Names', 'Зала імен', 'The Hall of Names'),
  ('🏆 Hall of Names: who leads this week', '🏆 Зала імен: хто перший цього тижня', '🏆 Hall of Names: who leads this week'),
  ('This week', 'Цей тиждень', 'This week'),
  ('Duels', 'Дуелі', 'Duels'),
  ('The fifty first of every ladder, and your own line at the foot whatever its place. The lists are worked out anew every ten minutes. Tap a hero to see what they wear.', 'Перші п’ятдесят у кожному рейтингу, а внизу завжди твій рядок, хоч би яке в тебе місце. Списки оновлюються кожні десять хвилин. Торкнися героя, щоб побачити його спорядження.', 'The fifty first of every ladder, and your own line at the foot whatever its place. The lists are worked out anew every ten minutes. Tap a hero to see what they wear.'),
  ('Experience won since Monday, counted in wins at your own level: nobody is too small for this list.', 'Досвід, здобутий від понеділка, у перемогах на твоєму рівні: для цього списку ніхто не замалий.', 'Experience won since Monday, counted in wins at your own level: nobody is too small for this list.'),
  ('By level, then by the way through it. Past the last level experience goes on counting, for this list and for nothing else.', 'За рівнем, а далі за тим, скільки рівня вже пройдено. Після останнього рівня досвід лічиться й далі, але тільки для цього списку.', 'By level, then by the way through it. Past the last level experience goes on counting, for this list and for nothing else.'),
  ('Nobody has won a fight this week. The first line is yours.', 'Цього тижня ще ніхто не переміг у бою. Перший рядок чекає на тебе.', 'Nobody has won a fight this week. The first line is yours.'),
  ('You are in no guild yet, so there is no line of yours.', 'Ти ще не в гільдії, тож твого рядка тут немає.', 'You are in no guild yet, so there is no line of yours.'),
  ('Last week:', 'Минулого тижня:', 'Last week:'),
  ('As of {0}.', 'Станом на {0}.', 'As of {0}.'),
  ('· {0} won, {1} lost', '· перемог: {0}, поразок: {1}', '· {0} won, {1} lost'),
  ('This week ends in {0}.', 'До кінця тижня: {0}.', 'This week ends in {0}.'),
  ('<strong>🏆 Duel ladder</strong> (link in Here now) opens the Hall of Names: the first fifty by rating with their wins and losses, and beside it the ladders of this week, of level and of the guilds. Your own line always stands at the foot.', '<strong>🏆 Рейтинг дуелей</strong> (посилання у «Зараз тут») відкриває Залу імен: перші п’ятдесят за рейтингом із їхніми перемогами й поразками, а поруч рейтинги цього тижня, рівнів і гільдій. Твій рядок завжди внизу.', '<strong>🏆 Duel ladder</strong> (link in Here now) opens the Hall of Names: the first fifty by rating with their wins and losses, and beside it the ladders of this week, of level and of the guilds. Your own line always stands at the foot.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0338 migration'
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

-- Game content (40)
with t(k, uk, src) as (values
  ('Surveyor''s table', 'Стіл землемірки', 'Surveyor''s table'),
  ('Perpetua Thwaite, surveyor of the Accord, and a map with more white on it than ink.', 'Перпетуа Твейт, землемірка Угоди, і мапа, на якій білого більше, ніж чорнила.', 'Perpetua Thwaite, surveyor of the Accord, and a map with more white on it than ink.'),
  ('The Surveyor''s Lamp', 'Лампа землемірки', 'The Surveyor''s Lamp'),
  ('It has been one floor deeper than she has. She would like to know what it saw, and she will never ask.', 'Вона була на ярус глибше, ніж її господиня. Та хотіла б знати, що лампа бачила, і ніколи не спитає.', 'It has been one floor deeper than she has. She would like to know what it saw, and she will never ask.'),
  ('Stub of the Last Candle', 'Недогарок останньої свічки', 'Stub of the Last Candle'),
  ('It burned through forty years of one midnight. There is exactly one morning left in it.', 'Він горів сорок років однієї й тієї ж півночі. Лишилося в ньому рівно на один ранок.', 'It burned through forty years of one midnight. There is exactly one morning left in it.'),
  ('Coin Without a Face', 'Монета без лиця', 'Coin Without a Face'),
  ('Struck for an emperor who was not there. Which side is heads has to be agreed on first.', 'Карбована для імператора, якого вже не було. Де в неї орел, а де решка, треба домовитися наперед.', 'Struck for an emperor who was not there. Which side is heads has to be agreed on first.'),
  ('The Mourner''s Gloves', 'Рукавички плакальниці', 'The Mourner''s Gloves'),
  ('The first who ran left them on the stair. They are still warm. That is not on the map.', 'Їх лишила на сходах та, що втекла першою. Вони досі теплі. На мапі цього немає.', 'The first who ran left them on the stair. They are still warm. That is not on the map.'),
  ('A map of what is missing', 'Мапа того, чого бракує', 'A map of what is missing'),
  ('"An old woman on your isle writes to me that thorns grow where something was left unfinished. I have measured them for eleven years, and I cannot prove her wrong. Nor right." Perpetua Thwaite, surveyor of the Accord, hands you one end of her chain. Win 10 fights in the land she has marked, so that somebody can measure it and come back.', '«Стара жінка з твого острова пише мені, що терни ростуть там, де щось лишилося недоробленим. Я міряю їх одинадцять років і не можу довести, що вона помиляється. І що має рацію, теж не можу». Перпетуа Твейт, землемірка Угоди, подає тобі кінець мірного ланцюга. Виграй 10 боїв у краю, який вона позначила, щоб хтось міг поміряти його й повернутися.', '"An old woman on your isle writes to me that thorns grow where something was left unfinished. I have measured them for eleven years, and I cannot prove her wrong. Nor right." Perpetua Thwaite, surveyor of the Accord, hands you one end of her chain. Win 10 fights in the land she has marked, so that somebody can measure it and come back.'),
  ('Still at their post', 'Досі на посту', 'Still at their post'),
  ('"Every land on my sheet has one who was told to hold it until somebody came back. Nobody came back. They are still holding." She draws a very small cross. "Go and tell them it is over. They will take it badly." Beat the ruler of the land you have measured.', '«У кожному краю на моєму аркуші є хтось, кому звеліли тримати його, доки хтось не повернеться. Ніхто не повернувся. Вони досі тримають». Вона ставить зовсім маленький хрестик. «Піди й скажи, що все скінчено. Сприймуть це погано». Здолай володаря поміряного краю.', '"Every land on my sheet has one who was told to hold it until somebody came back. Nobody came back. They are still holding." She draws a very small cross. "Go and tell them it is over. They will take it badly." Beat the ruler of the land you have measured.'),
  ('A door nobody closed', 'Двері, яких ніхто не зачинив', 'A door nobody closed'),
  ('"The last people who went down there meant to be back for supper. That was the night of the Thornfall." She does not look up from her sheet. "The door is still open, and something has taken to guarding it." Beat the guardian of the first floor.', '«Останні, хто спустився туди, мали вернутися до вечері. То була ніч Терноспаду». Вона не підводить очей від аркуша. «Двері й досі відчинені, і щось узялося їх стерегти». Здолай сторожа першого ярусу.', '"The last people who went down there meant to be back for supper. That was the night of the Thornfall." She does not look up from her sheet. "The door is still open, and something has taken to guarding it." Beat the guardian of the first floor.'),
  ('One floor further down', 'Ще на ярус нижче', 'One floor further down'),
  ('"You closed the door. Good. Now they come up through the floor." She pushes her lamp over to you. "Somebody always stops one floor too early. That is the whole of my science." Beat the guardian of the second floor. The fare to Varrow Landing lies under the lamp: she will be there before you.', '«Двері зачинено. Добре. Тепер вони лізуть крізь підлогу». Вона підсуває тобі свою лампу. «Хтось завжди спиняється на ярус раніше, ніж треба. Оце й уся моя наука». Здолай сторожа другого ярусу. Гроші на корабель до Варровської Пристані лежать під лампою: вона буде там раніше за тебе.', '"You closed the door. Good. Now they come up through the floor." She pushes her lamp over to you. "Somebody always stops one floor too early. That is the whole of my science." Beat the guardian of the second floor. The fare to Varrow Landing lies under the lamp: she will be there before you.'),
  ('A coast without a king', 'Берег без короля', 'A coast without a king'),
  ('"No crown ever finished taking this shore, so nobody ever finished leaving it." On her table lies the coast behind Varrow Landing now, with a stone on every corner against its wind. Win 10 fights on the Ember Reefs, where the corsairs careen their ships. She would like to land a boat there. Once would do.', '«Жодна корона так і не добрала цей берег до кінця, тож ніхто з нього до кінця й не пішов». Тепер на її столі лежить берег за Варровською Пристанню, і на кожному розі камінь від тамтешнього вітру. Виграй 10 боїв на Жарових Рифах, де корсари кренгують свої кораблі. Вона хотіла б пристати там човном. Одного разу вистачить.', '"No crown ever finished taking this shore, so nobody ever finished leaving it." On her table lies the coast behind Varrow Landing now, with a stone on every corner against its wind. Win 10 fights on the Ember Reefs, where the corsairs careen their ships. She would like to land a boat there. Once would do.'),
  ('Admiral of nobody', 'Нічий адмірал', 'Admiral of nobody'),
  ('"He had a fleet, a flag and an order to sail home. The country that gave the order was gone before the tide turned. He has been at sea ever since, and he sends everybody the bill." Beat Admiral Hadrix of No Nation, and strike his flag. Bring it, if it comes off.', '«У нього був флот, прапор і наказ іти додому. Країни, що дала наказ, не стало раніше, ніж обернувся приплив. Відтоді він у морі й усім надсилає рахунок». Здолай Адмірала Гадрікса без Батьківщини і спусти його прапор. Принеси, якщо відчепиться.', '"He had a fleet, a flag and an order to sail home. The country that gave the order was gone before the tide turned. He has been at sea ever since, and he sends everybody the bill." Beat Admiral Hadrix of No Nation, and strike his flag. Bring it, if it comes off.'),
  ('The half that is the tide''s', 'Половина, що належить припливу', 'The half that is the tide''s'),
  ('"Half of Saltmaw belongs to the tide, and the other half to what the tide brought in. My best rod went in with it, with twenty years of notches on it." Beat the Wreck Hoarder on the third floor of the Saltmaw Caves. If you see a rod with brass ends, it is hers.', '«Половина Солоної Пащі належить припливу, а друга половина тому, що приплив приніс. Туди ж пішла моя найкраща мірна рейка, а на ній двадцять років зарубок». Здолай Скупника Уламків на третьому ярусі Печер Солоної Пащі. Побачиш рейку з латунними кінцями, то це її.', '"Half of Saltmaw belongs to the tide, and the other half to what the tide brought in. My best rod went in with it, with twenty years of notches on it." Beat the Wreck Hoarder on the third floor of the Saltmaw Caves. If you see a rod with brass ends, it is hers.'),
  ('The last vigil', 'Останнє чування', 'The last vigil'),
  ('"They swore to watch over their dead until dawn. The thorns came at midnight, and by their own count it is midnight still." Beat the Lych Warden at the gate of the Vaults of the Last Vigil. Then say aloud that it is morning; somebody ought to. The fare to Dustwater is in the envelope.', '«Вони присяглися стерегти своїх мертвих до світанку. Терни прийшли опівночі, і за їхнім ліком досі північ». Здолай Наглядача Мерцевих Воріт при вході до Склепінь Останнього Чування. А тоді скажи вголос, що вже ранок: хтось мусить. Гроші на корабель до Пилової Води в конверті.', '"They swore to watch over their dead until dawn. The thorns came at midnight, and by their own count it is midnight still." Beat the Lych Warden at the gate of the Vaults of the Last Vigil. Then say aloud that it is morning; somebody ought to. The fare to Dustwater is in the envelope.'),
  ('Wells that remember', 'Криниці, що пам’ятають', 'Wells that remember'),
  ('"Harun''s people dug eleven wells and stopped at the twelfth, because the twelfth one answered. He has told nobody what it said." There is sand in her hair and in her ink. Beat Harun Wellkeeper: he has never told anything to anybody who had not.', '«Люди Гаруна викопали одинадцять криниць і спинилися на дванадцятій, бо дванадцята відповіла. Що саме, він нікому не сказав». У неї пісок у волоссі й у чорнилі. Здолай Гаруна Хранителя Криниці: хто його не здолав, тому він ще ніколи нічого не розповідав.', '"Harun''s people dug eleven wells and stopped at the twelfth, because the twelfth one answered. He has told nobody what it said." There is sand in her hair and in her ink. Beat Harun Wellkeeper: he has never told anything to anybody who had not.'),
  ('Somebody lit these on purpose', 'Хтось запалив це навмисно', 'Somebody lit these on purpose'),
  ('"Those fires were lit for one casting. The bell was poured, nobody came to ring it, and so nobody ever told the fires to stop." Beat the Master Caster on the third floor of the Emberwright''s Descent. She would like one thing on this map to be finished, and she has decided on the bell.', '«Ті вогні розпалили заради одного дзвону. Дзвін відлили, дзвонити в нього ніхто не прийшов, тож і вогням ніхто не сказав, що вже досить». Здолай Майстра-ливаря на третьому ярусі Спуску Жаротворця. Їй хочеться, щоб на цій мапі бодай щось було доведено до кінця, і вона вибрала дзвін.', '"Those fires were lit for one casting. The bell was poured, nobody came to ring it, and so nobody ever told the fires to stop." Beat the Master Caster on the third floor of the Emberwright''s Descent. She would like one thing on this map to be finished, and she has decided on the bell.'),
  ('Coins for a dead man', 'Монети для мерця', 'Coins for a dead man'),
  ('"The Empire went on striking coins for eleven days after it had no emperor to put on them. Where the face belongs, they are blank. I should like one for my sheet." Beat the Gate Sentinel of the Lost Mint. The fare to Last Wharf she pays in coins that do have a face.', '«Імперія ще одинадцять днів карбувала монети, коли вже не мала імператора, щоб його на них бити. Де має бути лице, там порожньо. Одну таку я хотіла б до свого аркуша». Здолай Вартового Брами в Загубленому Монетному Дворі. Дорогу до Останньої Пристані вона оплачує монетами, на яких лице є.', '"The Empire went on striking coins for eleven days after it had no emperor to put on them. Where the face belongs, they are blank. I should like one for my sheet." Beat the Gate Sentinel of the Lost Mint. The fare to Last Wharf she pays in coins that do have a face.'),
  ('Where the paper ends', 'Там, де кінчається папір', 'Where the paper ends'),
  ('"Everybody knows where the thorns came out. I should like to know where they went in." In Last Wharf she keeps her back to the wall and the shutters closed. Win 10 fights in the Elder Briar Wastes, and count your steps. Beyond them she has no more paper, only an opinion.', '«Де терни вийшли, знають усі. Я хотіла б знати, де вони ввійшли». В Останній Пристані вона сидить спиною до стіни й не відчиняє віконниць. Виграй 10 боїв у Предковічних Колючих Пустках і лічи кроки. Далі паперу в неї немає, є лише своя думка.', '"Everybody knows where the thorns came out. I should like to know where they went in." In Last Wharf she keeps her back to the wall and the shutters closed. Win 10 fights in the Elder Briar Wastes, and count your steps. Beyond them she has no more paper, only an opinion.'),
  ('The bloom', 'Цвіт', 'The bloom'),
  ('"Those gardens were planted by somebody who meant to come back and weed. What came up has a name by now, and it thinks with every root at once." Beat Hesper the Bloom. "Cut it where it flowers," Perpetua says. "That is the part that wants something."', '«Ті сади посадив хтось, хто збирався вернутися й прополоти. Те, що зійшло, вже має ім’я і думає всім корінням одразу». Ім’я: Геспер Цвіт. Здолай його. «Ріж там, де воно цвіте», каже Перпетуа. «Саме та частина чогось хоче».', '"Those gardens were planted by somebody who meant to come back and weed. What came up has a name by now, and it thinks with every root at once." Beat Hesper the Bloom. "Cut it where it flowers," Perpetua says. "That is the part that wants something."'),
  ('Cold hands', 'Холодні руки', 'Cold hands'),
  ('"Somebody lies down there with both hands stretched out. The mourners ran before they could be folded. I made the drawing. I have not slept well since." Beat the Lych Warden at the gate of the Barrow of Cold Hands, so that somebody may go down and fold them.', '«Там унизу хтось лежить, простягши обидві руки. Плакальники втекли раніше, ніж їх устигли скласти. Рисунок робила я. Відтоді погано сплю». Здолай Наглядача Мерцевих Воріт при вході до Кургану Холодних Рук, щоб хтось міг спуститися й скласти їх.', '"Somebody lies down there with both hands stretched out. The mourners ran before they could be folded. I made the drawing. I have not slept well since." Beat the Lych Warden at the gate of the Barrow of Cold Hands, so that somebody may go down and fold them.'),
  ('What Aldric Vane did not finish', 'Чого не доказав Олдрік Вейн', 'What Aldric Vane did not finish'),
  ('"All my lines run through one man. He rode into the briars to make a bargain, and he came out wearing it. Nobody has ever heard the end of his sentence." Perpetua Thwaite rolls up the map and gives it to you. "I am sixty-one. Go and interrupt him." Strike the Briar King 10 times.', '«Усі мої лінії проходять крізь одного чоловіка. Він поїхав у терни укладати угоду, а вийшов, уже вбраний у неї. Кінця його речення ще ніхто не чув». Перпетуа Твейт згортає мапу й віддає її тобі. «Мені шістдесят один. Піди й перебий його на слові». Вдар Тернового короля 10 разів.', '"All my lines run through one man. He rode into the briars to make a bargain, and he came out wearing it. Nobody has ever heard the end of his sentence." Perpetua Thwaite rolls up the map and gives it to you. "I am sixty-one. Go and interrupt him." Strike the Briar King 10 times.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, pg_temp.names(l.code, t.uk), t.src, '0338 migration'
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
