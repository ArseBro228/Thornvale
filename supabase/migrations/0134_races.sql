-- v0.19.6: playable races (world overhaul, stage 1).
--
-- Six races, each worth about 5 attribute points plus one perk, paying back 2 to 3 points plus one
-- weakness. A race's numbers live in races.fx and reach the game through the hooks the stat sheet
-- already uses:
--   a_str .. a_res, hp_pct, dodge, def_pct, xp_pct, gold_pct, thorns  -> perk_bonus()
--   res_<type>, res_all, heal_pow                                     -> char_stats_calc()
--   bag                                                               -> bag_capacity()
--   mount_pct                                                         -> mount_bonus()
--   walk_pct in walk_terrains                                         -> walk_leg_secs()
--   pt_per10 (one free attribute point per 10 levels)                 -> give_xp() and choose_race()
-- Racial attributes are not stored on the hero, so stat resets never touch them.
-- New heroes and every existing hero pick their race once (choose_race); admins can change it.
-- All numbers are guesses for tuning. Re-runnable.

create table if not exists public.races (
  id        text primary key,
  name      text not null,
  blurb     text not null,          -- one line: who they are
  lore      text not null,          -- a short paragraph for the picker and the guide
  bonus     text not null,          -- the bonuses, as players read them
  drawback  text not null,          -- the drawbacks, as players read them
  home      text,                   -- where the race's lore places it (kingdoms come in a later stage)
  fx        jsonb not null default '{}'::jsonb,
  sort      int not null default 0
);
alter table public.races enable row level security;
drop policy if exists "content is public" on public.races;
create policy "content is public" on public.races for select using (true);
grant select on public.races to anon, authenticated;

insert into public.races (id, name, blurb, lore, bonus, drawback, home, fx, sort) values
('human', 'Human',
 'The most common people in every kingdom. Short lives, long ambitions.',
 'Humans descend from the heartland of the old Empire of Vael and live in every corner of the world. They have no gift of their own, so they learn faster than anyone and take whatever the road gives them.',
 '+5% XP. One free attribute point every 10 levels.',
 'No racial resistance. -3% to all damage resistances.',
 'Everywhere',
 '{"xp_pct": 0.05, "pt_per10": 1, "res_all": -0.03}', 1),
('sylvan', 'Sylvan',
 'Tall, long-lived grove folk of the west who speak to plants and, some say, to the Thorn.',
 'The Sylvan grew up with the living forests of the west and still sleep in them. They move through fen and fog like it was a road, and shrug off poison, but fire is the one thing their groves fear.',
 '+3 Dexterity, +2 Spirit. +10% poison resistance. Walk 10% faster in fen, fungal and fog lands.',
 '-2 Vitality. -10% fire resistance.',
 'The western groves',
 '{"a_dex": 3, "a_spi": 2, "res_poison": 0.10, "walk_pct": 0.10, "walk_terrains": ["fen", "fungal", "fog"], "a_vit": -2, "res_fire": -0.10}', 2),
('stonekin', 'Stonekin',
 'Broad, stubborn people of the deep halls under the volcanoes. Born in heat, buried in stone.',
 'Stonekin mine the ember-iron that burns the Thorn and wear more armor than anyone else would carry. They do not fear fire, and they do not trust horses, which do not trust them back.',
 '+3 Vitality, +2 Resolve. +10% fire resistance. +5% armor.',
 '-2 Agility. Mounts give 10% less speed.',
 'The volcanic south',
 '{"a_vit": 3, "a_res": 2, "res_fire": 0.10, "def_pct": 0.05, "a_agi": -2, "mount_pct": -0.10}', 3),
('hrim', 'Hrim',
 'Giant-blooded northerners, two heads taller than anyone else, who winter in the snow on purpose.',
 'The Hrim say their grandmothers were frost giants, and nobody has dared to argue. They hit harder and take more punishment than other folk, but storms find them first: lightning loves a tall target.',
 '+3 Strength, +2 Vitality. +10% frost resistance. +5% max HP.',
 '-3 Dexterity. -10% lightning resistance.',
 'The frozen north',
 '{"a_str": 3, "a_vit": 2, "res_frost": 0.10, "hp_pct": 0.05, "a_dex": -3, "res_lightning": -0.10}', 4),
('pell', 'Pell',
 'Small, quick wanderers with no homeland, who settled wherever nobody would chase them out.',
 'The Pell travel light, pack tight and are gone before the trouble starts. They are hard to hit and always seem to find a little more coin on the road, but a hard blow hurts them more than most.',
 '+3 Agility, +2 Dexterity. +3% dodge. +2 bag slots. +5% gold from monsters.',
 '-2 Strength. -5% max HP.',
 'The free city at the centre',
 '{"a_agi": 3, "a_dex": 2, "dodge": 0.03, "bag": 2, "gold_pct": 0.05, "a_str": -2, "hp_pct": -0.05}', 5),
