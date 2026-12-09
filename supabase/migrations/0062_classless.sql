-- v0.9.3: classless heroes.
-- * 15 classless skills (scope 'classless'): open only while you have no class.
-- * The hidden Path of the Wanderer: at level 25 a hero who never joined a class finds a passive tree
--   (perks.class 'wanderer', 29 nodes), 6 strong skills (scope 'wanderer') and 4 masteries. Hidden from
--   everyone else by row-level security until then. Passive points a classless hero earned before 25
--   are all waiting to be spent there. Joining a class later drops the path (its points come back).
-- Generated data from scripts/classless.mjs. Every number is a guess to tune. Safe to run again.

alter table public.perks drop constraint if exists perks_class_check;
alter table public.perks add constraint perks_class_check check (class in ('warden', 'arcanist', 'ranger', 'wanderer'));
alter table public.skills drop constraint if exists skills_scope_check;
alter table public.skills add constraint skills_scope_check check (scope in ('class', 'subclass', 'universal', 'classless', 'wanderer'));
alter table public.masteries drop constraint if exists masteries_class_check;
alter table public.masteries add constraint masteries_class_check check (class in ('warden', 'arcanist', 'ranger', 'wanderer'));

-- The tree a hero grows: their class's, or the Wanderer's for the classless.
create or replace function public.tree_class(c public.characters) returns text
language sql immutable as $$ select coalesce(c.class, 'wanderer') $$;
create or replace function public.wanderer_level() returns int language sql immutable as $$ select 25 $$;
create or replace function public.wanderer_open_for(c public.characters) returns boolean
language sql immutable as $$ select c.id is not null and c.class is null and c.level >= public.wanderer_level() $$;
-- For row-level security: has the signed-in player found the path?
create or replace function public.wanderer_open() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select public.wanderer_open_for(c) from public.characters c where c.user_id = auth.uid() limit 1), false)
$$;
grant execute on function public.wanderer_open(), public.tree_class(public.characters), public.wanderer_open_for(public.characters),
  public.wanderer_level() to anon, authenticated;

create or replace function public.skill_open(c public.characters, s public.skills) returns boolean
language sql immutable as $$
  select coalesce(s.scope = 'universal' or (s.scope = 'class' and s.class = c.class)
      or (s.scope = 'subclass' and c.class is not null and public.has_spec(c, s.subclass))
      or (s.scope = 'classless' and c.id is not null and c.class is null)
      or (s.scope = 'wanderer' and public.wanderer_open_for(c)), false)
$$;

create or replace function public.learn_perk_core(p_perk text)
returns void language plpgsql security definer set search_path = public as $$
declare c public.characters; p public.perks; spent int; cur int; sub_name text;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  select * into p from public.perks where id = p_perk;
  if p.id is null then raise exception 'Unknown perk'; end if;
  -- v0.9.3: classless heroes walk the hidden Path of the Wanderer (from level 25).
  if p.class is distinct from public.tree_class(c) or (p.class = 'wanderer' and not public.wanderer_open_for(c)) then
    raise exception 'That perk is not in your tree';
  end if;
  select coalesce(sum(rank),0) into spent from public.character_perks where character_id = c.id;
  if spent >= public.perk_points_total(c.level) then raise exception 'No passive points left'; end if;
  select coalesce(max(rank),0) into cur from public.character_perks where character_id = c.id and perk_id = p.id;
  if cur >= p.max_rank then raise exception 'Already at max rank'; end if;
  if c.level < p.req_level then raise exception '% needs level %', p.name, p.req_level; end if;
  if p.req_subclass is not null and not public.has_spec(c, p.req_subclass) then
    select name into sub_name from public.subclasses where id = p.req_subclass;
    raise exception '% needs the % specialization', p.name, sub_name;
  end if;
  -- It must touch a node the hero owns (in either direction). The root needs nothing.
  if cur = 0 and p.kind <> 'root' and not exists (
    select 1 from public.character_perks cp join public.perks o on o.id = cp.perk_id
     where cp.character_id = c.id and (o.id = any(p.links) or p.id = any(o.links))
  ) then
    raise exception 'Connect % to a node you already own first', p.name;
  end if;
  perform public.set_hp(c.id, public.current_hp(c.id));
  insert into public.character_perks (character_id, perk_id, rank) values (c.id, p.id, 1)
  on conflict (character_id, perk_id) do update set rank = character_perks.rank + 1;