('thornblood', 'Thornblood',
 'People born with thorn-marks on the skin, shunned in most kingdoms.',
 'When the Heartstone cracked, some families were touched by the Thorn and never fully let go of it. Their skin throws thorns back at whoever strikes them and their minds run sharp, but healing sits poorly on them and fire is their old enemy.',
 '+3 Intellect, +2 Spirit. Thornskin: 3% of melee damage taken is thrown back. +10% poison and shadow resistance.',
 'Healing power -10%. -10% fire resistance.',
 'The free city and the drowned coast',
 '{"a_int": 3, "a_spi": 2, "thorns": 0.03, "res_poison": 0.10, "res_shadow": 0.10, "heal_pow": -0.10, "res_fire": -0.10}', 6)
on conflict (id) do update set name = excluded.name, blurb = excluded.blurb, lore = excluded.lore, bonus = excluded.bonus,
  drawback = excluded.drawback, home = excluded.home, fx = excluded.fx, sort = excluded.sort;

alter table public.characters add column if not exists race text references public.races(id);
comment on column public.characters.race is 'v0.19.6: the hero''s race (null until chosen once with choose_race).';

-- A race number for a hero (0 for no race or no such number).
create or replace function public.race_fx(cid uuid, k text) returns numeric
language sql stable security definer set search_path = public as $$
  select coalesce((select case when jsonb_typeof(r.fx -> k) = 'number' then (r.fx ->> k)::numeric end
                     from public.characters c join public.races r on r.id = c.race where c.id = cid), 0)
$$;

-- ------------------------------------------------------------------ stat sheet hooks
do $$
begin
  if to_regprocedure('public.perk_bonus_v0195(uuid,text)') is null then
    alter function public.perk_bonus(uuid, text) rename to perk_bonus_v0195;
  end if;
end $$;

create or replace function public.perk_bonus(cid uuid, eff text) returns numeric
language sql stable security definer set search_path = public as $$
  select public.perk_bonus_v0195(cid, eff)
       + case when eff in ('a_str', 'a_agi', 'a_int', 'a_vit', 'a_dex', 'a_spi', 'a_res',
                           'hp_pct', 'dodge', 'def_pct', 'xp_pct', 'gold_pct', 'thorns')
              then public.race_fx(cid, eff) else 0 end
$$;

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- Racial resistances on top of gear, and racial healing power.
select pg_temp.patch('public.char_stats_calc(uuid)'::regprocedure,
$a$r := least(10, greatest(-10, coalesce((gres ->> t)::numeric, 0)));$a$,
$b$r := least(10, greatest(-10, coalesce((gres ->> t)::numeric, 0))) + public.race_fx(cid, 'res_' || t) + public.race_fx(cid, 'res_all');  /* v0196 race */$b$);
select pg_temp.patch('public.char_stats_calc(uuid)'::regprocedure,
$a$heal_pow := round(greatest(-0.5, public.soft_log(e_spi * 0.004 + g.heal_pow + coalesce((fx ->> 'heal_pow')::numeric, 0), 1.0)), 3);$a$,
$b$heal_pow := round(greatest(-0.5, public.soft_log(e_spi * 0.004 + g.heal_pow + coalesce((fx ->> 'heal_pow')::numeric, 0), 1.0) + public.race_fx(cid, 'heal_pow')), 3);  /* v0196 race */$b$);

-- Pell carry more.
select pg_temp.patch('public.bag_capacity(uuid)'::regprocedure,
$a$select 20 + (select s.str from public.char_stats(cid) s) / 5$a$,
$b$select 20 + public.race_fx(cid, 'bag')::int /* v0196 race */ + (select s.str from public.char_stats(cid) s) / 5$b$);

-- Stonekin get less out of a horse.
do $$
begin
  if to_regprocedure('public.mount_bonus_v0195(uuid)') is null then
    alter function public.mount_bonus(uuid) rename to mount_bonus_v0195;
  end if;
end $$;
create or replace function public.mount_bonus(cid uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select public.mount_bonus_v0195(cid) * greatest(0, 1 + public.race_fx(cid, 'mount_pct'))
$$;

-- Sylvan walk faster through their own kind of land.
create or replace function public.race_walk(cid uuid, p_zone text) returns numeric
language sql stable security definer set search_path = public as $$
  select coalesce((select (r.fx ->> 'walk_pct')::numeric
                     from public.characters c join public.races r on r.id = c.race
                     join public.zones z on z.id = p_zone join public.regions g on g.id = z.region
                    where c.id = cid and r.fx ? 'walk_pct' and r.fx -> 'walk_terrains' ? g.terrain), 0)
$$;
select pg_temp.patch('public.walk_leg_secs(uuid,text,text)'::regprocedure,
$a$* (1 - public.mount_speed(cid)))::int$a$,
$b$* (1 - public.mount_speed(cid)) * (1 - public.race_walk(cid, p_to)))::int$b$);

-- Humans: one more attribute point at levels 10, 20, 30 and 40.
select pg_temp.patch('public.give_xp(uuid,integer)'::regprocedure,
$a$set xp = c.xp, level = c.level, stat_points = stat_points + gained * 5
   where id = cid;$a$,
$b$set xp = c.xp, level = c.level,
         stat_points = stat_points + gained * 5
                       + public.race_fx(cid, 'pt_per10')::int * (c.level / 10 - (c.level - gained) / 10)   /* v0196 race */
   where id = cid;$b$);

-- ------------------------------------------------------------------ choosing
create or replace function public.choose_race(p_race text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; r public.races; pts int;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if c.race is not null then
    raise exception 'You have already chosen your race' using detail = public.err_ev('e_race_already_chosen', '[]'::jsonb);
  end if;
  select * into r from public.races where id = p_race;
  if r.id is null then raise exception 'Unknown race' using detail = public.err_ev('e_unknown_race', '[]'::jsonb); end if;
  -- Keep the hero's current HP share across the change of max HP.
  perform public.set_hp(c.id, public.current_hp(c.id));
  update public.characters set race = r.id where id = c.id;
  pts := public.race_fx(c.id, 'pt_per10')::int * (c.level / 10);
  if pts > 0 then update public.characters set stat_points = stat_points + pts where id = c.id; end if;
  update public.characters set hp = least(hp, (select max_hp from public.char_stats(c.id))) where id = c.id;
  if pts > 0 then
    perform public.write_log(c.id, 'info', format('You are of the %s. %s free attribute points for your levels so far.', r.name, pts));
  else
    perform public.write_log(c.id, 'info', format('You are of the %s.', r.name));
  end if;
end $$;

-- Admins can set (or clear) any hero's race.
create or replace function public.admin_set_race(p_char uuid, p_race text) returns void
language plpgsql security definer set search_path = public as $$
declare who text; c public.characters; pts int;
begin
  who := public.admin_check();
  c := public.admin_target(p_char);
  if p_race is not null and not exists (select 1 from public.races where id = p_race) then
    raise exception 'Unknown race' using detail = public.err_ev('e_unknown_race', '[]'::jsonb);
  end if;
  -- Humans' points per 10 levels move with the race.
  pts := public.race_fx(c.id, 'pt_per10')::int * (c.level / 10);
  update public.characters set race = p_race,
         stat_points = greatest(0, stat_points - pts
                       + coalesce((select (r.fx ->> 'pt_per10')::int from public.races r where r.id = p_race), 0) * (c.level / 10))
   where id = c.id;
  update public.characters set hp = least(hp, (select max_hp from public.char_stats(c.id))) where id = c.id;
  perform public.admin_note(who, c, 'race', format('race %s -> %s', coalesce(c.race, 'none'), coalesce(p_race, 'none')));
end $$;

revoke execute on function public.race_fx(uuid, text), public.race_walk(uuid, text), public.perk_bonus_v0195(uuid, text),
  public.mount_bonus_v0195(uuid) from public, anon, authenticated;
revoke execute on function public.choose_race(text), public.admin_set_race(uuid, text) from public, anon;
grant execute on function public.choose_race(text), public.admin_set_race(uuid, text) to authenticated;

-- ------------------------------------------------------------------ translations
select pg_temp.patch('public.admin_tr_content()'::regprocedure,
$a$      union all select 'NPCs & quests', name, 'Tavern companion' from public.mercenaries$a$,
$b$      union all select 'Hero & races', name, 'Race: ' || id from public.races
      union all select 'Hero & races', blurb, 'Race: ' || name from public.races
      union all select 'Hero & races', lore, 'Race lore: ' || name from public.races
      union all select 'Hero & races', bonus, 'Race bonus: ' || name from public.races
      union all select 'Hero & races', drawback, 'Race drawback: ' || name from public.races
      union all select 'Hero & races', home, 'Race home: ' || name from public.races
      union all select 'NPCs & quests', name, 'Tavern companion' from public.mercenaries$b$);
select pg_temp.patch('public.admin_tr_content()'::regprocedure,
$a$array['Items','Skills','Skill tree','Monsters','Places','NPCs & quests']$a$,
$b$array['Items','Skills','Skill tree','Hero & races','Monsters','Places','NPCs & quests']$b$);