end $$;

create or replace function public.set_mastery(p_mastery text, p_on boolean) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; m public.masteries; used int;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.class is null and not public.wanderer_open_for(c) then raise exception 'You have no class yet. Visit a trainer in the class hall'; end if;
  if c.action = 'fight' then raise exception 'Finish your fight first'; end if;
  if not p_on then
    delete from public.character_masteries where character_id = c.id and mastery_id = p_mastery;
    return;
  end if;
  select * into m from public.masteries where id = p_mastery;
  if m.id is null or m.class is distinct from public.tree_class(c) then raise exception 'That mastery is not for your class'; end if;
  if m.subclass is not null and not public.has_spec(c, m.subclass) then
    raise exception '% needs the % specialization', m.name, (select name from public.subclasses where id = m.subclass);
  end if;
  if exists (select 1 from public.character_masteries where character_id = c.id and mastery_id = m.id) then return; end if;
  select count(*) into used from public.character_masteries where character_id = c.id;
  if public.mastery_slots(c.level) = 0 then raise exception 'Your first mastery slot opens at level 10'; end if;
  if used >= public.mastery_slots(c.level) then
    raise exception 'All % mastery slots are in use. Take one off first', public.mastery_slots(c.level);
  end if;
  perform public.set_hp(c.id, public.current_hp(c.id));
  insert into public.character_masteries (character_id, mastery_id) values (c.id, m.id);
  update public.characters set hp = least(hp, (select max_hp from public.char_stats(c.id))) where id = c.id;
end $$;

create or replace function public.spec_cleanup(cid uuid) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters;
begin
  select * into c from public.characters where id = cid;
  delete from public.character_masteries cm using public.masteries m
   where m.id = cm.mastery_id and cm.character_id = cid
     and (m.class is distinct from public.tree_class(c) or (m.subclass is not null and not public.has_spec(c, m.subclass)));
  delete from public.character_perks cp using public.perks p
   where p.id = cp.perk_id and cp.character_id = cid
     and (p.class is distinct from public.tree_class(c) or (p.req_subclass is not null and not public.has_spec(c, p.req_subclass)));
  update public.character_skills cs set equipped = false
    from public.skills s
   where s.id = cs.skill_id and cs.character_id = cid and cs.equipped and not public.skill_open(c, s);
end $$;


-- The public wrapper (0021) refused every classless hero; now the Wanderer may learn the path.
create or replace function public.learn_perk(p_perk text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.class is null and not public.wanderer_open_for(c) then
    raise exception 'You have no class yet. Visit a trainer in the class hall';
  end if;
  if (select p.class from public.perks p where p.id = p_perk) is distinct from public.tree_class(c) then
    raise exception 'That perk is not in your tree';
  end if;
  perform public.learn_perk_core(p_perk);
end $$;

-- A Wanderer has no trainer of their own, so any class trainer can reset their tree (same price).
create or replace function public.trainer_reset_tree() returns int
language plpgsql security definer set search_path = public as $$
declare c public.characters;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.class is null then
    if not public.wanderer_open_for(c) then raise exception 'You have no class, so you have no tree to reset'; end if;
    perform public.city_require('trainer', null);
  else
    perform public.city_require('trainer', c.class);
  end if;
  return public.reset_perks();
end $$;

-- Hide the path until it is found.
drop policy if exists "content is public" on public.perks;
drop policy if exists "content is public, wanderer hidden" on public.perks;
create policy "content is public, wanderer hidden" on public.perks for select
  using (class <> 'wanderer' or public.wanderer_open());
drop policy if exists "content is public" on public.masteries;
drop policy if exists "content is public, wanderer hidden" on public.masteries;
create policy "content is public, wanderer hidden" on public.masteries for select
  using (class <> 'wanderer' or public.wanderer_open());
drop policy if exists "content is public" on public.skills;
drop policy if exists "content is public, wanderer hidden" on public.skills;
create policy "content is public, wanderer hidden" on public.skills for select
  using (scope <> 'wanderer' or public.wanderer_open());

-- The first time a classless hero reaches level 25 they hear about it.
create or replace function public.wanderer_found() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.class is null and old.level < public.wanderer_level() and new.level >= public.wanderer_level() then
    perform public.write_log(new.id, 'level',
      'You never swore to any trainer, and the road noticed. The Path of the Wanderer opens to you: a hidden skill tree, skills and masteries only the classless can use. Look on the Skills tab.');
  end if;
  return null;
end $$;
drop trigger if exists wanderer_found on public.characters;
create trigger wanderer_found after update of level on public.characters
  for each row execute function public.wanderer_found();

revoke execute on function public.wanderer_found() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- GENERATED by scripts/classless.mjs
-- ---------------------------------------------------------------------------
-- classless and wanderer skills
insert into public.skills (id, class, name, description, min_level, cooldown, sort, scope, subclass, kind, mana, unlock_gold, tome, mult, hits, crit, stun, heal_pct, mana_pct, weak_pct, weak_turns, exec_below, exec_mult, dot_pct, dot_turns, guard, drain_pct, shield_pct, skill_points, dmg_type, summon) values
('dirty_kick', null, 'Dirty Kick', 'A kick where it hurts. The foe misses its next attack.', 2, 4, 302, 'classless', null, 'physical', 10, 45, false, 1.1, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null),
('patch_up', null, 'Patch Up', 'Rags, spit and stubbornness: heal 20% of your max HP.', 5, 5, 305, 'classless', null, 'support', 12, 197, false, 0, 1, false, false, 0.2, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null),
('rock_throw', null, 'Rock Throw', 'Any stone will do. Hit for 140% damage.', 7, 3, 307, 'classless', null, 'physical', 10, 337, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null),
('feint', null, 'Feint', 'Make it flinch, then hit it: 80% damage, and it hits 30% softer for 2 turns.', 9, 4, 309, 'classless', null, 'physical', 14, 505, false, 0.8, 1, false, false, 0, 0, 0.3, 2, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null),
('bottle_smash', null, 'Bottle Smash', 'Break a bottle on the foe: it bleeds for 25% of your attack every turn for 3 turns.', 11, 4, 311, 'classless', null, 'physical', 18, 696, false, 1.2, 1, false, false, 0, 0, 0, 0, 0, 0, 0.25, 3, false, 0, 0, 1, 'physical', null),
('second_breath', null, 'Second Breath', 'Catch your breath: heal 15% of your max HP and recover 25% of your mana. Costs no mana.', 14, 7, 314, 'classless', null, 'support', 0, 1023, false, 0, 1, false, false, 0.15, 0.25, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null),
('flurry_of_fists', null, 'Flurry of Fists', 'Four quick punches of 55% damage.', 17, 4, 317, 'classless', null, 'physical', 22, 1396, false, 0.55, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null),
('makeshift_shield', null, 'Makeshift Shield', 'A pot lid, a plank, a door: a shield of 35% of your max HP.', 19, 6, 319, 'classless', null, 'support', 20, 1668, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.35, 1, 'physical', null),
('hamstring', null, 'Hamstring', 'Cut it low: full damage, and it hits 35% softer for 3 turns.', 21, 5, 321, 'classless', null, 'physical', 24, 1957, false, 1, 1, false, false, 0, 0, 0.35, 3, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null),
('gut_punch', null, 'Gut Punch', 'A punch that folds it in half: 160% damage, and it misses its next attack.', 23, 5, 323, 'classless', null, 'physical', 28, 2264, false, 1.6, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null),
('lucky_strike', null, 'Lucky Strike', 'Sometimes it just works: 220% damage, always a critical hit.', 27, 6, 327, 'classless', null, 'physical', 35, 2926, false, 2.2, 1, true, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null),
('desperate_measures', null, 'Desperate Measures', 'Everything you have left: 150% damage, five times your power on a foe under 30% HP.', 29, 6, 329, 'classless', null, 'physical', 38, 3280, false, 1.5, 1, false, false, 0, 0, 0, 0, 0.3, 5, 0, 0, false, 0, 0, 1, 'physical', null),
('scrap_bomb', null, 'Scrap Bomb', 'A jar of lamp oil and nails: three blasts of 80% fire damage, and it burns for 3 turns.', 33, 7, 333, 'classless', null, 'physical', 45, 4034, false, 0.8, 3, false, false, 0, 0, 0, 0, 0, 0, 0.4, 3, false, 0, 0, 1, 'fire', null),
('stubborn', null, 'Stubborn', 'Refuse to fall: heal 35% of your max HP, raise a 35% shield and defend this turn.', 36, 8, 336, 'classless', null, 'support', 40, 4636, false, 0, 1, false, false, 0.35, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.35, 1, 'physical', null),
('everymans_fury', null, 'Everyman''s Fury', 'Six blows of 90% damage from someone nobody trained.', 39, 8, 339, 'classless', null, 'physical', 60, 5270, false, 0.9, 6, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null),
('road_worn_resolve', null, 'Road-Worn Resolve', 'Every road you walked holds you up: heal 30% of your max HP, recover 30% of your mana and raise a 30% shield. Costs no mana.', 25, 7, 425, 'wanderer', null, 'support', 0, 2587, false, 0, 1, false, false, 0.3, 0.3, 0, 0, 0, 0, 0, 0, false, 0, 0.3, 1, 'physical', null),
('road_of_cuts', null, 'Road of Cuts', 'Eight cuts of 45% damage, and you drain 20% of it as HP.', 28, 6, 428, 'wanderer', null, 'physical', 45, 3101, false, 0.45, 8, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.2, 0, 1, 'physical', null),
('borrowed_fire', null, 'Borrowed Fire', 'A spell you once saw an Arcanist cast: 280% arcane magic damage, and it burns for 60% every turn for 4 turns.', 31, 7, 431, 'wanderer', null, 'magic', 55, 3650, false, 2.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0.6, 4, false, 0, 0, 1, 'arcane', null),
('nobodys_gambit', null, 'Nobody''s Gambit', 'All in: 300% damage, always a critical hit, and the foe misses its next attack.', 34, 8, 434, 'wanderer', null, 'physical', 60, 4231, false, 3, 1, true, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null),
('echo_of_every_class', null, 'Echo of Every Class', 'A Warden''s shield, a Ranger''s speed, an Arcanist''s hunger: three hits of 140%, drain 30%, a 30% shield, and the foe hits 30% softer for 2 turns.', 37, 8, 437, 'wanderer', null, 'physical', 70, 4844, false, 1.4, 3, false, false, 0, 0, 0.3, 2, 0, 0, 0, 0, false, 0.3, 0.3, 1, 'physical', null),
('wanderers_end', null, 'Wanderer''s End', 'The last step of a long road: 450% damage, ten times your power on a foe under 35% HP.', 40, 9, 440, 'wanderer', null, 'physical', 80, 5488, false, 4.5, 1, false, false, 0, 0, 0, 0, 0.35, 10, 0, 0, false, 0, 0, 1, 'physical', null)
on conflict (id) do nothing;

-- the Path of the Wanderer
insert into public.perks (id, class, subclass_id, branch, tier, sort, kind, name, flavor, effect, per_rank, max_rank, x, y, links, req_subclass, req_level, rule) values
('wd_root', 'wanderer', null, null, 1, 0, 'root', 'Nobody''s Road', 'You never took an oath. The road took you anyway.', 'hp_pct', 0.05, 1, 0, 0, '{}', null, 25, null),
('wd_bare_knuckles', 'wanderer', null, 'Scrapper', 1, 1, 'minor', 'Bare Knuckles', null, 'atk_pct', 0.04, 3, 0, -1.3, '{wd_root}', null, 25, null),
('wd_scrappy', 'wanderer', null, 'Scrapper', 2, 2, 'minor', 'Scrappy', null, 'double_strike', 0.04, 3, 0, -2.35, '{wd_bare_knuckles,wd_weathered}', null, 25, null),
('wd_cheap_shots', 'wanderer', null, 'Scrapper', 2, 3, 'minor', 'Cheap Shots', null, 'crit_dmg', 0.12, 3, -0.65, -3.35, '{wd_scrappy}', null, 25, null),
('wd_hungry', 'wanderer', null, 'Scrapper', 2, 4, 'minor', 'Hungry', null, 'lifesteal', 0.025, 3, 0.65, -3.35, '{wd_scrappy}', null, 25, null),
('wd_street_fighter', 'wanderer', null, 'Scrapper', 3, 5, 'notable', 'Street Fighter', null, 'atk_pct', 0.08, 2, 0, -4.35, '{wd_cheap_shots,wd_hungry}', null, 25, null),
('wd_brawlers_luck', 'wanderer', null, 'Scrapper', 4, 6, 'keystone', 'Brawler''s Luck', 'Nobody taught you to fight. That is why nobody can read you.', 'double_strike', 0.2, 1, 0, -5.35, '{wd_street_fighter}', null, 30, null),
('wd_nobodys_champion', 'wanderer', null, 'Scrapper', 5, 7, 'keystone', 'Nobody''s Champion', 'The valley never gave you a banner. You never needed one.', 'atk_pct', 0.3, 1, 0, -6.45, '{wd_brawlers_luck}', null, 38, null),
('wd_thick_skin', 'wanderer', null, 'Survivor', 1, 8, 'minor', 'Thick Skin', null, 'hp_pct', 0.05, 3, 1.3, 0, '{wd_root}', null, 25, null),
('wd_weathered', 'wanderer', null, 'Survivor', 2, 9, 'minor', 'Weathered', null, 'def_pct', 0.05, 3, 2.35, 0, '{wd_thick_skin,wd_head_start}', null, 25, null),
('wd_old_scars', 'wanderer', null, 'Survivor', 2, 10, 'minor', 'Old Scars', null, 'res_all', 0.035, 3, 3.35, -0.65, '{wd_weathered}', null, 25, null),
('wd_light_sleeper', 'wanderer', null, 'Survivor', 2, 11, 'minor', 'Light Sleeper', null, 'dodge', 0.012, 3, 3.35, 0.65, '{wd_weathered}', null, 25, null),
('wd_hard_to_kill', 'wanderer', null, 'Survivor', 3, 12, 'notable', 'Hard to Kill', null, 'hp_pct', 0.1, 2, 4.35, 0, '{wd_old_scars,wd_light_sleeper}', null, 25, null),
('wd_cockroach', 'wanderer', null, 'Survivor', 4, 13, 'keystone', 'Cockroach', 'Fire, frost, poison, curses: you have had them all, and here you are.', 'res_all', 0.12, 1, 5.35, 0, '{wd_hard_to_kill}', null, 30, null),
('wd_unkillable', 'wanderer', null, 'Survivor', 5, 14, 'keystone', 'Unkillable', 'Death keeps a list. Your name is always at the bottom.', 'hp_pct', 0.3, 1, 6.45, 0, '{wd_cockroach}', null, 38, null),
('wd_quick_hands', 'wanderer', null, 'Trickster', 1, 15, 'minor', 'Quick Hands', null, 'crit', 0.015, 3, 0, 1.3, '{wd_root}', null, 25, null),
('wd_head_start', 'wanderer', null, 'Trickster', 2, 16, 'minor', 'Head Start', null, 'first_strike', 0.2, 3, 0, 2.35, '{wd_quick_hands,wd_pocketful}', null, 25, null),
('wd_dirty_tricks', 'wanderer', null, 'Trickster', 2, 17, 'minor', 'Dirty Tricks', null, 'weaken', 0.035, 3, 0.65, 3.35, '{wd_head_start}', null, 25, null),
('wd_improviser', 'wanderer', null, 'Trickster', 2, 18, 'minor', 'Improviser', null, 'skill_pct', 0.05, 3, -0.65, 3.35, '{wd_head_start}', null, 25, null),
('wd_jack_of_all_trades', 'wanderer', null, 'Trickster', 3, 19, 'notable', 'Jack of All Trades', null, 'spell_pct', 0.08, 2, 0, 4.35, '{wd_dirty_tricks,wd_improviser}', null, 25, null),
('wd_every_trick_in_the_book', 'wanderer', null, 'Trickster', 4, 20, 'keystone', 'Every Trick in the Book', 'You learned a little from everyone, and it adds up.', 'skill_pct', 0.3, 1, 0, 5.35, '{wd_jack_of_all_trades}', null, 30, null),
('wd_lucky_fool', 'wanderer', null, 'Trickster', 5, 21, 'keystone', 'Lucky Fool', 'Fortune favours the bold, and also you.', 'crit', 0.12, 1, 0, 6.45, '{wd_every_trick_in_the_book}', null, 38, null),
('wd_long_legs', 'wanderer', null, 'Road', 1, 22, 'minor', 'Long Legs', null, 'hunt_speed', 0.04, 3, -1.3, 0, '{wd_root}', null, 25, null),
('wd_pocketful', 'wanderer', null, 'Road', 2, 23, 'minor', 'Pocketful', null, 'gold_pct', 0.06, 3, -2.35, 0, '{wd_long_legs,wd_scrappy}', null, 25, null),
('wd_sharp_eyes', 'wanderer', null, 'Road', 2, 24, 'minor', 'Sharp Eyes', null, 'loot_pct', 0.08, 3, -3.35, 0.65, '{wd_pocketful}', null, 25, null),
('wd_lessons_of_the_road', 'wanderer', null, 'Road', 2, 25, 'minor', 'Lessons of the Road', null, 'xp_pct', 0.05, 3, -3.35, -0.65, '{wd_pocketful}', null, 25, null),
('wd_giant_killer', 'wanderer', null, 'Road', 3, 26, 'notable', 'Giant Killer', null, 'boss_pct', 0.08, 2, -4.35, 0, '{wd_sharp_eyes,wd_lessons_of_the_road}', null, 25, null),
('wd_thornbreaker', 'wanderer', null, 'Road', 4, 27, 'keystone', 'Thornbreaker', 'The briars learned to fear the one who walks alone.', 'thorns', 0.3, 1, -5.35, 0, '{wd_giant_killer}', null, 30, null),
('wd_master_of_no_one', 'wanderer', null, 'Road', 5, 28, 'keystone', 'Master of No One', 'No lord, no guild, no trainer. Just you, and the biggest thing in the valley.', 'boss_pct', 0.35, 1, -6.45, 0, '{wd_thornbreaker}', null, 38, null)
on conflict (id) do nothing;

insert into public.masteries (id, class, subclass, name, flavor, effects, sort) values
('m_lone_wolf', 'wanderer', null, 'Lone Wolf', 'No party, no problem.', '{"atk_pct":0.25,"crit":0.06}', 0),
('m_patchwork_armor', 'wanderer', null, 'Patchwork Armor', 'Every piece from a different battlefield.', '{"def_pct":0.25,"hp_pct":0.2,"res_all":0.06}', 1),
('m_beggars_fortune', 'wanderer', null, 'Beggar''s Fortune', 'The road provides, if you look down.', '{"gold_pct":0.3,"loot_pct":0.3,"xp_pct":0.15}', 2),
('m_wild_card', 'wanderer', null, 'Wild Card', 'Nobody knows what you will do next. Least of all you.', '{"double_strike":0.2,"skill_pct":0.25,"def_pct":-0.1}', 3)
on conflict (id) do nothing;

