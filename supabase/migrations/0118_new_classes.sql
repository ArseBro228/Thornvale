-- v0.17.2: three new classes, the Necromancer, the Druid and the Bard.
-- * Necromancer (Intellect, scythe): raises the dead with skills. Class-wide: Souls from fallen foes and working dead,
--   Undying (once a fight, 3+ Souls keep you standing), blood magic that costs health. Subclasses Bonelord (up to 3 raised
--   dead, Souls feed them) and Plaguebringer (stacking Blight, 2 raised dead).
-- * Druid (Intellect, totem): Bear, Wolf and Tree forms. Subclasses Wildshaper (Bear/Wolf) and Grovewarden (Tree form,
--   healing over time, roots).
-- * Bard (Dexterity, lute): songs that play every turn and build Crescendo, Finales that cash it in. Subclasses Skald
--   (basic hits add Crescendo) and Trickster (charm, dissonance, illusions).
-- * Each: 7 class skills, 2 subclasses x 4 skills, 10 specializations x 8 skills, a 131-node tree, 24 masteries,
--   Class Master drills and studies, a mentor in the Hearthmoor class hall with an initiation quest, and a trainer
--   guild cities can hire. New weapon kinds: scythe, totem and lute, sold in Hearthmoor from level 1 to 30.
-- The engine for all of this (forms, songs, blight, souls, summons cap, blood magic) arrived with 0117.
-- Data below the GENERATED line comes from scripts/classes3.mjs. Every number is a guess to tune. Safe to run again.

-- ---------------------------------------------------------------------------
-- Class lists
-- ---------------------------------------------------------------------------
alter table public.characters drop constraint if exists characters_class_check;
alter table public.characters add constraint characters_class_check check (class in ('warden','arcanist','ranger','priest','monk','necromancer','druid','bard'));
alter table public.subclasses drop constraint if exists subclasses_class_check;
alter table public.subclasses add constraint subclasses_class_check check (class in ('warden','arcanist','ranger','priest','monk','necromancer','druid','bard'));
alter table public.skills drop constraint if exists skills_class_check;
alter table public.skills add constraint skills_class_check check (class in ('warden','arcanist','ranger','priest','monk','necromancer','druid','bard'));
alter table public.quests drop constraint if exists quests_reward_class_check;
alter table public.quests add constraint quests_reward_class_check check (reward_class in ('warden','arcanist','ranger','priest','monk','necromancer','druid','bard'));
alter table public.perks drop constraint if exists perks_class_check;
alter table public.perks add constraint perks_class_check check (class in ('warden','arcanist','ranger','priest','monk','necromancer','druid','bard','wanderer'));
alter table public.masteries drop constraint if exists masteries_class_check;
alter table public.masteries add constraint masteries_class_check check (class in ('warden','arcanist','ranger','priest','monk','necromancer','druid','bard','wanderer'));

-- str, agi, int, vit, dex, spirit, resolve
create or replace function public.class_base(cls text) returns int[]
language sql immutable as $$
  select case cls when 'warden' then array[7,3,2,7,3,2,4] when 'arcanist' then array[2,3,8,4,2,5,4]
                  when 'ranger' then array[3,6,2,5,8,2,2] when 'priest' then array[3,3,6,6,2,7,5]
                  when 'monk' then array[4,6,3,5,7,4,3] when 'necromancer' then array[2,3,7,5,2,5,5]
                  when 'druid' then array[4,4,6,6,2,5,3] when 'bard' then array[3,5,3,5,7,5,2]
                  else array[4,4,4,5,4,3,3] end
$$;
create or replace function public.class_name(cls text) returns text
language sql immutable as $$
  select case cls when 'warden' then 'Warden' when 'arcanist' then 'Arcanist' when 'ranger' then 'Ranger'
                  when 'priest' then 'Priest' when 'monk' then 'Monk' when 'necromancer' then 'Necromancer'
                  when 'druid' then 'Druid' when 'bard' then 'Bard' else 'classless' end
$$;
create or replace function public.class_weapon(cls text) returns text
language sql immutable as $$
  select case cls when 'warden' then 'rusty_sword' when 'arcanist' then 'ash_wand'
                  when 'ranger' then 'hunting_bow' when 'priest' then 'chapel_mace'
                  when 'monk' then 'training_staff' when 'necromancer' then 'grave_sickle'
                  when 'druid' then 'oak_totem' when 'bard' then 'travel_lute' else 'oak_cudgel' end
$$;
create or replace function public.max_mana(intellect integer, lvl integer, cls text) returns integer
language sql immutable as $$
  select 30 + greatest(0, intellect) * 4 + lvl * 2
         + case cls when 'arcanist' then 20 when 'priest' then 25 when 'monk' then 10
                    when 'necromancer' then 20 when 'druid' then 15 when 'bard' then 15 else 0 end
$$;

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn); n int;
begin
  if position(b in src) > 0 then return; end if;          -- already patched
  n := (length(src) - length(replace(src, a, ''))) / length(a);
  if n <> 1 then raise exception 'patch: % contains the anchor % times: %', fn, n, a; end if;
  execute replace(src, a, b);
end $$;

-- Health and mana per class: Necromancers are frail (their dead and Undying keep them up), Druids sturdy (forms),
-- Bards in between.
select pg_temp.patch('public.char_stats_calc(uuid)'::regprocedure,
  'when ''monk'' then 10 + c.level * 3 when ''priest'' then 10 + c.level * 2',
  'when ''monk'' then 10 + c.level * 3 when ''priest'' then 10 + c.level * 2
                                                  when ''necromancer'' then 5 + c.level * 1 when ''druid'' then 10 + c.level * 3 when ''bard'' then 10 + c.level * 3 /* v0172 */');
select pg_temp.patch('public.char_stats_calc(uuid)'::regprocedure,
  '+ case c.class when ''arcanist'' then 20 when ''priest'' then 25 when ''monk'' then 10 else 0 end))::int;',
  '+ case c.class when ''arcanist'' then 20 when ''priest'' then 25 when ''monk'' then 10
                             when ''necromancer'' then 20 when ''druid'' then 15 when ''bard'' then 15 else 0 end))::int;');

-- ---------------------------------------------------------------------------
-- New weapon kinds: scythe, totem, lute
-- ---------------------------------------------------------------------------
insert into public.weapon_types (id, name, family, hands, offensive, magic, crit, dbl, dodge, pierce, stun, speed_mult, reach, blurb, sort, scale, far, near, brace, opening, parting) values
  ('scythe', 'Scythe', 'scythe', 2, true, true, 0.04, 0, 0, 0, 0, 0.95, 2,
   'Two-handed. A reaper''s blade that cuts with your spell attack (Intellect). +4% crit, reach 2. Brace: a foe that steps closer inside your reach takes a free strike at 40%.', 16, 'int', 0, 0, 0.4, 0, 0),
  ('totem', 'Totem', 'totem', 1, true, true, 0, 0, 0.02, 0, 0, 1.00, 2,
   'One-handed. A carved spirit post that strikes with your spell attack (Intellect) and adds some spell damage. +2% dodge, reach 2; the other hand stays free for a shield or a grimoire.', 17, 'int', 0, 0, 0, 0, 0),
  ('lute', 'Lute', 'lute', 2, true, false, 0.02, 0.03, 0, 0, 0, 1.00, 4,
   'Two-handed. Sound as a weapon: it hits with Dexterity from 4 steps, +2% crit, +3% double strike. Falling back plays a parting chord at 50%.', 18, 'dex', 0, 0, 0, 0, 0.5)
on conflict (id) do update set name = excluded.name, blurb = excluded.blurb, crit = excluded.crit, dbl = excluded.dbl, dodge = excluded.dodge,
  speed_mult = excluded.speed_mult, reach = excluded.reach, scale = excluded.scale, brace = excluded.brace, parting = excluded.parting, magic = excluded.magic;

insert into public.proficiencies (id, name, kind, blurb, sort) values
  ('scythes', 'Scythes', 'weapon', 'Reaping blades for the Necromancer.', 27),
  ('totems', 'Totems', 'weapon', 'Carved spirit posts for the Druid.', 27),
  ('lutes', 'Lutes', 'weapon', 'Instruments that are also weapons, for the Bard.', 27)
on conflict (id) do nothing;

-- Starter weapons and the market line (levels 1-30, priced like quarterstaves and wands).
insert into public.item_templates (id, name, slot, rarity, min_level, atk, intellect, dex, spirit, vit, value, flavor, wtype, req_int, req_dex, spell_power, prof, prof_level) values
  ('grave_sickle', 'Grave Sickle', 'weapon', 'trash', 1, 4, 1, 0, 0, 0, 2, 'Used for weeds, once. Then for other things.', 'scythe', 0, 0, 0.04, 'scythes', 0),
  ('oak_totem', 'Oak Totem', 'weapon', 'trash', 1, 3, 1, 0, 0, 0, 2, 'A face carved into oak, worn smooth by many hands.', 'totem', 0, 0, 0.03, 'totems', 0),
  ('travel_lute', 'Travel Lute', 'weapon', 'trash', 1, 4, 0, 1, 0, 0, 2, 'Three strings in tune, one not. It still gets a crowd.', 'lute', 0, 0, 0, 'lutes', 0),
  ('shop_scythe_1', 'Rusted Scythe', 'weapon', 'trash', 1, 5, 1, 0, 0, 0, 6, 'Market-made. Plain, honest work.', 'scythe', 1, 0, 0.06, 'scythes', 0),
  ('shop_scythe_2', 'Iron Scythe', 'weapon', 'trash', 5, 14, 1, 0, 0, 0, 40, 'Market-made. Plain, honest work.', 'scythe', 6, 0, 0.08, 'scythes', 5),
  ('shop_scythe_3', 'Blackiron Scythe', 'weapon', 'trash', 10, 26, 2, 0, 0, 0, 122, 'Market-made. Plain, honest work.', 'scythe', 11, 0, 0.10, 'scythes', 10),
  ('shop_scythe_4', 'Gravesteel Scythe', 'weapon', 'trash', 15, 38, 3, 0, 0, 0, 250, 'Market-made. Plain, honest work.', 'scythe', 17, 0, 0.12, 'scythes', 20),
  ('shop_scythe_5', 'Bonesteel Scythe', 'weapon', 'trash', 20, 49, 4, 0, 0, 0, 422, 'Market-made. Plain, honest work.', 'scythe', 22, 0, 0.14, 'scythes', 30),
  ('shop_scythe_6', 'Nightsteel Scythe', 'weapon', 'trash', 25, 61, 5, 0, 0, 0, 640, 'Market-made. Plain, honest work.', 'scythe', 28, 0, 0.16, 'scythes', 40),
  ('shop_scythe_7', 'Soulsteel Scythe', 'weapon', 'trash', 30, 73, 6, 0, 0, 0, 902, 'Market-made. Plain, honest work.', 'scythe', 34, 0, 0.18, 'scythes', 50),
  ('shop_totem_1', 'Willow Totem', 'weapon', 'trash', 1, 2, 1, 0, 0, 0, 6, 'Market-made. Plain, honest work.', 'totem', 1, 0, 0.05, 'totems', 0),
  ('shop_totem_2', 'Yew Totem', 'weapon', 'trash', 5, 8, 1, 0, 0, 1, 40, 'Market-made. Plain, honest work.', 'totem', 5, 0, 0.065, 'totems', 5),
  ('shop_totem_3', 'Ironwood Totem', 'weapon', 'trash', 10, 14, 2, 0, 0, 1, 122, 'Market-made. Plain, honest work.', 'totem', 10, 0, 0.08, 'totems', 10),
  ('shop_totem_4', 'Bogoak Totem', 'weapon', 'trash', 15, 21, 2, 0, 0, 2, 250, 'Market-made. Plain, honest work.', 'totem', 15, 0, 0.095, 'totems', 20),
  ('shop_totem_5', 'Emberwood Totem', 'weapon', 'trash', 20, 28, 3, 0, 0, 2, 422, 'Market-made. Plain, honest work.', 'totem', 20, 0, 0.11, 'totems', 30),
  ('shop_totem_6', 'Stormwood Totem', 'weapon', 'trash', 25, 34, 4, 0, 0, 3, 640, 'Market-made. Plain, honest work.', 'totem', 25, 0, 0.125, 'totems', 40),
  ('shop_totem_7', 'Thornwood Totem', 'weapon', 'trash', 30, 41, 5, 0, 0, 3, 902, 'Market-made. Plain, honest work.', 'totem', 30, 0, 0.14, 'totems', 50),
  ('shop_lute_1', 'Willow Lute', 'weapon', 'trash', 1, 5, 0, 0, 0, 0, 6, 'Market-made. Plain, honest work.', 'lute', 0, 0, 0, 'lutes', 0),
  ('shop_lute_2', 'Yew Lute', 'weapon', 'trash', 5, 14, 0, 1, 1, 0, 40, 'Market-made. Plain, honest work.', 'lute', 0, 3, 0, 'lutes', 5),
  ('shop_lute_3', 'Ironwood Lute', 'weapon', 'trash', 10, 26, 0, 1, 1, 0, 122, 'Market-made. Plain, honest work.', 'lute', 0, 6, 0, 'lutes', 10),
  ('shop_lute_4', 'Bogoak Lute', 'weapon', 'trash', 15, 38, 0, 2, 2, 0, 250, 'Market-made. Plain, honest work.', 'lute', 0, 9, 0, 'lutes', 20),
  ('shop_lute_5', 'Emberwood Lute', 'weapon', 'trash', 20, 50, 0, 3, 2, 0, 422, 'Market-made. Plain, honest work.', 'lute', 0, 12, 0, 'lutes', 30),
  ('shop_lute_6', 'Stormwood Lute', 'weapon', 'trash', 25, 61, 0, 4, 3, 0, 640, 'Market-made. Plain, honest work.', 'lute', 0, 15, 0, 'lutes', 40),
  ('shop_lute_7', 'Thornwood Lute', 'weapon', 'trash', 30, 74, 0, 5, 4, 0, 902, 'Market-made. Plain, honest work.', 'lute', 0, 18, 0, 'lutes', 50)
on conflict (id) do update set name = excluded.name, atk = excluded.atk, intellect = excluded.intellect, dex = excluded.dex, spirit = excluded.spirit,
  vit = excluded.vit, value = excluded.value, req_int = excluded.req_int, req_dex = excluded.req_dex, spell_power = excluded.spell_power, prof_level = excluded.prof_level;

insert into public.shop_stock (npc, item_id, price, sort)
select v.npc, v.wt || '_' || t.n, (array[39, 368, 1983, 5571, 9753, 15127, 21648])[t.n], (t.n - 1) * 500 + 100 + v.s
  from (values ('weaponsmith', 'shop_scythe', 16), ('curios', 'shop_totem', 17), ('curios', 'shop_lute', 18)) v(npc, wt, s),
       generate_series(1, 7) t(n)
on conflict do nothing;

-- Totems and scythes count as spell weapons for weapon proficiency; totems and lutes break down into planks.
select pg_temp.patch('public.prof_combat_bonus(uuid, text)'::regprocedure,
  'and t.wtype in (''wand'', ''staff'', ''grimoire'')',
  'and t.wtype in (''wand'', ''staff'', ''grimoire'', ''scythe'', ''totem'')');
select pg_temp.patch((select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public' and p.proname = 'dismantle_yield' limit 1),
  'if t.wtype in (''bow'', ''qstaff'', ''staff'', ''wand'') then',
  'if t.wtype in (''bow'', ''qstaff'', ''staff'', ''wand'', ''totem'', ''lute'') then');

-- ---------------------------------------------------------------------------
-- Mentors in Hearthmoor, initiation quests, trainers for guild cities
-- ---------------------------------------------------------------------------
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort) values
  ('hm_necromancer', 'hearthmoor', 'Necromancer trainer', 'trainer', 'necromancer', 'class_hall', 21, -8, null, 14),
  ('hm_druid', 'hearthmoor', 'Druid trainer', 'trainer', 'druid', 'class_hall', 39, -8, null, 15),
  ('hm_bard', 'hearthmoor', 'Bard trainer', 'trainer', 'bard', 'class_hall', 30, -11, null, 16)
on conflict (id) do update set x = excluded.x, y = excluded.y, area = excluded.area;

insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, reward_qty, repeatable, sort, reward_class) values
  ('init_necromancer', 'necromancer', 'Bones of the Hollow',
   'The dead are patient, and so must you be. Go to Mossy Hollow and put six Thornrats in the ground. Then come back and we will see if any of them get up again.',
   5, 'kill', 'thornrat', 6, 1, 15, 30, 0, true, 1, 'necromancer'),
  ('init_druid', 'druid', 'Listen to the Wood',
   'The Hollow is sick and the wood is angry. Win five fights in Mossy Hollow, and keep your ears open: something out there will teach you its shape.',
   5, 'zone', 'mossy_hollow', 5, 1, 15, 30, 0, true, 1, 'druid'),
  ('init_bard', 'bard', 'A Song Worth Singing',
   'Nobody sings about beetles. That is why you will. Crack five Moss Beetles in Mossy Hollow and bring me back something worth rhyming.',
   5, 'kill', 'moss_beetle', 5, 1, 15, 30, 0, true, 1, 'bard')
on conflict (id) do update set title = excluded.title, intro = excluded.intro;

insert into public.city_facilities (id, name, kind, npc, area, x, y, blurb, leader, cost, res, inv_pop, inv_stab, sort) values
  ('necromancer', 'Necromancer trainer', 'trainer', 'necromancer', 'class_hall', 20, 50, 'A Necromancer who asked for a quiet room near the graveyard.', true, 12000, '{}', 120, 60, 35),
  ('druid', 'Druid trainer', 'trainer', 'druid', 'class_hall', 80, 68, 'A Druid who planted an oak in the square and never left its shade.', true, 12000, '{}', 120, 60, 36),
  ('bard', 'Bard trainer', 'trainer', 'bard', 'class_hall', 50, 80, 'A Bard who came for one night at the tavern and kept getting asked back.', true, 12000, '{}', 120, 60, 37)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Instinct play (land battles, missed turns) also starts songs, raises the dead and takes a beast shape.
-- ---------------------------------------------------------------------------
create or replace function public.cm_ai_pri(f jsonb, s public.skills) returns numeric
language sql stable as $$
  select case when s.fx ? 'song' or s.fx ? 'finale' then coalesce(public.cm_priority(f -> 'cm', s), 0) else 0 end
       + case when s.summon is not null and not exists (select 1 from jsonb_array_elements(coalesce(f -> 'pets', '[]'::jsonb)) e(p)
                                                         where e.p ->> 'id' = 'summon_' || s.id) then 75
              when s.fx ? 'form' and s.fx ->> 'form' <> 'human' and coalesce(f -> 'cm' ->> 'form', 'human') <> s.fx ->> 'form' then 65
              else 0 end
$$;
revoke execute on function public.cm_ai_pri(jsonb, public.skills) from public, anon, authenticated;
select pg_temp.patch('public.siege_ai_turn(public.pvp_fights, integer)'::regprocedure,
  'and ((s.heal_pct > 0 and public.pvp_fn(f, ''hp'') < public.pvp_fn(f, ''max'') * 0.4) or s.mult > 0)
       order by (s.heal_pct > 0 and public.pvp_fn(f, ''hp'') < public.pvp_fn(f, ''max'') * 0.4) desc, s.mult * s.hits desc limit 1;',
  'and ((s.heal_pct > 0 and public.pvp_fn(f, ''hp'') < public.pvp_fn(f, ''max'') * 0.4) or s.mult > 0 or public.cm_ai_pri(f, s) > 0)
       order by (s.heal_pct > 0 and public.pvp_fn(f, ''hp'') < public.pvp_fn(f, ''max'') * 0.4) desc, public.cm_ai_pri(f, s) desc, s.mult * s.hits desc limit 1; /* v0172 */');

-- ---------------------------------------------------------------------------
-- Songs refresh their own buff quietly every turn, and never push out a stronger buff of the same kind
-- (a 5% War Chant pulse no longer replaces a 20% Battle Cry).
-- ---------------------------------------------------------------------------
create or replace function public.battle_soft_buff(b public.battles, k text, add numeric, turns int, nm text) returns public.battles
language plpgsql as $$
declare old jsonb; oa numeric; newabs numeric; t text;
begin
  select x into old from jsonb_array_elements(coalesce(b.hero -> 'buffs', '[]'::jsonb)) x where x ->> 'k' = k limit 1;
  if old is null then return public.battle_add_buff(b, k, add, turns, nm); end if;
  oa := coalesce((old ->> 'add')::numeric, 0);
  newabs := case when k = 'atk' then round((public.hn(b, 'atk') - oa) * add, 2) else add end;
  if old ->> 'name' is distinct from nm and newabs < oa then return b; end if;
  -- take the old one off without a word, then put the new one on
  if k = 'atk' then b.hero := jsonb_set(b.hero, '{atk}', to_jsonb(public.hn(b, 'atk') - oa));
  elsif k = 'crit' then b.hero := jsonb_set(b.hero, '{crit}', to_jsonb(public.hn(b, 'crit') - oa));
  elsif k = 'ward' and b.hero ? 'res' then
    for t in select jsonb_object_keys(b.hero -> 'res') loop
      b.hero := jsonb_set(b.hero, array['res', t], to_jsonb(coalesce((b.hero -> 'res' ->> t)::numeric, 0) - oa));
    end loop;
  end if;
  b.hero := jsonb_set(b.hero, '{buffs}', coalesce((select jsonb_agg(x) from jsonb_array_elements(b.hero -> 'buffs') x where x ->> 'k' <> k), '[]'::jsonb));
  return public.battle_add_buff(b, k, add, turns, nm);
end $$;

create or replace function public.pvp_soft_buff(p public.pvp_fights, i int, k text, add numeric, turns int, nm text) returns public.pvp_fights
language plpgsql immutable as $$
declare f jsonb := p.state -> 'f' -> i; old jsonb; oa numeric; newabs numeric;
begin
  select x into old from jsonb_array_elements(coalesce(f -> 'buffs', '[]'::jsonb)) x where x ->> 'k' = k limit 1;
  if old is not null then
    oa := coalesce((old ->> 'add')::numeric, 0);
    newabs := case when k = 'atk' then round((public.pvp_fn(f, 'atk') - oa) * add, 2) else add end;
    if old ->> 'name' is distinct from nm and newabs < oa then return p; end if;
  end if;
  return public.pvp_buff(p, i, k, add, turns, nm);
end $$;
revoke execute on function public.battle_soft_buff(public.battles, text, numeric, int, text) from public, anon, authenticated;
revoke execute on function public.pvp_soft_buff(public.pvp_fights, int, text, numeric, int, text) from public, anon, authenticated;

select pg_temp.patch('public.cm_apply(public.battles, jsonb)'::regprocedure,
  '      b := public.battle_add_buff(b, x ->> ''k'', (x ->> ''add'')::numeric, (x ->> ''turns'')::int, x ->> ''name'');',
  '      b := public.battle_soft_buff(b, x ->> ''k'', (x ->> ''add'')::numeric, (x ->> ''turns'')::int, x ->> ''name'');');
select pg_temp.patch('public.cm_apply(public.battles, jsonb)'::regprocedure,
  '          a := public.battle_add_buff(a, x ->> ''k'', (x ->> ''add'')::numeric, (x ->> ''turns'')::int, x ->> ''name'');',
  '          a := public.battle_soft_buff(a, x ->> ''k'', (x ->> ''add'')::numeric, (x ->> ''turns'')::int, x ->> ''name'');');
select pg_temp.patch('public.cm_apply_p(public.pvp_fights, integer, integer, jsonb)'::regprocedure,
  'p := public.pvp_buff(p, j, x ->> ''k'', (x ->> ''add'')::numeric, (x ->> ''turns'')::int, x ->> ''name'');',
  'p := public.pvp_soft_buff(p, j, x ->> ''k'', (x ->> ''add'')::numeric, (x ->> ''turns'')::int, x ->> ''name'');');

-- A subclass may make your raised dead stronger (Bonelord).
create or replace function public.perk_bonus(cid uuid, eff text) returns numeric
language sql stable security definer set search_path = public as $$
  select public.perk_bonus_v0110(cid, eff)
       + case when eff in ('atk_pct', 'spell_pct', 'def_pct') then public.prof_combat_bonus(cid, eff) else 0 end
       + case when eff in ('crit_dmg', 'first_strike', 'thorns', 'pet', 'xp_pct', 'gold_pct', 'loot_pct', 'boss_pct')
              then public.gear_fx(cid, eff) else 0 end
       + case when eff = 'pet' then coalesce((public.role_fx(cid) ->> 'pet')::numeric, 0) else 0 end
$$;

-- PvP toughness for the new subclasses: the raised dead and songs need time to work, so the frail casters get it.
create or replace function public.pvp_role_hp(p_role text) returns numeric
language sql immutable as $$
  select case p_role when 'guardian' then 0.6 when 'stalker' then 1.5 when 'shepherd' then 1.3 when 'sage' then 1.3
                     when 'purifier' then 1.3 when 'bonelord' then 1.9 when 'plaguebringer' then 1.6
                     when 'skald' then 1.3 when 'trickster' then 1.5 when 'wildshaper' then 0.8 when 'grovewarden' then 0.9 else 1 end
$$;

-- ---------------------------------------------------------------------------
-- Class headgear: a Necromancer's bone circlet, a Druid's antler crown, a Bard's feathered hat (any hero may wear them;
-- their stats suit the class). Sold by the Armorer, levels 1-30.
-- ---------------------------------------------------------------------------
insert into public.item_templates (id, name, slot, rarity, min_level, def, intellect, vit, dex, spirit, resolve, value, flavor, armor_type, req_int, req_dex, prof, prof_level)
select v.id || '_' || t.n, (v.names)[t.n] || ' ' || v.base, 'head', 'trash', (array[1,5,10,15,20,25,30])[t.n],
       (v.def)[t.n], (v.int_)[t.n], (v.vit)[t.n], (v.dex)[t.n], (v.spi)[t.n], (v.res)[t.n],
       (array[2,16,49,100,169,256,361])[t.n], v.flavor, v.at, (v.rint)[t.n], (v.rdex)[t.n], v.prof, (array[0,5,10,20,30,40,50])[t.n]
  from (values
    ('shop_bonecirclet', 'Circlet', array['Ratbone','Yellowed','Grave','Barrow','Lichbone','Deathlord','Soulbound'], 'robe', 'robes',
     array[1,1,3,4,5,6,7], array[0,1,1,2,2,3,3], array[0,0,0,0,0,0,0], array[0,0,0,0,0,0,0], array[0,0,0,0,0,0,0], array[0,0,1,1,1,2,2],
     array[0,4,8,12,16,20,24], array[0,0,0,0,0,0,0], 'Bones of the small and patient dead. They hum when something is about to die.'),
    ('shop_antlercrown', 'Antler Crown', array['Fawn','Stag','Elder Stag','Bogwood','Ember Stag','Stormhorn','Thornhorn'], 'medium', 'medium_armor',
     array[1,2,4,6,8,10,12], array[0,1,1,1,2,2,3], array[0,0,1,1,1,2,2], array[0,0,0,0,0,0,0], array[0,0,0,0,0,0,0], array[0,0,0,0,0,0,0],
     array[0,3,6,9,12,15,18], array[0,0,0,0,0,0,0], 'Shed in spring, gathered with thanks, and worn the way the stag wore them.'),
    ('shop_featherhat', 'Feathered Hat', array['Pigeon','Jay','Heron','Owl','Phoenix','Storm','Thorn'], 'light', 'light_armor',
     array[1,2,4,6,7,9,11], array[0,0,0,0,0,0,0], array[0,0,0,0,0,0,0], array[0,1,1,1,2,2,3], array[0,0,1,1,1,2,2], array[0,0,0,0,0,0,0],
     array[0,0,0,0,0,0,0], array[0,4,8,12,16,20,24], 'A wide brim, a bright feather and a lot of nerve.')
  ) v(id, base, names, at, prof, def, int_, vit, dex, spi, res, rint, rdex, flavor),
  generate_series(1, 7) t(n)
on conflict (id) do update set name = excluded.name, def = excluded.def, intellect = excluded.intellect, vit = excluded.vit, dex = excluded.dex,
  spirit = excluded.spirit, resolve = excluded.resolve, value = excluded.value, req_int = excluded.req_int, req_dex = excluded.req_dex;
insert into public.shop_stock (npc, item_id, price, sort)
select 'armorer', v.id || '_' || t.n, (array[13,147,796,2229,3906,6051,8664])[t.n], (t.n - 1) * 500 + 100 + v.s
  from (values ('shop_bonecirclet', 60), ('shop_antlercrown', 61), ('shop_featherhat', 62)) v(id, s), generate_series(1, 7) t(n)
on conflict do nothing;

-- ---------------------------------------------------------------------------
-- Crafting: every new weapon and headgear piece has a pattern at its workshop, tiers 1-7.
-- Scythes and totems at the Arcane Workshop, lutes at the Ranged Workshop; headgear where its armor kind is made.
-- ---------------------------------------------------------------------------
select pg_temp.patch('public.recipe_station(public.recipes)'::regprocedure,
  'when t.slot = ''weapon'' and t.wtype in (''staff'', ''wand'', ''grimoire'') then ''arcane''',
  'when t.slot = ''weapon'' and t.wtype in (''staff'', ''wand'', ''grimoire'', ''scythe'', ''totem'') then ''arcane''
        when t.slot = ''weapon'' and t.wtype = ''lute'' then ''ranged''');
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || v.id || '_' || t.n, it.name, v.kind, 'item', v.id || '_' || t.n, 1,
       (select jsonb_object_agg(k || '_' || t.n, q) from jsonb_each(v.inputs) e(k, q)),
       (case when v.kind = 'weapon' then array[24,160,488,1000,1688,2560,3608] else array[8,64,196,400,676,1024,1444] end)[t.n],
       t.n, (case when v.kind = 'weapon' then 400 else 500 end) + t.n, v.prof, (array[0,5,10,20,30,40,50])[t.n], v.station
  from (values
    ('shop_scythe', 'weapon', 'smithing', 'arcane', '{"ingot": 3, "plank": 1, "essence": 1}'::jsonb),
    ('shop_totem', 'weapon', 'woodworking', 'arcane', '{"plank": 2, "leather": 1, "essence": 1}'::jsonb),
    ('shop_lute', 'weapon', 'woodworking', 'ranged', '{"plank": 3, "leather": 1}'::jsonb),
    ('shop_bonecirclet', 'armor', 'tailoring', 'arcane', '{"herb": 2, "cutgem": 1, "essence": 1}'::jsonb),
    ('shop_antlercrown', 'armor', 'leatherworking', 'melee', '{"leather": 2, "wood": 2}'::jsonb),
    ('shop_featherhat', 'armor', 'leatherworking', 'ranged', '{"leather": 2, "hide": 1}'::jsonb)
  ) v(id, kind, prof, station, inputs)
  cross join generate_series(1, 7) t(n)
  join public.item_templates it on it.id = v.id || '_' || t.n
on conflict (id) do update set inputs = excluded.inputs, gold = excluded.gold, station = excluded.station, prof = excluded.prof;

-- 0117 fix: feeding Souls to a freshly raised servant in the PvP ring tripped over a name clash.
select pg_temp.patch('public.cm_apply_p(public.pvp_fights, integer, integer, jsonb)'::regprocedure,
  'with ordinality e(x, i) where e.x ->> ''id'' = x ->> ''id'' limit 1;',
  'with ordinality e(q, i) where e.q ->> ''id'' = x ->> ''id'' limit 1;');

-- ---------------------------------------------------------------------------
-- GENERATED by scripts/classes3.mjs
-- ---------------------------------------------------------------------------
-- subclasses (roles)
insert into public.class_roles (id, class, name, role, blurb, effects, sort) values
('bonelord', 'necromancer', 'Bonelord', 'Summoner', 'Master of the raised dead. Up to three undead fight for you at once, and Souls from fallen foes feed them.', '{"pet":0.15,"hp_pct":0.05,"dmg_pct":-0.05}', 11),
('plaguebringer', 'necromancer', 'Plaguebringer', 'Affliction', 'Spreader of blight and sickness. Stacking Blight rots the foe a little more every turn; blood magic pays for power with your own life.', '{"dmg_pct":0.08,"spen":0.05,"hp_pct":-0.05}', 12),
('wildshaper', 'druid', 'Wildshaper', 'Shapeshifter', 'Fights in the shape of beasts. Bear form takes the blows, Wolf form tears and crits; spells pull you back into your own shape.', '{"hp_pct":0.08,"dmg_pct":0.06,"mregen":-0.01}', 13),
('grovewarden', 'druid', 'Grovewarden', 'Healer and control', 'Keeper of the grove. Tree form roots you and heals you every turn; healing over time, binding roots and thorns keep the party standing.', '{"heal_pow":0.25,"hp_pct":0.05,"dmg_pct":-0.1}', 14),
('skald', 'bard', 'Skald', 'Battle singer', 'War songs from the front line. Every basic hit adds Crescendo to your song; Finales cash it in for a huge blow.', '{"hp_pct":0.08,"def_pct":0.06,"dmg_pct":0.04}', 15),
('trickster', 'bard', 'Trickster', 'Control', 'Dissonance, charm and illusion. Your songs charm the foe so it misses; your tricks weaken, confuse and wear it down.', '{"dodge":0.06,"dmg_pct":0.04,"hp_pct":-0.05}', 16)
on conflict (id) do update set name = excluded.name, role = excluded.role, blurb = excluded.blurb, effects = excluded.effects, sort = excluded.sort;

-- specializations
insert into public.subclasses (id, class, name, description, sort, role) values
('gravelord', 'necromancer', 'Gravelord', 'A small army of bones: more raised dead, raised faster, and orders that make every one of them hit harder.', 1, 'bonelord'),
('lichborn', 'necromancer', 'Lichborn', 'Half way to a lich already: frost and shadow spells, a phylactery that keeps you alive, and a cold that slows everything near you.', 2, 'bonelord'),
('fleshweaver', 'necromancer', 'Fleshweaver', 'Stitched horrors: big, slow abominations that soak blows for you, and corpses that burst when you are done with them.', 3, 'bonelord'),
('wraithbinder', 'necromancer', 'Wraithbinder', 'Bound spirits: wraiths that drink the strength of the foe, wails that freeze it, and a body that half belongs to the other side.', 4, 'bonelord'),
('deathknight', 'necromancer', 'Deathknight', 'Scythe in hand, dead at your back: shadow-touched blows at close range that feed on what they cut.', 5, 'bonelord'),
('pestilent', 'necromancer', 'Pestilent', 'Pure plague: every spell adds Blight, and a foe with six stacks is already dead, it just has not noticed.', 6, 'plaguebringer'),
('sanguinist', 'necromancer', 'Sanguinist', 'Blood magic: spells paid for in your own health that hit far harder than mana could buy, and drain it all back.', 7, 'plaguebringer'),
('rotcaller', 'necromancer', 'Rotcaller', 'Swarms and rot: flies, rats and worse that chew while Blight spreads. The bodies they leave make more of them.', 8, 'plaguebringer'),
('hexdoctor', 'necromancer', 'Hexdoctor', 'Curses and fetishes: weaken it, sicken it, stop it in its tracks, and then call in the debt.', 9, 'plaguebringer'),
('soulreaver', 'necromancer', 'Soulreaver', 'The reaper: scythe sweeps that rot what they cut, and finishing blows that tear the soul out with the life.', 10, 'plaguebringer'),
('ursine', 'druid', 'Ursine', 'The great bear: a body that blows bounce off, mauls that stagger, and a roar that makes everything nearby hit softer.', 1, 'wildshaper'),
('packrunner', 'druid', 'Packrunner', 'The wolf: fast bites, bleeding wounds and a howl that brings the pack. Lots of crits, not much armor.', 2, 'wildshaper'),
('thunderhoof', 'druid', 'Thunderhoof', 'The storm stag: charges that crack like thunder, antlers wreathed in lightning, and stuns that come one after another.', 3, 'wildshaper'),
('moonfang', 'druid', 'Moonfang', 'Bear and wolf in turn: shift often and each shape leaves you something for the next. Strongest under a full moon.', 4, 'wildshaper'),
('feralbond', 'druid', 'Feralbond', 'Beast friend: an animal companion fights beside you, and the two of you hunt as one, in skin or in fur.', 5, 'wildshaper'),
('ancient', 'druid', 'Ancient', 'The walking tree: Tree form for good, thorny bark that hurts whatever hits it, and a body that heals itself every turn.', 6, 'grovewarden'),
('bloomcaller', 'druid', 'Bloomcaller', 'The healer of the grove: healing over time on the whole party, flowers that shield, and a spring that brings anyone back.', 7, 'grovewarden'),
('thornweaver', 'druid', 'Thornweaver', 'Bramble and briar: roots that hold, thorns that bleed it slowly, and a wall of briars between it and you.', 8, 'grovewarden'),
('stormwarden', 'druid', 'Stormwarden', 'The weather itself: lightning, hail and wind called down from a clear sky. The grove''s damage dealer.', 9, 'grovewarden'),
('sporemother', 'druid', 'Sporemother', 'The fungal deep: mushroom servants, poison spores that weaken, and rot that heals you as it feeds on the foe.', 10, 'grovewarden'),
('warchanter', 'bard', 'Warchanter', 'War songs: the party hits harder every turn you sing, and you hit hardest of all.', 1, 'skald'),
('battledrummer', 'bard', 'Battledrummer', 'The drum: a beat that stuns, shakes and keeps the party in step. Fewer big hits, far more control.', 2, 'skald'),
('lorekeeper', 'bard', 'Lorekeeper', 'The sagas: long songs that build to enormous Finales. Patient, and very hard to stop once the song is going.', 3, 'skald'),
('bladesinger', 'bard', 'Bladesinger', 'The dancing blade: the lute is also a weapon, and the song keeps your feet moving. Many quick hits, many dodges.', 4, 'skald'),
('hearthsinger', 'bard', 'Hearthsinger', 'Songs of home: shields, healing and courage for the whole party. A support bard who can still swing a lute.', 5, 'skald'),
('enchanter', 'bard', 'Enchanter', 'Charm: a voice it cannot refuse. Songs that make it forget to attack, and commands it is happy to obey.', 6, 'trickster'),
('dissonant', 'bard', 'Dissonant', 'Wrong notes on purpose: sound that cuts, screeches that keep cutting, and a crescendo that shatters.', 7, 'trickster'),
('mummer', 'bard', 'Mummer', 'Illusions and masks: doubles that take the blow, smoke that hides you, and a show it watches instead of fighting.', 8, 'trickster'),
('jester', 'bard', 'Jester', 'The fool with a knife: dirty tricks, lucky crits and jokes at its expense that end with it on the floor.', 9, 'trickster'),
('siren', 'bard', 'Siren', 'The song from the rocks: lure it in, drink its life, and drown it in sound. Drains and weakening, little armor.', 10, 'trickster')
on conflict (id) do update set name = excluded.name, description = excluded.description, sort = excluded.sort, role = excluded.role;

-- class and specialization skills
insert into public.skills (id, class, name, description, min_level, cooldown, sort, scope, subclass, kind, mana, unlock_gold, tome, mult, hits, crit, stun, heal_pct, mana_pct, weak_pct, weak_turns, exec_below, exec_mult, dot_pct, dot_turns, guard, drain_pct, shield_pct, skill_points, dmg_type, summon, party, buff_k, buff_add, buff_turns, role, fx) values
('grave_bolt', 'necromancer', 'Grave Bolt', 'A bolt of cold grave-light. 160% shadow damage.', 1, 4, 1, 'class', null, 'magic', 12, 0, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('raise_dead', 'necromancer', 'Raise Dead', 'A corpse sits up and goes to work. Risen Corpse fights for you: 45% of your spell attack every turn for 5 turns.', 5, 5, 5, 'class', null, 'support', 15, 197, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.45, 5, false, 0, 0, 1, 'shadow', 'Risen Corpse', false, null, 0, 0, null, '{}'),
('blood_pact', 'necromancer', 'Blood Pact', 'Pay in blood, be paid in power. Costs 10% of your health as well as mana. You recover 35% of mana.', 10, 6, 10, 'class', null, 'support', 15, 597, false, 0, 1, false, false, 0, 0.35, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{"hp_cost":0.1}'),
('withering_touch', 'necromancer', 'Withering Touch', 'Its strength drains out through your hand. 130% shadow damage. The foe hits 25% softer for 2 turns. Adds a stack of Blight (10% of your spell attack per stack every turn, up to 6).', 15, 5, 15, 'class', null, 'magic', 30, 1142, false, 1.3, 1, false, false, 0, 0, 0.25, 2, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{"blight":0.1}'),
('corpse_explosion', 'necromancer', 'Corpse Explosion', 'Your own dead, used one last time. 220% shadow damage. +60% if you have raised dead; they are torn apart by it.', 22, 6, 22, 'class', null, 'magic', 35, 2108, false, 2.2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{"detonate":0.6}'),
('bone_prison', 'necromancer', 'Bone Prison', 'Ribs burst from the ground around it. 140% shadow damage. The foe misses its next attack. You gain a shield of 20% of max HP.', 30, 8, 30, 'class', null, 'magic', 55, 3463, true, 1.4, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.2, 2, 'shadow', null, false, null, 0, 0, null, '{}'),
('deaths_embrace', 'necromancer', 'Death''s Embrace', 'Hold it close until it stops moving. 300% shadow damage. You drain 50% of the damage as HP.', 38, 9, 38, 'class', null, 'magic', 70, 5055, true, 3, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.5, 0, 2, 'shadow', null, false, null, 0, 0, null, '{}'),
('skeletal_hand', null, 'Skeletal Hand', 'A hand of bone grabs from below. 150% shadow damage.', 20, 4, 120, 'subclass', 'gravelord', 'magic', 15, 1810, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('raise_skeleton_warrior', null, 'Raise Skeleton Warrior', 'Sword, shield, and no fear left. Skeleton Warrior fights for you: 60% of your spell attack every turn for 5 turns.', 22, 5, 122, 'subclass', 'gravelord', 'support', 25, 2108, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.6, 5, false, 0, 0, 1, 'shadow', 'Skeleton Warrior', false, null, 0, 0, null, '{}'),
('rally_the_dead', null, 'Rally the Dead', 'Your dead stand straighter. You gain a shield of 15% of max HP. You hit 25% harder for 3 turns.', 24, 5, 124, 'subclass', 'gravelord', 'support', 25, 2423, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.15, 1, 'shadow', null, false, 'atk', 0.25, 3, null, '{}'),
('raise_bone_giant', null, 'Raise Bone Giant', 'Twenty skeletons, one shape. Bone Giant fights for you: 100% of your spell attack every turn for 5 turns.', 27, 7, 127, 'subclass', 'gravelord', 'support', 40, 2926, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 1, 5, false, 0, 0, 2, 'shadow', 'Bone Giant', false, null, 0, 0, null, '{}'),
('bone_volley', null, 'Bone Volley', 'A storm of sharpened ribs. 4 hits of 80% shadow.', 30, 6, 130, 'subclass', 'gravelord', 'magic', 40, 3463, false, 0.8, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('march_of_bones', null, 'March of Bones', 'The dead march, and the ground shakes. Bone Phalanx fights for you: 80% of your spell attack every turn for 6 turns. You hit 15% harder for 3 turns.', 33, 7, 133, 'subclass', 'gravelord', 'support', 45, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.8, 6, false, 0, 0, 1, 'shadow', 'Bone Phalanx', false, 'atk', 0.15, 3, null, '{}'),
('grave_tide', null, 'Grave Tide', 'Every grave nearby opens at once. 260% shadow damage. +40% if you have raised dead; they are torn apart by it. The foe misses its next attack.', 36, 8, 136, 'subclass', 'gravelord', 'magic', 55, 4636, true, 2.6, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"detonate":0.4}'),
('army_of_the_damned', null, 'Army of the Damned', 'Your last order: everything. Damned Host fights for you: 140% of your spell attack every turn for 6 turns. You heal 15% of max HP.', 40, 9, 140, 'subclass', 'gravelord', 'support', 70, 5488, true, 0, 1, false, false, 0.15, 0, 0, 0, 0, 0, 1.4, 6, false, 0, 0, 2, 'shadow', 'Damned Host', false, null, 0, 0, null, '{}'),
('frost_bolt_of_the_lich', null, 'Frost Bolt of the Lich', 'A bolt from a hand that is no longer warm. 160% frost damage.', 20, 4, 120, 'subclass', 'lichborn', 'magic', 15, 1810, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'frost', null, false, null, 0, 0, null, '{}'),
('phylactery_ward', null, 'Phylactery Ward', 'Part of you is kept somewhere safe. You heal 10% of max HP. You gain a shield of 35% of max HP.', 22, 5, 122, 'subclass', 'lichborn', 'support', 25, 2108, false, 0, 1, false, false, 0.1, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.35, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('deathchill', null, 'Deathchill', 'Cold that settles into the joints. 150% frost damage. The foe hits 30% softer for 3 turns.', 24, 5, 124, 'subclass', 'lichborn', 'magic', 25, 2423, false, 1.5, 1, false, false, 0, 0, 0.3, 3, 0, 0, 0, 0, false, 0, 0, 1, 'frost', null, false, null, 0, 0, null, '{}'),
('raise_frost_wraith', null, 'Raise Frost Wraith', 'A wraith of rime and hate. Frost Wraith fights for you: 80% of your spell attack every turn for 5 turns.', 27, 7, 127, 'subclass', 'lichborn', 'support', 40, 2926, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.8, 5, false, 0, 0, 2, 'frost', 'Frost Wraith', false, null, 0, 0, null, '{}'),
('lich_touch', null, 'Lich Touch', 'A touch that takes the warmth out of it. 240% shadow damage. You drain 30% of the damage as HP.', 30, 6, 130, 'subclass', 'lichborn', 'magic', 40, 3463, false, 2.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.3, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('glacial_tomb', null, 'Glacial Tomb', 'It freezes where it stands. 200% frost damage. The foe misses its next attack.', 33, 7, 133, 'subclass', 'lichborn', 'magic', 45, 4034, false, 2, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'frost', null, false, null, 0, 0, null, '{}'),
('undeath', null, 'Undeath', 'Death is a door you have learned to hold shut. You heal 30% of max HP. You gain a shield of 30% of max HP. You get +20% to every resistance for 3 turns.', 36, 8, 136, 'subclass', 'lichborn', 'support', 55, 4636, true, 0, 1, false, false, 0.3, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.3, 2, 'shadow', null, false, 'ward', 0.2, 3, null, '{}'),
('remorseless_winter', null, 'Remorseless Winter', 'Winter, all of it, at once. 3 hits of 160% frost. The foe hits 25% softer for 2 turns.', 40, 9, 140, 'subclass', 'lichborn', 'magic', 70, 5488, true, 1.6, 3, false, false, 0, 0, 0.25, 2, 0, 0, 0, 0, false, 0, 0, 2, 'frost', null, false, null, 0, 0, null, '{}'),
('flesh_hook', null, 'Flesh Hook', 'A hook of sinew, thrown and pulled. 140% shadow damage. The foe hits 15% softer for 2 turns.', 20, 4, 120, 'subclass', 'fleshweaver', 'magic', 15, 1810, false, 1.4, 1, false, false, 0, 0, 0.15, 2, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('stitch_abomination', null, 'Stitch Abomination', 'Too many arms, and all of them angry. Abomination fights for you: 70% of your spell attack every turn for 6 turns. You gain a shield of 20% of max HP.', 22, 5, 122, 'subclass', 'fleshweaver', 'support', 25, 2108, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.7, 6, false, 0, 0.2, 1, 'shadow', 'Abomination', false, null, 0, 0, null, '{}'),
('meat_shield', null, 'Meat Shield', 'Something big stands in front of you. You defend this turn. You gain a shield of 40% of max HP.', 24, 5, 124, 'subclass', 'fleshweaver', 'support', 25, 2423, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.4, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('bile_burst', null, 'Bile Burst', 'Your creation splits, on purpose. 240% poison damage. +80% if you have raised dead; they are torn apart by it.', 27, 7, 127, 'subclass', 'fleshweaver', 'magic', 40, 2926, true, 2.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'poison', null, false, null, 0, 0, null, '{"detonate":0.8}'),
('flesh_golem', null, 'Flesh Golem', 'A golem of meat and iron stitches. Flesh Golem fights for you: 100% of your spell attack every turn for 6 turns.', 30, 6, 130, 'subclass', 'fleshweaver', 'support', 40, 3463, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 1, 6, false, 0, 0, 1, 'shadow', 'Flesh Golem', false, null, 0, 0, null, '{}'),
('sew_wounds', null, 'Sew Wounds', 'Needle and thread, quickly. You heal 30% of max HP. You gain a shield of 15% of max HP.', 33, 7, 133, 'subclass', 'fleshweaver', 'support', 45, 4034, false, 0, 1, false, false, 0.3, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.15, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('gore_storm', null, 'Gore Storm', 'It rains, and it is not water. 4 hits of 100% shadow. +50% if you have raised dead; they are torn apart by it.', 36, 8, 136, 'subclass', 'fleshweaver', 'magic', 55, 4636, true, 1, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"detonate":0.5}'),
('masterpiece', null, 'Masterpiece', 'Your finest work stands up. Colossus of Flesh fights for you: 160% of your spell attack every turn for 6 turns. You gain a shield of 30% of max HP.', 40, 9, 140, 'subclass', 'fleshweaver', 'support', 70, 5488, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 1.6, 6, false, 0, 0.3, 2, 'shadow', 'Colossus of Flesh', false, null, 0, 0, null, '{}'),
('wail', null, 'Wail', 'A scream from somewhere else. 130% shadow damage. The foe hits 20% softer for 2 turns.', 20, 4, 120, 'subclass', 'wraithbinder', 'magic', 15, 1810, false, 1.3, 1, false, false, 0, 0, 0.2, 2, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('bind_wraith', null, 'Bind Wraith', 'A wraith on a short chain. Bound Wraith fights for you: 60% of your spell attack every turn for 5 turns.', 22, 5, 122, 'subclass', 'wraithbinder', 'support', 25, 2108, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.6, 5, false, 0, 0, 1, 'shadow', 'Bound Wraith', false, null, 0, 0, null, '{}'),
('spirit_leech', null, 'Spirit Leech', 'The wraiths drink, and so do you. 180% shadow damage. You drain 40% of the damage as HP.', 24, 5, 124, 'subclass', 'wraithbinder', 'magic', 25, 2423, false, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.4, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('phase_out', null, 'Phase Out', 'Half of you steps out of the world. You defend this turn. You heal 15% of max HP. You gain a shield of 25% of max HP.', 27, 7, 127, 'subclass', 'wraithbinder', 'support', 40, 2926, true, 0, 1, false, false, 0.15, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.25, 2, 'shadow', null, false, null, 0, 0, null, '{}'),
('haunt', null, 'Haunt', 'It will not sleep tonight. 120% shadow damage. Then 80% more every turn for 4 turns.', 30, 6, 130, 'subclass', 'wraithbinder', 'magic', 40, 3463, false, 1.2, 1, false, false, 0, 0, 0, 0, 0, 0, 0.8, 4, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('banshee', null, 'Banshee', 'Her wail breaks hearts and shields. The foe hits 20% softer for 3 turns. Banshee fights for you: 90% of your spell attack every turn for 5 turns.', 33, 7, 133, 'subclass', 'wraithbinder', 'support', 45, 4034, false, 0, 1, false, false, 0, 0, 0.2, 3, 0, 0, 0.9, 5, false, 0, 0, 1, 'shadow', 'Banshee', false, null, 0, 0, null, '{}'),
('soul_cage', null, 'Soul Cage', 'Its soul, in your hand. 260% shadow damage. The foe misses its next attack. You drain 20% of the damage as HP.', 36, 8, 136, 'subclass', 'wraithbinder', 'magic', 55, 4636, true, 2.6, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.2, 0, 2, 'shadow', null, false, null, 0, 0, null, '{}'),
('night_of_wraiths', null, 'Night of Wraiths', 'Every chain breaks at once. 6 hits of 90% shadow. You drain 25% of the damage as HP.', 40, 9, 140, 'subclass', 'wraithbinder', 'magic', 70, 5488, true, 0.9, 6, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.25, 0, 2, 'shadow', null, false, null, 0, 0, null, '{}'),
('reaping_cut', null, 'Reaping Cut', 'The scythe, wide and low. 150% shadow damage. You drain 15% of the damage as HP.', 20, 4, 120, 'subclass', 'deathknight', 'physical', 15, 1810, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.15, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('death_grip', null, 'Death Grip', 'Pulled onto the blade. 130% shadow damage. The foe misses its next attack.', 22, 5, 122, 'subclass', 'deathknight', 'physical', 25, 2108, false, 1.3, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('unholy_armor', null, 'Unholy Armor', 'Black plate, colder than iron. You gain a shield of 35% of max HP. You hit 15% harder for 3 turns.', 24, 5, 124, 'subclass', 'deathknight', 'support', 25, 2423, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.35, 1, 'shadow', null, false, 'atk', 0.15, 3, null, '{}'),
('raise_death_steed', null, 'Raise Death Steed', 'A dead horse that does not tire. Death Steed fights for you: 70% of your spell attack every turn for 5 turns.', 27, 7, 127, 'subclass', 'deathknight', 'support', 40, 2926, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.7, 5, false, 0, 0, 2, 'shadow', 'Death Steed', false, null, 0, 0, null, '{}'),
('obliterate', null, 'Obliterate', 'Two cuts, both meant to finish it. 2 hits of 160% shadow. You drain 20% of the damage as HP.', 30, 6, 130, 'subclass', 'deathknight', 'physical', 40, 3463, false, 1.6, 2, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.2, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('death_strike', null, 'Death Strike', 'Heal from the wound you open. 240% shadow damage. You drain 45% of the damage as HP.', 33, 7, 133, 'subclass', 'deathknight', 'physical', 45, 4034, false, 2.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.45, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('army_at_the_gate', null, 'Army at the Gate', 'Your dead ride with you. Dead Riders fights for you: 100% of your spell attack every turn for 5 turns. You hit 20% harder for 3 turns.', 36, 8, 136, 'subclass', 'deathknight', 'support', 55, 4636, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 1, 5, false, 0, 0, 2, 'shadow', 'Dead Riders', false, 'atk', 0.2, 3, null, '{}'),
('final_harvest', null, 'Final Harvest', 'Six times your power on a foe under 35% HP. 300% shadow damage. 6x on a foe under 35% HP. You drain 30% of the damage as HP.', 40, 9, 140, 'subclass', 'deathknight', 'physical', 70, 5488, true, 3, 1, false, false, 0, 0, 0, 0, 0.35, 6, 0, 0, false, 0.3, 0, 2, 'shadow', null, false, null, 0, 0, null, '{}'),
('infect', null, 'Infect', 'A cough in its direction. 110% poison damage. Adds a stack of Blight (12% of your spell attack per stack every turn, up to 6).', 20, 4, 120, 'subclass', 'pestilent', 'magic', 15, 1810, false, 1.1, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'poison', null, false, null, 0, 0, null, '{"blight":0.12}'),
('pox', null, 'Pox', 'Boils, then fever. 100% poison damage. Then 50% more every turn for 3 turns. Adds a stack of Blight (12% of your spell attack per stack every turn, up to 6).', 22, 5, 122, 'subclass', 'pestilent', 'magic', 25, 2108, false, 1, 1, false, false, 0, 0, 0, 0, 0, 0, 0.5, 3, false, 0, 0, 1, 'poison', null, false, null, 0, 0, null, '{"blight":0.12}'),
('fever_dream', null, 'Fever Dream', 'It burns from the inside. 140% poison damage. The foe hits 25% softer for 3 turns. Adds a stack of Blight (12% of your spell attack per stack every turn, up to 6).', 24, 5, 124, 'subclass', 'pestilent', 'magic', 25, 2423, false, 1.4, 1, false, false, 0, 0, 0.25, 3, 0, 0, 0, 0, false, 0, 0, 1, 'poison', null, false, null, 0, 0, null, '{"blight":0.12}'),
('epidemic', null, 'Epidemic', 'Everything it touches catches it too. 4 hits of 70% poison. Adds a stack of Blight (15% of your spell attack per stack every turn, up to 6).', 27, 7, 127, 'subclass', 'pestilent', 'magic', 40, 2926, true, 0.7, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'poison', null, false, null, 0, 0, null, '{"blight":0.15}'),
('quarantine', null, 'Quarantine', 'Keep your distance from your own work. You heal 10% of max HP. You gain a shield of 30% of max HP.', 30, 6, 130, 'subclass', 'pestilent', 'support', 40, 3463, false, 0, 1, false, false, 0.1, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.3, 1, 'poison', null, false, null, 0, 0, null, '{}'),
('black_death', null, 'Black Death', 'The worst kind. 220% poison damage. Then 80% more every turn for 4 turns. Adds a stack of Blight (15% of your spell attack per stack every turn, up to 6).', 33, 7, 133, 'subclass', 'pestilent', 'magic', 45, 4034, false, 2.2, 1, false, false, 0, 0, 0, 0, 0, 0, 0.8, 4, false, 0, 0, 1, 'poison', null, false, null, 0, 0, null, '{"blight":0.15}'),
('plague_lord', null, 'Plague Lord', 'The sickness answers to you. You heal 15% of max HP. You hit 30% harder for 4 turns.', 36, 8, 136, 'subclass', 'pestilent', 'support', 55, 4636, true, 0, 1, false, false, 0.15, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'poison', null, false, 'atk', 0.3, 4, null, '{}'),
('end_of_all_things', null, 'End of All Things', 'Eight times your power on a foe under 30% HP. 280% poison damage. 8x on a foe under 30% HP. Adds a stack of Blight (15% of your spell attack per stack every turn, up to 6).', 40, 9, 140, 'subclass', 'pestilent', 'magic', 70, 5488, true, 2.8, 1, false, false, 0, 0, 0, 0, 0.3, 8, 0, 0, false, 0, 0, 2, 'poison', null, false, null, 0, 0, null, '{"blight":0.15}'),
('blood_bolt', null, 'Blood Bolt', 'A bolt of your own blood, sharpened. Costs 5% of your health as well as mana. 200% shadow damage.', 20, 4, 120, 'subclass', 'sanguinist', 'magic', 15, 1810, false, 2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{"hp_cost":0.05}'),
('hemorrhage', null, 'Hemorrhage', 'Every vein it has opens. 120% shadow damage. Then 70% more every turn for 3 turns. You drain 20% of the damage as HP.', 22, 5, 122, 'subclass', 'sanguinist', 'magic', 25, 2108, false, 1.2, 1, false, false, 0, 0, 0, 0, 0, 0, 0.7, 3, false, 0.2, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('crimson_pact', null, 'Crimson Pact', 'Blood for strength, at a good rate. Costs 10% of your health as well as mana. You recover 25% of mana. You hit 30% harder for 3 turns.', 24, 5, 124, 'subclass', 'sanguinist', 'support', 15, 2423, false, 0, 1, false, false, 0, 0.25, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, 'atk', 0.3, 3, null, '{"hp_cost":0.1}'),
('blood_boil', null, 'Blood Boil', 'Its blood boils in its veins. Costs 8% of your health as well as mana. 280% fire damage.', 27, 7, 127, 'subclass', 'sanguinist', 'magic', 40, 2926, true, 2.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'fire', null, false, null, 0, 0, null, '{"hp_cost":0.08}'),
('transfuse', null, 'Transfuse', 'Take it back with interest. 180% shadow damage. You drain 60% of the damage as HP.', 30, 6, 130, 'subclass', 'sanguinist', 'magic', 40, 3463, false, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.6, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('exsanguinate', null, 'Exsanguinate', 'Drain it dry. 4 hits of 100% shadow. You drain 35% of the damage as HP.', 33, 7, 133, 'subclass', 'sanguinist', 'magic', 45, 4034, false, 1, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.35, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('blood_moon', null, 'Blood Moon', 'The moon is red tonight, and so are you. You heal 25% of max HP. You get +25% critical hit chance for 3 turns.', 36, 8, 136, 'subclass', 'sanguinist', 'support', 55, 4636, true, 0, 1, false, false, 0.25, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, 'crit', 0.25, 3, null, '{}'),
('heartburst', null, 'Heartburst', 'Pay half of what you have. It pays the rest. Costs 15% of your health as well as mana. 500% shadow damage. You drain 30% of the damage as HP.', 40, 9, 140, 'subclass', 'sanguinist', 'magic', 70, 5488, true, 5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.3, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"hp_cost":0.15}'),
('fly_swarm', null, 'Fly Swarm', 'A black cloud, buzzing. Fly Swarm fights for you: 45% of your spell attack every turn for 4 turns. Adds a stack of Blight (8% of your spell attack per stack every turn, up to 6).', 20, 4, 120, 'subclass', 'rotcaller', 'support', 15, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.45, 4, false, 0, 0, 1, 'poison', 'Fly Swarm', false, null, 0, 0, null, '{"blight":0.08}'),
('rot_bite', null, 'Rot Bite', 'Teeth from the dark. 150% poison damage. Adds a stack of Blight (10% of your spell attack per stack every turn, up to 6).', 22, 5, 122, 'subclass', 'rotcaller', 'magic', 25, 2108, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'poison', null, false, null, 0, 0, null, '{"blight":0.1}'),
('plague_rats', null, 'Plague Rats', 'Hundreds of them. Plague Rats fights for you: 60% of your spell attack every turn for 5 turns. Adds a stack of Blight (8% of your spell attack per stack every turn, up to 6).', 24, 5, 124, 'subclass', 'rotcaller', 'support', 25, 2423, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.6, 5, false, 0, 0, 1, 'poison', 'Plague Rats', false, null, 0, 0, null, '{"blight":0.08}'),
('carrion_feast', null, 'Carrion Feast', 'The swarm feeds, and so do you. 160% poison damage. +50% if you have raised dead; they are torn apart by it. You drain 30% of the damage as HP.', 27, 7, 127, 'subclass', 'rotcaller', 'magic', 40, 2926, true, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.3, 0, 2, 'poison', null, false, null, 0, 0, null, '{"detonate":0.5}'),
('maggot_mass', null, 'Maggot Mass', 'Something wriggles under your skin and closes the wound. You heal 25% of max HP. You gain a shield of 15% of max HP.', 30, 6, 130, 'subclass', 'rotcaller', 'support', 40, 3463, false, 0, 1, false, false, 0.25, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.15, 1, 'poison', null, false, null, 0, 0, null, '{}'),
('locust_cloud', null, 'Locust Cloud', 'Day turns to night. 5 hits of 70% poison. Adds a stack of Blight (12% of your spell attack per stack every turn, up to 6).', 33, 7, 133, 'subclass', 'rotcaller', 'magic', 45, 4034, false, 0.7, 5, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'poison', null, false, null, 0, 0, null, '{"blight":0.12}'),
('rot_colossus', null, 'Rot Colossus', 'The swarm takes one great shape. Rot Colossus fights for you: 120% of your spell attack every turn for 6 turns. Adds a stack of Blight (10% of your spell attack per stack every turn, up to 6).', 36, 8, 136, 'subclass', 'rotcaller', 'support', 55, 4636, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 1.2, 6, false, 0, 0, 2, 'poison', 'Rot Colossus', false, null, 0, 0, null, '{"blight":0.1}'),
('devour', null, 'Devour', 'Nothing left but bones. 320% poison damage. +60% if you have raised dead; they are torn apart by it. You drain 30% of the damage as HP.', 40, 9, 140, 'subclass', 'rotcaller', 'magic', 70, 5488, true, 3.2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.3, 0, 2, 'poison', null, false, null, 0, 0, null, '{"detonate":0.6}'),
('pin_curse', null, 'Pin Curse', 'A pin through a little doll. 130% shadow damage. The foe hits 20% softer for 2 turns.', 20, 4, 120, 'subclass', 'hexdoctor', 'magic', 15, 1810, false, 1.3, 1, false, false, 0, 0, 0.2, 2, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('hex_of_brittle_bones', null, 'Hex of Brittle Bones', 'Its bones go soft. 100% shadow damage. The foe hits 35% softer for 3 turns. Adds a stack of Blight (10% of your spell attack per stack every turn, up to 6).', 22, 5, 122, 'subclass', 'hexdoctor', 'magic', 25, 2108, false, 1, 1, false, false, 0, 0, 0.35, 3, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{"blight":0.1}'),
('juju_ward', null, 'Juju Ward', 'Feathers, teeth and good luck. You gain a shield of 30% of max HP. You get +15% to every resistance for 3 turns.', 24, 5, 124, 'subclass', 'hexdoctor', 'support', 25, 2423, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.3, 1, 'shadow', null, false, 'ward', 0.15, 3, null, '{}'),
('paralysing_hex', null, 'Paralysing Hex', 'It forgets how to move. 160% shadow damage. The foe misses its next attack. Adds a stack of Blight (10% of your spell attack per stack every turn, up to 6).', 27, 7, 127, 'subclass', 'hexdoctor', 'magic', 40, 2926, true, 1.6, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"blight":0.1}'),
('witch_doctor', null, 'Witch Doctor', 'Strange medicine, but it works. You heal 30% of max HP. You recover 15% of mana.', 30, 6, 130, 'subclass', 'hexdoctor', 'support', 40, 3463, false, 0, 1, false, false, 0.3, 0.15, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('call_the_debt', null, 'Call the Debt', 'Every curse comes due. 200% shadow damage. 4x on a foe under 40% HP.', 33, 7, 133, 'subclass', 'hexdoctor', 'magic', 45, 4034, false, 2, 1, false, false, 0, 0, 0, 0, 0.4, 4, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('grand_hex', null, 'Grand Hex', 'The worst curse you know. 220% shadow damage. The foe misses its next attack. The foe hits 35% softer for 3 turns.', 36, 8, 136, 'subclass', 'hexdoctor', 'magic', 55, 4636, true, 2.2, 1, false, true, 0, 0, 0.35, 3, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{}'),
('death_sentence', null, 'Death Sentence', 'Signed and sealed: seven times your power on a foe under 35% HP. 320% shadow damage. 7x on a foe under 35% HP. Adds a stack of Blight (12% of your spell attack per stack every turn, up to 6).', 40, 9, 140, 'subclass', 'hexdoctor', 'magic', 70, 5488, true, 3.2, 1, false, false, 0, 0, 0, 0, 0.35, 7, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"blight":0.12}'),
('rotting_sweep', null, 'Rotting Sweep', 'A sweep of the scythe that leaves rot behind. 140% poison damage. Adds a stack of Blight (10% of your spell attack per stack every turn, up to 6).', 20, 4, 120, 'subclass', 'soulreaver', 'physical', 15, 1810, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'poison', null, false, null, 0, 0, null, '{"blight":0.1}'),
('soul_hook', null, 'Soul Hook', 'The blade catches something that is not flesh. 160% shadow damage. You drain 25% of the damage as HP.', 22, 5, 122, 'subclass', 'soulreaver', 'physical', 25, 2108, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.25, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('reaper_stance', null, 'Reaper Stance', 'Stand like the end of things. You gain a shield of 20% of max HP. You get +20% critical hit chance for 3 turns.', 24, 5, 124, 'subclass', 'soulreaver', 'support', 25, 2423, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.2, 1, 'shadow', null, false, 'crit', 0.2, 3, null, '{}'),
('harvest', null, 'Harvest', 'Three wide cuts. 3 hits of 90% shadow. Adds a stack of Blight (10% of your spell attack per stack every turn, up to 6).', 27, 7, 127, 'subclass', 'soulreaver', 'physical', 40, 2926, true, 0.9, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"blight":0.1}'),
('tear_the_soul', null, 'Tear the Soul', 'Out it comes. 220% shadow damage. The foe hits 30% softer for 2 turns. You drain 20% of the damage as HP.', 30, 6, 130, 'subclass', 'soulreaver', 'physical', 40, 3463, false, 2.2, 1, false, false, 0, 0, 0.3, 2, 0, 0, 0, 0, false, 0.2, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('grim_cleave', null, 'Grim Cleave', 'Heavy, final, unhurried. 280% shadow damage.', 33, 7, 133, 'subclass', 'soulreaver', 'physical', 45, 4034, false, 2.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0, null, '{}'),
('reaper_of_souls', null, 'Reaper of Souls', 'Five times your power on a foe under 40% HP. 220% shadow damage. 5x on a foe under 40% HP. You drain 30% of the damage as HP.', 36, 8, 136, 'subclass', 'soulreaver', 'physical', 55, 4636, true, 2.2, 1, false, false, 0, 0, 0, 0, 0.4, 5, 0, 0, false, 0.3, 0, 2, 'shadow', null, false, null, 0, 0, null, '{}'),
('last_rites', null, 'Last Rites', 'Four cuts, and the fourth is the last one it feels. 4 hits of 150% shadow. Adds a stack of Blight (12% of your spell attack per stack every turn, up to 6). You drain 25% of the damage as HP.', 40, 9, 140, 'subclass', 'soulreaver', 'physical', 70, 5488, true, 1.5, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.25, 0, 2, 'shadow', null, false, null, 0, 0, null, '{"blight":0.12}'),
('thornlash', 'druid', 'Thornlash', 'A whip of living thorn. 160% poison damage.', 1, 4, 1, 'class', null, 'magic', 12, 0, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'poison', null, false, null, 0, 0, null, '{}'),
('bear_form', 'druid', 'Bear Form', 'You become the bear. Shift into Bear form. You gain a shield of 20% of max HP.', 5, 5, 5, 'class', null, 'support', 15, 197, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.2, 1, 'physical', null, false, null, 0, 0, null, '{"form":"bear"}'),
('rejuvenation', 'druid', 'Rejuvenation', 'Green light, slow and sure. You heal 8% of max HP. Regrowth: heal 6% at the end of each turn for 4 turns.', 10, 6, 10, 'class', null, 'support', 25, 597, false, 0, 1, false, false, 0.08, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"hot":[0.06,4]}'),
('wolf_form', 'druid', 'Wolf Form', 'You become the wolf. Shift into Wolf form. You get +15% critical hit chance for 3 turns.', 15, 5, 15, 'class', null, 'support', 18, 1142, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, 'crit', 0.15, 3, null, '{"form":"wolf"}'),
('entangling_roots', 'druid', 'Entangling Roots', 'The ground holds it. 130% poison damage. The foe misses its next attack. The foe hits 15% softer for 2 turns.', 22, 6, 22, 'class', null, 'magic', 35, 2108, false, 1.3, 1, false, true, 0, 0, 0.15, 2, 0, 0, 0, 0, false, 0, 0, 1, 'poison', null, false, null, 0, 0, null, '{}'),
('moonfire', 'druid', 'Moonfire', 'Silver fire that keeps burning. 220% arcane damage. Then 60% more every turn for 3 turns.', 30, 8, 30, 'class', null, 'magic', 55, 3463, true, 2.2, 1, false, false, 0, 0, 0, 0, 0, 0, 0.6, 3, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{}'),
('wrath_of_the_wild', 'druid', 'Wrath of the Wild', 'The sky takes your side. 3 hits of 140% lightning.', 38, 9, 38, 'class', null, 'magic', 70, 5055, true, 1.4, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'lightning', null, false, null, 0, 0, null, '{}'),
('bear_maul', null, 'Bear Maul', 'Both paws, all the weight. Shift into Bear form. 160% damage.', 20, 4, 120, 'subclass', 'ursine', 'physical', 15, 1810, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"form":"bear"}'),
('thick_fur', null, 'Thick Fur', 'Fur like a winter coat of mail. Shift into Bear form. You defend this turn. You gain a shield of 35% of max HP.', 22, 5, 122, 'subclass', 'ursine', 'support', 25, 2108, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.35, 1, 'physical', null, false, null, 0, 0, null, '{"form":"bear"}'),
('swipe', null, 'Swipe', 'A swipe that knocks it sideways. 140% damage. The foe misses its next attack.', 24, 5, 124, 'subclass', 'ursine', 'physical', 25, 2423, false, 1.4, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('demoralizing_roar', null, 'Demoralizing Roar', 'Nothing wants to fight a bear. 120% damage. The foe hits 35% softer for 3 turns.', 27, 7, 127, 'subclass', 'ursine', 'physical', 40, 2926, true, 1.2, 1, false, false, 0, 0, 0.35, 3, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('frenzied_regeneration', null, 'Frenzied Regeneration', 'Wounds close as fast as they open. You heal 30% of max HP. Regrowth: heal 5% at the end of each turn for 3 turns.', 30, 6, 130, 'subclass', 'ursine', 'support', 40, 3463, false, 0, 1, false, false, 0.3, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"hot":[0.05,3]}'),
('crushing_hug', null, 'Crushing Hug', 'Ribs crack. 240% damage. The foe misses its next attack.', 33, 7, 133, 'subclass', 'ursine', 'physical', 45, 4034, false, 2.4, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('mother_bear', null, 'Mother Bear', 'Nothing gets past you to them. You defend this turn. You and your party gain a shield of 40% of max HP.', 36, 8, 136, 'subclass', 'ursine', 'support', 55, 4636, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.4, 2, 'physical', null, true, null, 0, 0, null, '{}'),
('avalanche_of_fur', null, 'Avalanche of Fur', 'A ton of angry bear. 2 hits of 200%. The foe hits 30% softer for 2 turns.', 40, 9, 140, 'subclass', 'ursine', 'physical', 70, 5488, true, 2, 2, false, false, 0, 0, 0.3, 2, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('snap', null, 'Snap', 'Two quick bites. Shift into Wolf form. 2 hits of 80%.', 20, 4, 120, 'subclass', 'packrunner', 'physical', 15, 1810, false, 0.8, 2, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"form":"wolf"}'),
('hock_bite', null, 'Hock Bite', 'Go for the back of the leg. 130% damage. The foe hits 25% softer for 2 turns.', 22, 5, 122, 'subclass', 'packrunner', 'physical', 25, 2108, false, 1.3, 1, false, false, 0, 0, 0.25, 2, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('call_the_pack', null, 'Call the Pack', 'Grey shapes come out of the trees. Wolf Pack fights for you: 60% of your spell attack every turn for 4 turns.', 24, 5, 124, 'subclass', 'packrunner', 'support', 25, 2423, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.6, 4, false, 0, 0, 1, 'physical', 'Wolf Pack', false, null, 0, 0, null, '{}'),
('lunge', null, 'Lunge', 'Straight for the throat. 220% damage. Always a critical hit.', 27, 7, 127, 'subclass', 'packrunner', 'physical', 40, 2926, true, 2.2, 1, true, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('blood_in_the_water', null, 'Blood in the Water', 'The pack smells it. You heal 10% of max HP. You get +25% critical hit chance for 3 turns.', 30, 6, 130, 'subclass', 'packrunner', 'support', 40, 3463, false, 0, 1, false, false, 0.1, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, 'crit', 0.25, 3, null, '{}'),
('savage_rend', null, 'Savage Rend', 'Four bites that leave it bleeding. 4 hits of 80%. Then 50% more every turn for 3 turns.', 33, 7, 133, 'subclass', 'packrunner', 'physical', 45, 4034, false, 0.8, 4, false, false, 0, 0, 0, 0, 0, 0, 0.5, 3, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('moon_howl', null, 'Moon Howl', 'The whole pack hunts with you. You and your party hit 30% harder for 4 turns.', 36, 8, 136, 'subclass', 'packrunner', 'support', 33, 4636, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, true, 'atk', 0.3, 4, null, '{}'),
('pack_kill', null, 'Pack Kill', 'Six times your power on a foe under 35% HP. 260% damage. 6x on a foe under 35% HP.', 40, 9, 140, 'subclass', 'packrunner', 'physical', 70, 5488, true, 2.6, 1, false, false, 0, 0, 0, 0, 0.35, 6, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('antler_charge', null, 'Antler Charge', 'Head down, straight in. Shift into Wolf form. 150% lightning damage.', 20, 4, 120, 'subclass', 'thunderhoof', 'physical', 15, 1810, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'lightning', null, false, null, 0, 0, null, '{"form":"wolf"}'),
('thunder_stomp', null, 'Thunder Stomp', 'The ground jumps. 140% lightning damage. The foe misses its next attack.', 22, 5, 122, 'subclass', 'thunderhoof', 'physical', 25, 2108, false, 1.4, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'lightning', null, false, null, 0, 0, null, '{}'),
('static_coat', null, 'Static Coat', 'Your fur crackles. You gain a shield of 25% of max HP. You hit 15% harder for 3 turns.', 24, 5, 124, 'subclass', 'thunderhoof', 'support', 25, 2423, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.25, 1, 'lightning', null, false, 'atk', 0.15, 3, null, '{}'),
('storm_gallop', null, 'Storm Gallop', 'Three passes, each one a thunderclap. 3 hits of 90% lightning.', 27, 7, 127, 'subclass', 'thunderhoof', 'physical', 40, 2926, true, 0.9, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'lightning', null, false, null, 0, 0, null, '{}'),
('rolling_lightning', null, 'Rolling Lightning', 'A ball of light that rolls into it. 240% lightning damage.', 30, 6, 130, 'subclass', 'thunderhoof', 'magic', 40, 3463, false, 2.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'lightning', null, false, null, 0, 0, null, '{}'),
('stags_thunderclap', null, 'Stag''s Thunderclap', 'Deafening. 200% lightning damage. The foe misses its next attack. The foe hits 20% softer for 2 turns.', 33, 7, 133, 'subclass', 'thunderhoof', 'physical', 45, 4034, false, 2, 1, false, true, 0, 0, 0.2, 2, 0, 0, 0, 0, false, 0, 0, 1, 'lightning', null, false, null, 0, 0, null, '{}'),
('stormborn', null, 'Stormborn', 'The storm is in your blood. You heal 20% of max HP. You get +25% critical hit chance for 4 turns.', 36, 8, 136, 'subclass', 'thunderhoof', 'support', 55, 4636, true, 0, 1, false, false, 0.2, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'lightning', null, false, 'crit', 0.25, 4, null, '{}'),
('skybreaker', null, 'Skybreaker', 'The sky splits, and you come down with it. 400% lightning damage. The foe misses its next attack.', 40, 9, 140, 'subclass', 'thunderhoof', 'physical', 70, 5488, true, 4, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'lightning', null, false, null, 0, 0, null, '{}'),
('moonbite', null, 'Moonbite', 'Teeth that shine silver. Shift into Wolf form. 150% arcane damage.', 20, 4, 120, 'subclass', 'moonfang', 'physical', 15, 1810, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"form":"wolf"}'),
('lunar_hide', null, 'Lunar Hide', 'Silver fur, hard as plate. Shift into Bear form. You heal 10% of max HP. You gain a shield of 30% of max HP.', 22, 5, 122, 'subclass', 'moonfang', 'support', 25, 2108, false, 0, 1, false, false, 0.1, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.3, 1, 'arcane', null, false, null, 0, 0, null, '{"form":"bear"}'),
('silver_claws', null, 'Silver Claws', 'Three silver strokes. 3 hits of 90% arcane.', 24, 5, 124, 'subclass', 'moonfang', 'physical', 25, 2423, false, 0.9, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('eclipse', null, 'Eclipse', 'For a moment, both at once. You gain a shield of 20% of max HP. You hit 25% harder for 3 turns.', 27, 7, 127, 'subclass', 'moonfang', 'support', 40, 2926, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.2, 2, 'arcane', null, false, 'atk', 0.25, 3, null, '{}'),
('moonrage', null, 'Moonrage', 'The moon is full. 240% arcane damage. You drain 25% of the damage as HP.', 30, 6, 130, 'subclass', 'moonfang', 'physical', 40, 3463, false, 2.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.25, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('tidal_pull', null, 'Tidal Pull', 'It staggers like the tide. 180% arcane damage. The foe misses its next attack.', 33, 7, 133, 'subclass', 'moonfang', 'physical', 45, 4034, false, 1.8, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('full_moon', null, 'Full Moon', 'All of it, silver and wild. You heal 25% of max HP. You get +30% critical hit chance for 4 turns.', 36, 8, 136, 'subclass', 'moonfang', 'support', 55, 4636, true, 0, 1, false, false, 0.25, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, 'crit', 0.3, 4, null, '{}'),
('lunar_frenzy', null, 'Lunar Frenzy', 'Six silver bites. 6 hits of 80% arcane. You drain 20% of the damage as HP.', 40, 9, 140, 'subclass', 'moonfang', 'physical', 70, 5488, true, 0.8, 6, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.2, 0, 2, 'arcane', null, false, null, 0, 0, null, '{}'),
('call_companion', null, 'Call Companion', 'Your old friend comes out of the brush. Wild Companion fights for you: 60% of your spell attack every turn for 6 turns.', 20, 4, 120, 'subclass', 'feralbond', 'support', 15, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.6, 6, false, 0, 0, 1, 'physical', 'Wild Companion', false, null, 0, 0, null, '{}'),
('coordinated_strike', null, 'Coordinated Strike', 'You and your friend, together. 160% damage.', 22, 5, 122, 'subclass', 'feralbond', 'physical', 25, 2108, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('mend_beast', null, 'Mend Beast', 'You tend to each other. You heal 20% of max HP. Regrowth: heal 4% at the end of each turn for 3 turns.', 24, 5, 124, 'subclass', 'feralbond', 'support', 25, 2423, false, 0, 1, false, false, 0.2, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"hot":[0.04,3]}'),
('call_the_boar', null, 'Call the Boar', 'A great boar, tusks first. Great Boar fights for you: 80% of your spell attack every turn for 5 turns.', 27, 7, 127, 'subclass', 'feralbond', 'support', 40, 2926, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.8, 5, false, 0, 0, 2, 'physical', 'Great Boar', false, null, 0, 0, null, '{}'),
('feral_leap', null, 'Feral Leap', 'Both of you, at once. Shift into Wolf form. 220% damage. The foe misses its next attack.', 30, 6, 130, 'subclass', 'feralbond', 'physical', 40, 3463, false, 2.2, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"form":"wolf"}'),
('kinship', null, 'Kinship', 'The wild takes care of its own. You gain a shield of 20% of max HP. You hit 25% harder for 4 turns.', 33, 7, 133, 'subclass', 'feralbond', 'support', 45, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.2, 1, 'physical', null, false, 'atk', 0.25, 4, null, '{}'),
('call_the_great_elk', null, 'Call the Great Elk', 'Antlers like a tree. Great Elk fights for you: 120% of your spell attack every turn for 6 turns.', 36, 8, 136, 'subclass', 'feralbond', 'support', 55, 4636, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 1.2, 6, false, 0, 0, 2, 'physical', 'Great Elk', false, null, 0, 0, null, '{}'),
('wild_stampede', null, 'Wild Stampede', 'Every animal in the wood, at a run. 5 hits of 100%. The foe misses its next attack.', 40, 9, 140, 'subclass', 'feralbond', 'physical', 70, 5488, true, 1, 5, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('barkskin', null, 'Barkskin', 'Bark, thick as a shield. Shift into Tree form. You gain a shield of 35% of max HP.', 20, 4, 120, 'subclass', 'ancient', 'support', 15, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.35, 1, 'physical', null, false, null, 0, 0, null, '{"form":"tree"}'),
('branch_slam', null, 'Branch Slam', 'A branch the size of a beam. 200% damage.', 22, 5, 122, 'subclass', 'ancient', 'physical', 25, 2108, false, 2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('root_grip', null, 'Root Grip', 'Roots around its legs. 150% damage. The foe misses its next attack.', 24, 5, 124, 'subclass', 'ancient', 'physical', 25, 2423, false, 1.5, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('sap_flow', null, 'Sap Flow', 'Sap rises and closes the wounds. You heal 15% of max HP. Regrowth: heal 6% at the end of each turn for 4 turns.', 27, 7, 127, 'subclass', 'ancient', 'support', 40, 2926, true, 0, 1, false, false, 0.15, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"hot":[0.06,4]}'),
('splinter_burst', null, 'Splinter Burst', 'A shower of hard splinters. 4 hits of 100%. The foe hits 20% softer for 2 turns.', 30, 6, 130, 'subclass', 'ancient', 'physical', 40, 3463, false, 1, 4, false, false, 0, 0, 0.2, 2, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('thousand_years', null, 'Thousand Years', 'You have seen worse than this. You defend this turn. You gain a shield of 40% of max HP. You get +20% to every resistance for 3 turns.', 33, 7, 133, 'subclass', 'ancient', 'support', 45, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.4, 1, 'physical', null, false, 'ward', 0.2, 3, null, '{}'),
('crushing_roots', null, 'Crushing Roots', 'The roots squeeze. 350% damage. The foe misses its next attack.', 36, 8, 136, 'subclass', 'ancient', 'physical', 55, 4636, true, 3.5, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('world_tree', null, 'World Tree', 'For a moment you are the oldest tree in the world. You and your party heal 35% of max HP. You and your party gain a shield of 35% of max HP. Regrowth: you and your party heal 5% at the end of each turn for 4 turns.', 40, 9, 140, 'subclass', 'ancient', 'support', 70, 5488, true, 0, 1, false, false, 0.35, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.35, 2, 'arcane', null, true, null, 0, 0, null, '{"hot":[0.05,4]}'),
('overgrowth', null, 'Overgrowth', 'Green spreads over all of you. You and your party heal 10% of max HP. Regrowth: you and your party heal 5% at the end of each turn for 4 turns.', 20, 4, 120, 'subclass', 'bloomcaller', 'support', 15, 1810, false, 0, 1, false, false, 0.1, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, true, null, 0, 0, null, '{"hot":[0.05,4]}'),
('pollen_burst', null, 'Pollen Burst', 'Golden dust that stings it. 140% arcane damage. The foe hits 15% softer for 2 turns.', 22, 5, 122, 'subclass', 'bloomcaller', 'magic', 25, 2108, false, 1.4, 1, false, false, 0, 0, 0.15, 2, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('petal_shield', null, 'Petal Shield', 'Petals harden around your friends. You and your party gain a shield of 30% of max HP.', 24, 5, 124, 'subclass', 'bloomcaller', 'support', 25, 2423, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.3, 1, 'arcane', null, true, null, 0, 0, null, '{}'),
('swiftmend', null, 'Swiftmend', 'One great breath of spring. You and your party heal 30% of max HP.', 27, 7, 127, 'subclass', 'bloomcaller', 'support', 40, 2926, true, 0, 1, false, false, 0.3, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, true, null, 0, 0, null, '{}'),
('nectar', null, 'Nectar', 'Sweet, and full of mana. You and your party heal 10% of max HP. You and your party recover 25% of mana.', 30, 6, 130, 'subclass', 'bloomcaller', 'support', 40, 3463, false, 0, 1, false, false, 0.1, 0.25, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, true, null, 0, 0, null, '{}'),
('tranquility', null, 'Tranquility', 'A long, still healing. You and your party heal 20% of max HP. Regrowth: you and your party heal 8% at the end of each turn for 4 turns.', 33, 7, 133, 'subclass', 'bloomcaller', 'support', 45, 4034, false, 0, 1, false, false, 0.2, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, true, null, 0, 0, null, '{"hot":[0.08,4]}'),
('thorned_rose', null, 'Thorned Rose', 'Beautiful, and it bites. 240% poison damage. Then 60% more every turn for 3 turns.', 36, 8, 136, 'subclass', 'bloomcaller', 'magic', 55, 4636, true, 2.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0.6, 3, false, 0, 0, 2, 'poison', null, false, null, 0, 0, null, '{}'),
('eternal_spring', null, 'Eternal Spring', 'Winter ends. You and your party heal 40% of max HP. You and your party gain a shield of 25% of max HP. You and your party recover 15% of mana.', 40, 9, 140, 'subclass', 'bloomcaller', 'support', 70, 5488, true, 0, 1, false, false, 0.4, 0.15, 0, 0, 0, 0, 0, 0, false, 0, 0.25, 2, 'arcane', null, true, null, 0, 0, null, '{}'),
('bramble_lash', null, 'Bramble Lash', 'Thorns tear and stay in. 120% poison damage. Then 40% more every turn for 3 turns.', 20, 4, 120, 'subclass', 'thornweaver', 'magic', 15, 1810, false, 1.2, 1, false, false, 0, 0, 0, 0, 0, 0, 0.4, 3, false, 0, 0, 1, 'poison', null, false, null, 0, 0, null, '{}'),
('snaring_briars', null, 'Snaring Briars', 'It is caught. 120% poison damage. The foe misses its next attack.', 22, 5, 122, 'subclass', 'thornweaver', 'magic', 25, 2108, false, 1.2, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'poison', null, false, null, 0, 0, null, '{}'),
('briar_wall', null, 'Briar Wall', 'A wall of thorns grows between you. You defend this turn. You gain a shield of 35% of max HP.', 24, 5, 124, 'subclass', 'thornweaver', 'support', 25, 2423, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.35, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('thorn_volley', null, 'Thorn Volley', 'Thorns, thrown like darts. 4 hits of 80% poison.', 27, 7, 127, 'subclass', 'thornweaver', 'magic', 40, 2926, true, 0.8, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'poison', null, false, null, 0, 0, null, '{}'),
('choking_vines', null, 'Choking Vines', 'Vines around its throat, tight. 160% poison damage. The foe hits 30% softer for 3 turns. Then 50% more every turn for 3 turns.', 30, 6, 130, 'subclass', 'thornweaver', 'magic', 40, 3463, false, 1.6, 1, false, false, 0, 0, 0.3, 3, 0, 0, 0.5, 3, false, 0, 0, 1, 'poison', null, false, null, 0, 0, null, '{}'),
('thicket', null, 'Thicket', 'A thicket grows around you. You and your party gain a shield of 30% of max HP. You and your party get +15% to every resistance for 3 turns.', 33, 7, 133, 'subclass', 'thornweaver', 'support', 45, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.3, 1, 'physical', null, true, 'ward', 0.15, 3, null, '{}'),
('iron_thorns', null, 'Iron Thorns', 'Thorns as hard as nails. 260% poison damage. Then 80% more every turn for 3 turns.', 36, 8, 136, 'subclass', 'thornweaver', 'magic', 55, 4636, true, 2.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0.8, 3, false, 0, 0, 2, 'poison', null, false, null, 0, 0, null, '{}'),
('briar_king', null, 'Briar King', 'The bramble swallows it. 240% poison damage. The foe misses its next attack. Then 100% more every turn for 4 turns.', 40, 9, 140, 'subclass', 'thornweaver', 'magic', 70, 5488, true, 2.4, 1, false, true, 0, 0, 0, 0, 0, 0, 1, 4, false, 0, 0, 2, 'poison', null, false, null, 0, 0, null, '{}'),
('lightning_strike', null, 'Lightning Strike', 'Out of a clear sky. 170% lightning damage.', 20, 4, 120, 'subclass', 'stormwarden', 'magic', 15, 1810, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'lightning', null, false, null, 0, 0, null, '{}'),
('hail', null, 'Hail', 'Hailstones as big as eggs. 3 hits of 80% frost.', 22, 5, 122, 'subclass', 'stormwarden', 'magic', 25, 2108, false, 0.8, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'frost', null, false, null, 0, 0, null, '{}'),
('gale', null, 'Gale', 'The wind knocks it flat. 140% lightning damage. The foe misses its next attack.', 24, 5, 124, 'subclass', 'stormwarden', 'magic', 25, 2423, false, 1.4, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'lightning', null, false, null, 0, 0, null, '{}'),
('calm_before', null, 'Calm Before', 'The air goes still. You gain a shield of 20% of max HP. You recover 35% of mana.', 27, 7, 127, 'subclass', 'stormwarden', 'support', 40, 2926, true, 0, 1, false, false, 0, 0.35, 0, 0, 0, 0, 0, 0, false, 0, 0.2, 2, 'arcane', null, false, null, 0, 0, null, '{}'),
('forked_sky', null, 'Forked Sky', 'It jumps, and jumps again. 4 hits of 90% lightning.', 30, 6, 130, 'subclass', 'stormwarden', 'magic', 40, 3463, false, 0.9, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'lightning', null, false, null, 0, 0, null, '{}'),
('tornado', null, 'Tornado', 'It is lifted and dropped. 260% lightning damage. The foe misses its next attack.', 33, 7, 133, 'subclass', 'stormwarden', 'magic', 45, 4034, false, 2.6, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'lightning', null, false, null, 0, 0, null, '{}'),
('still_eye', null, 'Still Eye', 'Quiet, in the middle of it all. You heal 20% of max HP. You get +25% critical hit chance for 4 turns.', 36, 8, 136, 'subclass', 'stormwarden', 'support', 55, 4636, true, 0, 1, false, false, 0.2, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, 'crit', 0.25, 4, null, '{}'),
('grove_tempest', null, 'Grove Tempest', 'The whole storm at once. 3 hits of 200% lightning.', 40, 9, 140, 'subclass', 'stormwarden', 'magic', 70, 5488, true, 2, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'lightning', null, false, null, 0, 0, null, '{}'),
('grey_spores', null, 'Grey Spores', 'A puff of grey spores. 110% poison damage. Then 50% more every turn for 3 turns.', 20, 4, 120, 'subclass', 'sporemother', 'magic', 15, 1810, false, 1.1, 1, false, false, 0, 0, 0, 0, 0, 0, 0.5, 3, false, 0, 0, 1, 'poison', null, false, null, 0, 0, null, '{}'),
('grow_shroomling', null, 'Grow Shroomling', 'A little mushroom man, with a spear. Shroomling fights for you: 50% of your spell attack every turn for 5 turns.', 22, 5, 122, 'subclass', 'sporemother', 'support', 25, 2108, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.5, 5, false, 0, 0, 1, 'poison', 'Shroomling', false, null, 0, 0, null, '{}'),
('mycelial_mend', null, 'Mycelial Mend', 'The network under the soil closes your wounds. You heal 15% of max HP. Regrowth: heal 5% at the end of each turn for 4 turns.', 24, 5, 124, 'subclass', 'sporemother', 'support', 25, 2423, false, 0, 1, false, false, 0.15, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"hot":[0.05,4]}'),
('sleep_spores', null, 'Sleep Spores', 'It yawns. 120% poison damage. The foe misses its next attack. The foe hits 20% softer for 2 turns.', 27, 7, 127, 'subclass', 'sporemother', 'magic', 40, 2926, true, 1.2, 1, false, true, 0, 0, 0.2, 2, 0, 0, 0, 0, false, 0, 0, 2, 'poison', null, false, null, 0, 0, null, '{}'),
('fungal_drain', null, 'Fungal Drain', 'Rot feeds you. 180% poison damage. You drain 35% of the damage as HP.', 30, 6, 130, 'subclass', 'sporemother', 'magic', 40, 3463, false, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.35, 0, 1, 'poison', null, false, null, 0, 0, null, '{}'),
('grow_toadstool_giant', null, 'Grow Toadstool Giant', 'A mushroom taller than a house. Toadstool Giant fights for you: 90% of your spell attack every turn for 6 turns.', 33, 7, 133, 'subclass', 'sporemother', 'support', 45, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.9, 6, false, 0, 0, 1, 'poison', 'Toadstool Giant', false, null, 0, 0, null, '{}'),
('puffball_storm', null, 'Puffball Storm', 'Pop, pop, pop. 5 hits of 80% poison. Then 40% more every turn for 3 turns.', 36, 8, 136, 'subclass', 'sporemother', 'magic', 55, 4636, true, 0.8, 5, false, false, 0, 0, 0, 0, 0, 0, 0.4, 3, false, 0, 0, 2, 'poison', null, false, null, 0, 0, null, '{}'),
('mother_of_mould', null, 'Mother of Mould', 'Everything rots, and everything grows. 240% poison damage. Then 100% more every turn for 4 turns. You and your party heal 20% of max HP.', 40, 9, 140, 'subclass', 'sporemother', 'magic', 70, 5488, true, 2.4, 1, false, false, 0.2, 0, 0, 0, 0, 0, 1, 4, false, 0, 0, 2, 'poison', null, true, null, 0, 0, null, '{}'),
('sharp_chord', 'bard', 'Sharp Chord', 'One chord, struck hard. 160% arcane damage.', 1, 4, 1, 'class', null, 'physical', 12, 0, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('ballad_of_courage', 'bard', 'Ballad of Courage', 'A song that makes everyone braver. Song: plays every turn until you start another or end it with a Finale; each turn your party hits 7% harder, 20% stronger per Crescendo (max 5).', 5, 5, 5, 'class', null, 'support', 15, 197, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"song":{"atk":0.065}}'),
('discord', 'bard', 'Discord', 'A note that sets its teeth on edge. 130% arcane damage. The foe hits 20% softer for 2 turns.', 10, 6, 10, 'class', null, 'physical', 25, 597, false, 1.3, 1, false, false, 0, 0, 0.2, 2, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('song_of_rest', 'bard', 'Song of Rest', 'A soft song between blows. You heal 5% of max HP. Song: plays every turn until you start another or end it with a Finale; each turn your party heals 4%, 20% stronger per Crescendo (max 5).', 15, 5, 15, 'class', null, 'support', 30, 1142, false, 0, 1, false, false, 0.05, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"song":{"heal":0.039}}'),
('grand_finale', 'bard', 'Grand Finale', 'The big ending. 220% arcane damage. Finale: ends your song, +30% per Crescendo.', 22, 6, 22, 'class', null, 'physical', 35, 2108, false, 2.2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"finale":true}'),
('thunderous_chord', 'bard', 'Thunderous Chord', 'Loud enough to knock it over. 160% lightning damage. The foe misses its next attack.', 30, 8, 30, 'class', null, 'physical', 55, 3463, true, 1.6, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'lightning', null, false, null, 0, 0, null, '{}'),
('encore', 'bard', 'Encore', 'One more time, with feeling. 3 hits of 90% arcane. Finale: ends your song, +30% per Crescendo. It also leaves: your party heals 8%.', 38, 9, 38, 'class', null, 'physical', 70, 5055, true, 0.9, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"finale":{"heal":0.08}}'),
('stomp_and_shout', null, 'Stomp and Shout', 'Feet down, voice up. 150% damage.', 20, 4, 120, 'subclass', 'warchanter', 'physical', 15, 1810, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('song_of_blades', null, 'Song of Blades', 'Steel rings in time with you. Song: plays every turn until you start another or end it with a Finale; each turn your party hits 9% harder, +3% critical hit chance for your party, 20% stronger per Crescendo (max 5).', 22, 5, 122, 'subclass', 'warchanter', 'support', 25, 2108, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"song":{"atk":0.091,"crit":0.026}}'),
('skalds_battle_cry', null, 'Skald''s Battle Cry', 'A shout that carries. You and your party hit 20% harder for 3 turns.', 24, 5, 124, 'subclass', 'warchanter', 'support', 15, 2423, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, true, 'atk', 0.2, 3, null, '{}'),
('chorus_of_steel', null, 'Chorus of Steel', 'Three blows in time with the chorus. 3 hits of 90%.', 27, 7, 127, 'subclass', 'warchanter', 'physical', 40, 2926, true, 0.9, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('bloodsong', null, 'Bloodsong', 'Your song, and its blood. 220% damage. You drain 25% of the damage as HP.', 30, 6, 130, 'subclass', 'warchanter', 'physical', 40, 3463, false, 2.2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.25, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('anthem_of_victory', null, 'Anthem of Victory', 'Everyone knows the words. Song: plays every turn until you start another or end it with a Finale; each turn your party hits 10% harder, your party heals 3%, 20% stronger per Crescendo (max 5).', 33, 7, 133, 'subclass', 'warchanter', 'support', 45, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"song":{"atk":0.104,"heal":0.026}}'),
('last_verse', null, 'Last Verse', 'The verse where the hero wins. 280% damage. Finale: ends your song, +30% per Crescendo. It also leaves: your party hits 15% harder.', 36, 8, 136, 'subclass', 'warchanter', 'physical', 55, 4636, true, 2.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"finale":{"atk":0.15}}'),
('song_of_the_slain', null, 'Song of the Slain', 'Seven times your power on a foe under 30% HP. 260% damage. 7x on a foe under 30% HP. Finale: ends your song, +30% per Crescendo.', 40, 9, 140, 'subclass', 'warchanter', 'physical', 70, 5488, true, 2.6, 1, false, false, 0, 0, 0, 0, 0.3, 7, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"finale":true}'),
('drum_strike', null, 'Drum Strike', 'Hit it like a drum. 140% damage. The foe misses its next attack.', 20, 4, 120, 'subclass', 'battledrummer', 'physical', 15, 1810, false, 1.4, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('march_tempo', null, 'March Tempo', 'Everyone in step. Song: plays every turn until you start another or end it with a Finale; each turn +5% critical hit chance for your party, your party gains a 3% shield, 20% stronger per Crescendo (max 5).', 22, 5, 122, 'subclass', 'battledrummer', 'support', 25, 2108, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"song":{"crit":0.052,"shield":0.026}}'),
('booming_beat', null, 'Booming Beat', 'A beat you feel in your chest. 160% damage. The foe hits 25% softer for 2 turns.', 24, 5, 124, 'subclass', 'battledrummer', 'physical', 25, 2423, false, 1.6, 1, false, false, 0, 0, 0.25, 2, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('thunder_drums', null, 'Thunder Drums', 'Four beats, four thunderclaps. 4 hits of 80% lightning.', 27, 7, 127, 'subclass', 'battledrummer', 'physical', 40, 2926, true, 0.8, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'lightning', null, false, null, 0, 0, null, '{}'),
('steady_rhythm', null, 'Steady Rhythm', 'Breathe with the drum. You and your party heal 15% of max HP. You and your party gain a shield of 20% of max HP.', 30, 6, 130, 'subclass', 'battledrummer', 'support', 40, 3463, false, 0, 1, false, false, 0.15, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.2, 1, 'physical', null, true, null, 0, 0, null, '{}'),
('shatter_beat', null, 'Shatter Beat', 'The beat that breaks things. 240% damage. The foe misses its next attack.', 33, 7, 133, 'subclass', 'battledrummer', 'physical', 45, 4034, false, 2.4, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('war_drums', null, 'War Drums', 'Drums of the old wars. Song: plays every turn until you start another or end it with a Finale; each turn your party hits 8% harder, +8% to every resistance for your party, 20% stronger per Crescendo (max 5).', 36, 8, 136, 'subclass', 'battledrummer', 'support', 55, 4636, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"song":{"atk":0.078,"ward":0.078}}'),
('drumroll', null, 'Drumroll', 'Eight beats, then silence. 8 hits of 70%. Finale: ends your song, +30% per Crescendo. It also leaves: your party gains a 15% shield.', 40, 9, 140, 'subclass', 'battledrummer', 'physical', 70, 5488, true, 0.7, 8, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"finale":{"shield":0.15}}'),
('opening_verse', null, 'Opening Verse', 'Every saga starts somewhere. 150% arcane damage.', 20, 4, 120, 'subclass', 'lorekeeper', 'physical', 15, 1810, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('saga_of_heroes', null, 'Saga of Heroes', 'Old heroes walk beside you. Song: plays every turn until you start another or end it with a Finale; each turn your party hits 7% harder, +4% critical hit chance for your party, your party heals 3%, 20% stronger per Crescendo (max 5).', 22, 5, 122, 'subclass', 'lorekeeper', 'support', 25, 2108, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"song":{"atk":0.065,"crit":0.039,"heal":0.026}}'),
('story_time', null, 'Story Time', 'A short tale, a short rest. You heal 20% of max HP. You recover 15% of mana.', 24, 5, 124, 'subclass', 'lorekeeper', 'support', 25, 2423, false, 0, 1, false, false, 0.2, 0.15, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('epic_climax', null, 'Epic Climax', 'The best part. 240% arcane damage. Finale: ends your song, +30% per Crescendo. It also leaves: the foe takes 30% of your attack as arcane.', 27, 7, 127, 'subclass', 'lorekeeper', 'physical', 40, 2926, true, 2.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"finale":{"dmg":0.3,"dt":"arcane"}}'),
('legend_retold', null, 'Legend Retold', 'The legend, told well. You and your party gain a shield of 30% of max HP. You and your party get +20% critical hit chance for 3 turns.', 30, 6, 130, 'subclass', 'lorekeeper', 'support', 40, 3463, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.3, 1, 'arcane', null, true, 'crit', 0.2, 3, null, '{}'),
('dragons_tale', null, 'Dragon''s Tale', 'The part with the dragon. 260% fire damage. Then 60% more every turn for 3 turns.', 33, 7, 133, 'subclass', 'lorekeeper', 'physical', 45, 4034, false, 2.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0.6, 3, false, 0, 0, 1, 'fire', null, false, null, 0, 0, null, '{}'),
('long_saga', null, 'Long Saga', 'A song for a long night. Song: plays every turn until you start another or end it with a Finale; each turn your party hits 9% harder, your party heals 4%, your party recovers 3% mana, 20% stronger per Crescendo (max 5).', 36, 8, 136, 'subclass', 'lorekeeper', 'support', 55, 4636, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"song":{"atk":0.091,"heal":0.039,"mana":0.026}}'),
('the_end', null, 'The End', 'And that was the end of it. 360% arcane damage. Finale: ends your song, +30% per Crescendo. It also leaves: your party hits 10% harder, your party heals 15%.', 40, 9, 140, 'subclass', 'lorekeeper', 'physical', 70, 5488, true, 3.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"finale":{"heal":0.15,"atk":0.1}}'),
('singing_edge', null, 'Singing Edge', 'Two quick strokes. 2 hits of 80%.', 20, 4, 120, 'subclass', 'bladesinger', 'physical', 15, 1810, false, 0.8, 2, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('dance_of_blades', null, 'Dance of Blades', 'Feet moving, blade moving. Song: plays every turn until you start another or end it with a Finale; each turn your party hits 4% harder, +7% critical hit chance for your party, 20% stronger per Crescendo (max 5).', 22, 5, 122, 'subclass', 'bladesinger', 'support', 25, 2108, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"song":{"crit":0.065,"atk":0.039}}'),
('pirouette', null, 'Pirouette', 'Spin, strike, spin away. 140% damage. You gain a shield of 15% of max HP.', 24, 5, 124, 'subclass', 'bladesinger', 'physical', 25, 2423, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.15, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('flourish', null, 'Flourish', 'Five cuts in a flourish. 5 hits of 70%.', 27, 7, 127, 'subclass', 'bladesinger', 'physical', 40, 2926, true, 0.7, 5, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('graceful_step', null, 'Graceful Step', 'You are never where the blow lands. You defend this turn. You heal 15% of max HP. You get +20% critical hit chance for 3 turns.', 30, 6, 130, 'subclass', 'bladesinger', 'support', 40, 3463, false, 0, 1, false, false, 0.15, 0, 0, 0, 0, 0, 0, 0, true, 0, 0, 1, 'physical', null, false, 'crit', 0.2, 3, null, '{}'),
('crescendo_cut', null, 'Crescendo Cut', 'Faster and faster. 4 hits of 100%. Finale: ends your song, +30% per Crescendo.', 33, 7, 133, 'subclass', 'bladesinger', 'physical', 45, 4034, false, 1, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"finale":true}'),
('whirling_song', null, 'Whirling Song', 'Six cuts in a spinning song. 6 hits of 70%. You drain 20% of the damage as HP.', 36, 8, 136, 'subclass', 'bladesinger', 'physical', 55, 4636, true, 0.7, 6, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.2, 0, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('final_bow', null, 'Final Bow', 'A bow, and one last cut. 340% damage. Finale: ends your song, +30% per Crescendo. Always a critical hit.', 40, 9, 140, 'subclass', 'bladesinger', 'physical', 70, 5488, true, 3.4, 1, true, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"finale":true}'),
('hearth_song', null, 'Hearth Song', 'A song from home. Song: plays every turn until you start another or end it with a Finale; each turn your party heals 5%, your party gains a 3% shield, 20% stronger per Crescendo (max 5).', 20, 4, 120, 'subclass', 'hearthsinger', 'support', 15, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"song":{"heal":0.052,"shield":0.026}}'),
('warm_chord', null, 'Warm Chord', 'A warm chord that still stings. 140% arcane damage. You and your party heal 8% of max HP.', 22, 5, 122, 'subclass', 'hearthsinger', 'physical', 25, 2108, false, 1.4, 1, false, false, 0.08, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, true, null, 0, 0, null, '{}'),
('shield_song', null, 'Shield Song', 'A song that stands in front of you. You and your party gain a shield of 30% of max HP.', 24, 5, 124, 'subclass', 'hearthsinger', 'support', 25, 2423, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.3, 1, 'arcane', null, true, null, 0, 0, null, '{}'),
('lullaby_of_home', null, 'Lullaby of Home', 'Rest a moment. You and your party heal 25% of max HP.', 27, 7, 127, 'subclass', 'hearthsinger', 'support', 40, 2926, true, 0, 1, false, false, 0.25, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, true, null, 0, 0, null, '{}'),
('hymn_of_the_hearth', null, 'Hymn of the Hearth', 'Fire, bread, and friends. Song: plays every turn until you start another or end it with a Finale; each turn +7% to every resistance for your party, your party heals 5%, your party recovers 3% mana, 20% stronger per Crescendo (max 5).', 30, 6, 130, 'subclass', 'hearthsinger', 'support', 40, 3463, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"song":{"heal":0.052,"ward":0.065,"mana":0.026}}'),
('homecoming', null, 'Homecoming', 'You will all get home. You and your party heal 30% of max HP. You and your party gain a shield of 20% of max HP.', 33, 7, 133, 'subclass', 'hearthsinger', 'support', 45, 4034, false, 0, 1, false, false, 0.3, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.2, 1, 'arcane', null, true, null, 0, 0, null, '{}'),
('hearthfire', null, 'Hearthfire', 'The hearth answers. 240% fire damage. Finale: ends your song, +30% per Crescendo. It also leaves: your party heals 15%, your party gains a 10% shield.', 36, 8, 136, 'subclass', 'hearthsinger', 'physical', 55, 4636, true, 2.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'fire', null, false, null, 0, 0, null, '{"finale":{"heal":0.15,"shield":0.1}}'),
('song_of_the_long_road_home', null, 'Song of the Long Road Home', 'Everyone sings along. You and your party heal 35% of max HP. You and your party gain a shield of 30% of max HP. You and your party recover 15% of mana.', 40, 9, 140, 'subclass', 'hearthsinger', 'support', 70, 5488, true, 0, 1, false, false, 0.35, 0.15, 0, 0, 0, 0, 0, 0, false, 0, 0.3, 2, 'arcane', null, true, null, 0, 0, null, '{}'),
('sweet_words', null, 'Sweet Words', 'It almost likes you. 120% arcane damage. The foe hits 20% softer for 2 turns.', 20, 4, 120, 'subclass', 'enchanter', 'physical', 15, 1810, false, 1.2, 1, false, false, 0, 0, 0.2, 2, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('siren_song', null, 'Siren Song', 'A song it cannot help listening to. Song: plays every turn until you start another or end it with a Finale; each turn a 16% chance the foe is charmed and misses, 20% stronger per Crescendo (max 5).', 22, 5, 122, 'subclass', 'enchanter', 'support', 25, 2108, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"song":{"charm":0.156}}'),
('beguile', null, 'Beguile', 'It stops to listen. 140% arcane damage. The foe misses its next attack.', 24, 5, 124, 'subclass', 'enchanter', 'physical', 25, 2423, false, 1.4, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('enthral', null, 'Enthral', 'It hangs on every note. 180% arcane damage. The foe hits 30% softer for 3 turns.', 27, 7, 127, 'subclass', 'enchanter', 'physical', 40, 2926, true, 1.8, 1, false, false, 0, 0, 0.3, 3, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{}'),
('fascinate', null, 'Fascinate', 'Look, over there. Song: plays every turn until you start another or end it with a Finale; each turn the foe hits 7% softer, a 20% chance the foe is charmed and misses, 20% stronger per Crescendo (max 5).', 30, 6, 130, 'subclass', 'enchanter', 'support', 40, 3463, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"song":{"charm":0.195,"weak":0.065}}'),
('command', null, 'Command', 'Kneel. 240% arcane damage. The foe misses its next attack.', 33, 7, 133, 'subclass', 'enchanter', 'physical', 45, 4034, false, 2.4, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('heartbreaker', null, 'Heartbreaker', 'It never stood a chance. 260% arcane damage. Finale: ends your song, +30% per Crescendo. It also leaves: the foe hits 15% softer. You drain 30% of the damage as HP.', 36, 8, 136, 'subclass', 'enchanter', 'physical', 55, 4636, true, 2.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.3, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"finale":{"weak":0.15}}'),
('total_enchantment', null, 'Total Enchantment', 'It is yours now. 300% arcane damage. Finale: ends your song, +30% per Crescendo. The foe misses its next attack. The foe hits 35% softer for 3 turns.', 40, 9, 140, 'subclass', 'enchanter', 'physical', 70, 5488, true, 3, 1, false, true, 0, 0, 0.35, 3, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"finale":true}'),
('screech', null, 'Screech', 'A note nobody wanted. 130% arcane damage. Then 40% more every turn for 3 turns.', 20, 4, 120, 'subclass', 'dissonant', 'physical', 15, 1810, false, 1.3, 1, false, false, 0, 0, 0, 0, 0, 0, 0.4, 3, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('cacophony', null, 'Cacophony', 'Every note wrong, all at once. Song: plays every turn until you start another or end it with a Finale; each turn the foe takes 33% of your attack as arcane, 20% stronger per Crescendo (max 5).', 22, 5, 122, 'subclass', 'dissonant', 'support', 25, 2108, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{"song":{"dmg":0.325,"dt":"arcane"}}'),
('shatter_note', null, 'Shatter Note', 'High enough to crack stone. 220% arcane damage.', 24, 5, 124, 'subclass', 'dissonant', 'physical', 25, 2423, false, 2.2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('grating_strings', null, 'Grating Strings', 'Four ugly chords. 4 hits of 80% arcane. The foe hits 15% softer for 2 turns.', 27, 7, 127, 'subclass', 'dissonant', 'physical', 40, 2926, true, 0.8, 4, false, false, 0, 0, 0.15, 2, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{}'),
('feedback', null, 'Feedback', 'It rings, and keeps ringing. 160% lightning damage. Then 70% more every turn for 3 turns.', 30, 6, 130, 'subclass', 'dissonant', 'physical', 40, 3463, false, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0.7, 3, false, 0, 0, 1, 'lightning', null, false, null, 0, 0, null, '{}'),
('sonic_boom', null, 'Sonic Boom', 'Loud enough to stop it in its tracks. 240% arcane damage. The foe misses its next attack.', 33, 7, 133, 'subclass', 'dissonant', 'physical', 45, 4034, false, 2.4, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('wall_of_noise', null, 'Wall of Noise', 'Nothing gets through the noise. Song: plays every turn until you start another or end it with a Finale; each turn the foe takes 39% of your attack as arcane, the foe hits 8% softer, 20% stronger per Crescendo (max 5).', 36, 8, 136, 'subclass', 'dissonant', 'support', 55, 4636, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"song":{"dmg":0.39,"dt":"arcane","weak":0.078}}'),
('brown_note', null, 'Brown Note', 'The worst sound there is. 380% arcane damage. Finale: ends your song, +30% per Crescendo. It also leaves: the foe takes 60% of your attack as arcane.', 40, 9, 140, 'subclass', 'dissonant', 'physical', 70, 5488, true, 3.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"finale":{"dmg":0.6,"dt":"arcane"}}'),
('mask_swap', null, 'Mask Swap', 'Which one is you? You gain a shield of 25% of max HP. You get +15% critical hit chance for 2 turns.', 20, 4, 120, 'subclass', 'mummer', 'support', 15, 1810, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.25, 1, 'arcane', null, false, 'crit', 0.15, 2, null, '{}'),
('phantom_player', null, 'Phantom Player', 'An illusion of you keeps playing. Phantom Player fights for you: 50% of your spell attack every turn for 5 turns.', 22, 5, 122, 'subclass', 'mummer', 'support', 25, 2108, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.5, 5, false, 0, 0, 1, 'arcane', 'Phantom Player', false, null, 0, 0, null, '{}'),
('smoke_and_mirrors', null, 'Smoke and Mirrors', 'Gone in a puff of smoke. You defend this turn. You gain a shield of 30% of max HP.', 24, 5, 124, 'subclass', 'mummer', 'support', 25, 2423, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.3, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('puppet_show', null, 'Puppet Show', 'It watches the puppets, not you. Song: plays every turn until you start another or end it with a Finale; each turn your party gains a 3% shield, a 13% chance the foe is charmed and misses, 20% stronger per Crescendo (max 5).', 27, 7, 127, 'subclass', 'mummer', 'support', 40, 2926, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0, null, '{"song":{"charm":0.13,"shield":0.026}}'),
('mirror_strike', null, 'Mirror Strike', 'Three of you strike at once. 3 hits of 90% arcane.', 30, 6, 130, 'subclass', 'mummer', 'physical', 40, 3463, false, 0.9, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('troupe', null, 'Troupe', 'A whole troupe of illusions. Phantom Troupe fights for you: 90% of your spell attack every turn for 5 turns. You gain a shield of 15% of max HP.', 33, 7, 133, 'subclass', 'mummer', 'support', 45, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.9, 5, false, 0, 0.15, 1, 'arcane', 'Phantom Troupe', false, null, 0, 0, null, '{}'),
('grand_illusion', null, 'Grand Illusion', 'It is not sure what is real any more. 220% arcane damage. The foe misses its next attack. You gain a shield of 20% of max HP.', 36, 8, 136, 'subclass', 'mummer', 'physical', 55, 4636, true, 2.2, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.2, 2, 'arcane', null, false, null, 0, 0, null, '{}'),
('the_show_must_go_on', null, 'The Show Must Go On', 'And it does, with you safe behind the curtain. 280% arcane damage. Finale: ends your song, +30% per Crescendo. You heal 25% of max HP. You gain a shield of 25% of max HP.', 40, 9, 140, 'subclass', 'mummer', 'physical', 70, 5488, true, 2.8, 1, false, false, 0.25, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.25, 2, 'arcane', null, false, null, 0, 0, null, '{"finale":true}'),
('pratfall', null, 'Pratfall', 'You fall over. It falls harder. 130% damage. The foe misses its next attack.', 20, 4, 120, 'subclass', 'jester', 'physical', 15, 1810, false, 1.3, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('juggle_knives', null, 'Juggle Knives', 'Three knives, and they all come down. 3 hits of 90%.', 22, 5, 122, 'subclass', 'jester', 'physical', 25, 2108, false, 0.9, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('fools_luck', null, 'Fool''s Luck', 'Nobody is that lucky. You are. You heal 10% of max HP. You get +30% critical hit chance for 3 turns.', 24, 5, 124, 'subclass', 'jester', 'support', 25, 2423, false, 0, 1, false, false, 0.1, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, 'crit', 0.3, 3, null, '{}'),
('pie_in_the_face', null, 'Pie in the Face', 'It cannot see. 140% damage. The foe hits 35% softer for 2 turns.', 27, 7, 127, 'subclass', 'jester', 'physical', 40, 2926, true, 1.4, 1, false, false, 0, 0, 0.35, 2, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('backflip_stab', null, 'Backflip Stab', 'Over its head and into its back. 220% damage. Always a critical hit.', 30, 6, 130, 'subclass', 'jester', 'physical', 40, 3463, false, 2.2, 1, true, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{}'),
('merry_jig', null, 'Merry Jig', 'A silly dance that somehow helps. Song: plays every turn until you start another or end it with a Finale; each turn +7% critical hit chance for your party, a 8% chance the foe is charmed and misses, 20% stronger per Crescendo (max 5).', 33, 7, 133, 'subclass', 'jester', 'support', 45, 4034, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, null, '{"song":{"crit":0.065,"charm":0.078}}'),
('punchline', null, 'Punchline', 'It finally gets the joke: six times your power on a foe under 35% HP. 260% damage. 6x on a foe under 35% HP. Finale: ends your song, +30% per Crescendo.', 36, 8, 136, 'subclass', 'jester', 'physical', 55, 4636, true, 2.6, 1, false, false, 0, 0, 0, 0, 0.35, 6, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{"finale":true}'),
('last_laugh', null, 'Last Laugh', 'Five stabs, all crits. 5 hits of 90%. Always a critical hit.', 40, 9, 140, 'subclass', 'jester', 'physical', 70, 5488, true, 0.9, 5, true, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0, null, '{}'),
('luring_note', null, 'Luring Note', 'Come closer. 130% arcane damage. You drain 20% of the damage as HP.', 20, 4, 120, 'subclass', 'siren', 'physical', 15, 1810, false, 1.3, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.2, 0, 1, 'arcane', null, false, null, 0, 0, null, '{}'),
('song_of_the_deep', null, 'Song of the Deep', 'Cold water and sweet singing. Song: plays every turn until you start another or end it with a Finale; each turn your party heals 4%, the foe hits 8% softer, 20% stronger per Crescendo (max 5).', 22, 5, 122, 'subclass', 'siren', 'support', 25, 2108, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'frost', null, false, null, 0, 0, null, '{"song":{"weak":0.078,"heal":0.039}}'),
('pull_of_the_tide', null, 'Pull of the Tide', 'It is pulled under. 160% frost damage. The foe misses its next attack.', 24, 5, 124, 'subclass', 'siren', 'physical', 25, 2423, false, 1.6, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'frost', null, false, null, 0, 0, null, '{}'),
('drowning_chord', null, 'Drowning Chord', 'It cannot breathe. 140% frost damage. Then 60% more every turn for 3 turns. You drain 20% of the damage as HP.', 27, 7, 127, 'subclass', 'siren', 'physical', 40, 2926, true, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0.6, 3, false, 0.2, 0, 2, 'frost', null, false, null, 0, 0, null, '{}'),
('tidecall', null, 'Tidecall', 'The sea comes to your side. You heal 25% of max HP. You gain a shield of 20% of max HP.', 30, 6, 130, 'subclass', 'siren', 'support', 40, 3463, false, 0, 1, false, false, 0.25, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.2, 1, 'frost', null, false, null, 0, 0, null, '{}'),
('wreck', null, 'Wreck', 'Onto the rocks. 260% frost damage. You drain 35% of the damage as HP.', 33, 7, 133, 'subclass', 'siren', 'physical', 45, 4034, false, 2.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.35, 0, 1, 'frost', null, false, null, 0, 0, null, '{}'),
('song_of_the_drowned', null, 'Song of the Drowned', 'All the drowned sing with you. Song: plays every turn until you start another or end it with a Finale; each turn your party heals 3%, the foe takes 26% of your attack as frost, the foe hits 10% softer, 20% stronger per Crescendo (max 5).', 36, 8, 136, 'subclass', 'siren', 'support', 55, 4636, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'frost', null, false, null, 0, 0, null, '{"song":{"dmg":0.26,"dt":"frost","weak":0.104,"heal":0.026}}'),
('maelstrom', null, 'Maelstrom', 'The whole sea turns. 4 hits of 120% frost. Finale: ends your song, +30% per Crescendo. You drain 30% of the damage as HP.', 40, 9, 140, 'subclass', 'siren', 'physical', 70, 5488, true, 1.2, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.3, 0, 2, 'frost', null, false, null, 0, 0, null, '{"finale":true}')
on conflict (id) do update set name = excluded.name, description = excluded.description, min_level = excluded.min_level, cooldown = excluded.cooldown, mana = excluded.mana, mult = excluded.mult, hits = excluded.hits, crit = excluded.crit, stun = excluded.stun, heal_pct = excluded.heal_pct, mana_pct = excluded.mana_pct, weak_pct = excluded.weak_pct, weak_turns = excluded.weak_turns, exec_below = excluded.exec_below, exec_mult = excluded.exec_mult, dot_pct = excluded.dot_pct, dot_turns = excluded.dot_turns, guard = excluded.guard, drain_pct = excluded.drain_pct, shield_pct = excluded.shield_pct, dmg_type = excluded.dmg_type, summon = excluded.summon, party = excluded.party, buff_k = excluded.buff_k, buff_add = excluded.buff_add, buff_turns = excluded.buff_turns, fx = excluded.fx;

-- subclass skills
insert into public.skills (id, class, name, description, min_level, cooldown, sort, scope, subclass, kind, mana, unlock_gold, tome, mult, hits, crit, stun, heal_pct, mana_pct, weak_pct, weak_turns, exec_below, exec_mult, dot_pct, dot_turns, guard, drain_pct, shield_pct, skill_points, dmg_type, summon, party, buff_k, buff_add, buff_turns, role, fx) values
('bone_ward', null, 'Bone Ward', 'Splinters of bone close around you. You gain a shield of 30% of max HP. You get +10% to every resistance for 3 turns.', 10, 6, 600, 'role', null, 'support', 20, 597, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.3, 1, 'shadow', null, false, 'ward', 0.1, 3, 'bonelord', '{}'),
('raise_bone_archer', null, 'Raise Bone Archer', 'A skeleton with a bow climbs out of the dirt. Bone Archer fights for you: 50% of your spell attack every turn for 5 turns.', 13, 5, 601, 'role', null, 'support', 20, 909, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.5, 5, false, 0, 0, 1, 'shadow', 'Bone Archer', false, null, 0, 0, 'bonelord', '{}'),
('soul_rend', null, 'Soul Rend', 'Tear a strip off its soul. 180% shadow damage. You drain 20% of the damage as HP.', 16, 6, 602, 'role', null, 'magic', 24, 1267, false, 1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.2, 0, 1, 'shadow', null, false, null, 0, 0, 'bonelord', '{}'),
('raise_grave_knight', null, 'Raise Grave Knight', 'An old knight in rusted mail answers your call. Grave Knight fights for you: 70% of your spell attack every turn for 5 turns. You gain a shield of 10% of max HP.', 19, 8, 603, 'role', null, 'support', 26, 1668, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.7, 5, false, 0, 0.1, 1, 'shadow', 'Grave Knight', false, null, 0, 0, 'bonelord', '{}'),
('plague_touch', null, 'Plague Touch', 'A fingertip of rot. 120% poison damage. Adds a stack of Blight (12% of your spell attack per stack every turn, up to 6).', 10, 6, 604, 'role', null, 'magic', 20, 597, false, 1.2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'poison', null, false, null, 0, 0, 'plaguebringer', '{"blight":0.12}'),
('open_the_vein', null, 'Open the Vein', 'Open a vein and let the power in. Costs 12% of your health as well as mana. You recover 20% of mana. You hit 20% harder for 3 turns.', 13, 5, 605, 'role', null, 'support', 12, 909, false, 0, 1, false, false, 0, 0.2, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, 'atk', 0.2, 3, 'plaguebringer', '{"hp_cost":0.12}'),
('miasma', null, 'Miasma', 'A green fog that clings. 100% poison damage. The foe hits 25% softer for 3 turns. Adds a stack of Blight (10% of your spell attack per stack every turn, up to 6).', 16, 6, 606, 'role', null, 'magic', 24, 1267, false, 1, 1, false, false, 0, 0, 0.25, 3, 0, 0, 0, 0, false, 0, 0, 1, 'poison', null, false, null, 0, 0, 'plaguebringer', '{"blight":0.1}'),
('rot_burst', null, 'Rot Burst', 'Everything soft inside it gives way. 160% poison damage. 3x on a foe under 35% HP. Adds a stack of Blight (10% of your spell attack per stack every turn, up to 6).', 19, 8, 607, 'role', null, 'magic', 26, 1668, false, 1.6, 1, false, false, 0, 0, 0, 0, 0.35, 3, 0, 0, false, 0, 0, 1, 'poison', null, false, null, 0, 0, 'plaguebringer', '{"blight":0.1}'),
('feral_charge', null, 'Feral Charge', 'You land as a wolf. Shift into Wolf form. 150% damage. The foe misses its next attack.', 10, 6, 608, 'role', null, 'physical', 20, 597, false, 1.5, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'wildshaper', '{"form":"wolf"}'),
('ironhide', null, 'Ironhide', 'Your hide thickens into a bear''s. Shift into Bear form. You gain a shield of 30% of max HP. You get +15% to every resistance for 3 turns.', 13, 5, 609, 'role', null, 'support', 20, 909, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.3, 1, 'physical', null, false, 'ward', 0.15, 3, 'wildshaper', '{"form":"bear"}'),
('deep_rend', null, 'Deep Rend', 'Claws, deep. 120% damage. Then 50% more every turn for 3 turns.', 16, 6, 610, 'role', null, 'physical', 24, 1267, false, 1.2, 1, false, false, 0, 0, 0, 0, 0, 0, 0.5, 3, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'wildshaper', '{}'),
('primal_roar', null, 'Primal Roar', 'Every beast in the wood answers. The foe hits 30% softer for 3 turns. You hit 15% harder for 3 turns.', 19, 8, 611, 'role', null, 'support', 16, 1668, false, 0, 1, false, false, 0, 0, 0.3, 3, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, 'atk', 0.15, 3, 'wildshaper', '{}'),
('treant_form', null, 'Treant Form', 'Bark closes over your skin. Shift into Tree form. You gain a shield of 20% of max HP. Regrowth: heal 4% at the end of each turn for 4 turns.', 10, 6, 612, 'role', null, 'support', 20, 597, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.2, 1, 'physical', null, false, null, 0, 0, 'grovewarden', '{"form":"tree","hot":[0.04,4]}'),
('lifebloom', null, 'Lifebloom', 'A flower opens over every wound. You and your party heal 8% of max HP. Regrowth: you and your party heal 6% at the end of each turn for 4 turns.', 13, 5, 613, 'role', null, 'support', 20, 909, false, 0, 1, false, false, 0.08, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, true, null, 0, 0, 'grovewarden', '{"hot":[0.06,4]}'),
('thorn_barrier', null, 'Thorn Barrier', 'A hedge of thorns grows around your friends. You and your party gain a shield of 25% of max HP.', 16, 6, 614, 'role', null, 'support', 24, 1267, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.25, 1, 'physical', null, true, null, 0, 0, 'grovewarden', '{}'),
('strangling_vines', null, 'Strangling Vines', 'Vines around its throat. 120% poison damage. The foe misses its next attack. Then 30% more every turn for 3 turns.', 19, 8, 615, 'role', null, 'magic', 26, 1668, false, 1.2, 1, false, true, 0, 0, 0, 0, 0, 0, 0.3, 3, false, 0, 0, 1, 'poison', null, false, null, 0, 0, 'grovewarden', '{}'),
('war_chant', null, 'War Chant', 'An old battle song. Song: plays every turn until you start another or end it with a Finale; each turn your party hits 7% harder, 20% stronger per Crescendo (max 5).', 10, 6, 616, 'role', null, 'support', 20, 597, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'skald', '{"song":{"atk":0.065}}'),
('drumbeat', null, 'Drumbeat', 'A steady beat that steadies the line. Song: plays every turn until you start another or end it with a Finale; each turn +7% to every resistance for your party, your party gains a 3% shield, 20% stronger per Crescendo (max 5).', 13, 5, 617, 'role', null, 'support', 20, 909, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'skald', '{"song":{"ward":0.065,"shield":0.026}}'),
('crashing_chord', null, 'Crashing Chord', 'The lute comes down on its head. 180% damage. The foe misses its next attack.', 16, 6, 618, 'role', null, 'physical', 24, 1267, false, 1.8, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0, 'skald', '{}'),
('sagas_end', null, 'Saga''s End', 'The last verse of the saga. 240% arcane damage. Finale: ends your song, +30% per Crescendo.', 19, 8, 619, 'role', null, 'physical', 26, 1668, false, 2.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, 'skald', '{"finale":true}'),
('jeering_ditty', null, 'Jeering Ditty', 'A rude little song about the foe. Song: plays every turn until you start another or end it with a Finale; each turn the foe hits 10% softer, a 5% chance the foe is charmed and misses, 20% stronger per Crescendo (max 5).', 10, 6, 620, 'role', null, 'support', 20, 597, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, 'trickster', '{"song":{"weak":0.104,"charm":0.052}}'),
('vicious_mockery', null, 'Vicious Mockery', 'Words that cut. 140% arcane damage. The foe hits 25% softer for 2 turns.', 13, 5, 621, 'role', null, 'physical', 20, 909, false, 1.4, 1, false, false, 0, 0, 0.25, 2, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, 'trickster', '{}'),
('dazzle', null, 'Dazzle', 'A flash of light and colour. 120% arcane damage. The foe misses its next attack.', 16, 6, 622, 'role', null, 'physical', 24, 1267, false, 1.2, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, 'trickster', '{}'),
('curtain_call', null, 'Curtain Call', 'Take a bow. It falls over. 220% arcane damage. Finale: ends your song, +30% per Crescendo. It also leaves: the foe takes 40% of your attack as arcane, the foe hits 10% softer.', 19, 8, 623, 'role', null, 'physical', 26, 1668, false, 2.2, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0, 'trickster', '{"finale":{"dmg":0.4,"dt":"arcane","weak":0.1}}')
on conflict (id) do update set name = excluded.name, description = excluded.description, min_level = excluded.min_level, cooldown = excluded.cooldown, mana = excluded.mana, mult = excluded.mult, hits = excluded.hits, crit = excluded.crit, stun = excluded.stun, heal_pct = excluded.heal_pct, mana_pct = excluded.mana_pct, weak_pct = excluded.weak_pct, weak_turns = excluded.weak_turns, exec_below = excluded.exec_below, exec_mult = excluded.exec_mult, dot_pct = excluded.dot_pct, dot_turns = excluded.dot_turns, guard = excluded.guard, drain_pct = excluded.drain_pct, shield_pct = excluded.shield_pct, dmg_type = excluded.dmg_type, summon = excluded.summon, party = excluded.party, buff_k = excluded.buff_k, buff_add = excluded.buff_add, buff_turns = excluded.buff_turns, fx = excluded.fx;

-- passive trees (the Monk's wheel, renamed node for node)
insert into public.perks (id, class, subclass_id, branch, tier, sort, kind, name, flavor, effect, per_rank, max_rank, x, y, links, req_subclass, req_level, rule) values
('nc_grave_breath', 'necromancer', null, null, 1, 0, 'root', 'Grave Breath', null, 'spell_pct', 0.01, 1, 0, 0, '{}', null, 1, null),
('nc_bone_dust', 'necromancer', 'gravelord', null, 1, 1, 'minor', 'Bone Dust', null, 'pet', 0.05, 3, 0, -2.3, '{nc_grave_breath}', null, 1, null),
('nc_grave_order', 'necromancer', 'gravelord', null, 1, 2, 'minor', 'Grave Order', null, 'spell_pct', 0.035, 3, 0, -3.3, '{nc_bone_dust,nc_rotting_edge}', null, 1, null),
('nc_drill_sergeant', 'necromancer', 'gravelord', null, 2, 3, 'minor', 'Drill Sergeant', null, 'pet', 0.05, 3, -0.5, -4.3, '{nc_grave_order}', null, 1, null),
('nc_thick_bones', 'necromancer', 'gravelord', null, 2, 4, 'minor', 'Thick Bones', null, 'hp_pct', 0.035, 3, 0.5, -4.3, '{nc_grave_order}', null, 1, null),
('nc_marching_orders', 'necromancer', 'gravelord', null, 3, 5, 'notable', 'Marching Orders', null, 'pet', 0.08, 2, -0.7, -5.3, '{nc_drill_sergeant}', null, 1, null),
('nc_ossified', 'necromancer', 'gravelord', null, 3, 6, 'notable', 'Ossified', null, 'def_pct', 0.05, 2, 0.7, -5.3, '{nc_thick_bones}', null, 1, null),
('nc_gravelord', 'necromancer', 'gravelord', null, 4, 7, 'keystone', 'Gravelord', null, 'pet', 0.3, 1, 0, -6.3, '{nc_marching_orders,nc_ossified}', 'gravelord', 20, null),
('nc_shield_wall_of_bone', 'necromancer', 'gravelord', null, 4, 8, 'minor', 'Shield Wall of Bone', null, 'res_all', 0.025, 2, -0.98, -6.5, '{nc_marching_orders}', null, 1, null),
('nc_cold_command', 'necromancer', 'gravelord', null, 4, 9, 'minor', 'Cold Command', null, 'spell_pct', 0.035, 2, 0.98, -6.5, '{nc_ossified}', null, 1, null),
('nc_emperor_of_bones', 'necromancer', 'gravelord', null, 5, 10, 'keystone', 'Emperor of Bones', null, 'pet', 0.3, 1, 0, -7.45, '{nc_gravelord}', 'gravelord', 35, null),
('nc_rot', 'necromancer', 'pestilent', null, 1, 11, 'minor', 'Rot', null, 'spell_pct', 0.035, 3, -0.48, 2.25, '{nc_grave_breath}', null, 1, null),
('nc_fever', 'necromancer', 'pestilent', null, 1, 12, 'minor', 'Fever', null, 'weaken', 0.03, 3, -0.69, 3.23, '{nc_rot}', null, 1, null),
('nc_spores', 'necromancer', 'pestilent', null, 2, 13, 'minor', 'Spores', null, 'spen', 0.012, 3, -0.4, 4.31, '{nc_fever}', null, 1, null),
('nc_carrier', 'necromancer', 'pestilent', null, 2, 14, 'minor', 'Carrier', null, 'hp_pct', 0.035, 3, -1.38, 4.1, '{nc_fever}', null, 1, null),
('nc_virulence', 'necromancer', 'pestilent', null, 3, 15, 'notable', 'Virulence', null, 'spell_pct', 0.06, 2, -0.42, 5.33, '{nc_spores}', null, 1, null),
('nc_immunity', 'necromancer', 'pestilent', null, 3, 16, 'notable', 'Immunity', null, 'res_all', 0.04, 2, -1.79, 5.04, '{nc_carrier}', null, 1, null),
('nc_pestilent', 'necromancer', 'pestilent', null, 4, 17, 'keystone', 'Pestilent', null, 'spen', 0.08, 1, -1.31, 6.16, '{nc_virulence,nc_immunity}', 'pestilent', 20, null),
('nc_sick_air', 'necromancer', 'pestilent', null, 4, 18, 'minor', 'Sick Air', null, 'weaken', 0.03, 2, -0.39, 6.56, '{nc_virulence}', null, 1, null),
('nc_patient_rot', 'necromancer', 'pestilent', null, 4, 19, 'minor', 'Patient Rot', null, 'mregen', 0.003, 2, -2.31, 6.15, '{nc_immunity}', null, 1, null),
('nc_plague_incarnate', 'necromancer', 'pestilent', null, 5, 20, 'keystone', 'Plague Incarnate', null, 'spell_pct', 0.18, 1, -1.55, 7.29, '{nc_pestilent}', 'pestilent', 35, null),
('nc_cold_heart', 'necromancer', 'lichborn', null, 1, 21, 'minor', 'Cold Heart', null, 'spell_pct', 0.035, 3, 1.71, -1.54, '{nc_grave_breath}', null, 1, null),
('nc_frost_rime', 'necromancer', 'lichborn', null, 1, 22, 'minor', 'Frost Rime', null, 'res_all', 0.025, 3, 2.45, -2.21, '{nc_cold_heart}', null, 1, null),
('nc_dead_nerves', 'necromancer', 'lichborn', null, 2, 23, 'minor', 'Dead Nerves', null, 'tenacity', 0.03, 3, 2.86, -3.25, '{nc_frost_rime}', null, 1, null),
('nc_winter_lore', 'necromancer', 'lichborn', null, 2, 24, 'minor', 'Winter Lore', null, 'spen', 0.012, 3, 3.53, -2.51, '{nc_frost_rime}', null, 1, null),
('nc_phylactery', 'necromancer', 'lichborn', null, 3, 25, 'notable', 'Phylactery', null, 'hp_pct', 0.05, 2, 3.47, -4.07, '{nc_dead_nerves}', null, 1, null),
('nc_lich_lore', 'necromancer', 'lichborn', null, 3, 26, 'notable', 'Lich Lore', null, 'spell_pct', 0.06, 2, 4.41, -3.03, '{nc_winter_lore}', null, 1, null),
('nc_lichborn', 'necromancer', 'lichborn', null, 4, 27, 'keystone', 'Lichborn', null, 'res_all', 0.12, 1, 4.68, -4.22, '{nc_phylactery,nc_lich_lore}', 'lichborn', 20, null),
('nc_hoarfrost', 'necromancer', 'lichborn', null, 4, 28, 'minor', 'Hoarfrost', null, 'weaken', 0.03, 2, 4.17, -5.08, '{nc_phylactery}', null, 1, null),
('nc_grave_patience', 'necromancer', 'lichborn', null, 4, 29, 'minor', 'Grave Patience', null, 'mregen', 0.003, 2, 5.49, -3.62, '{nc_lich_lore}', null, 1, null),
('nc_eternal_lich', 'necromancer', 'lichborn', null, 5, 30, 'keystone', 'Eternal Lich', null, 'spell_pct', 0.18, 1, 5.54, -4.99, '{nc_lichborn}', 'lichborn', 35, null),
('nc_thin_blood', 'necromancer', 'sanguinist', null, 1, 31, 'minor', 'Thin Blood', null, 'spell_pct', 0.035, 3, -1.35, 1.86, '{nc_grave_breath}', null, 1, null),
('nc_strong_heart', 'necromancer', 'sanguinist', null, 1, 32, 'minor', 'Strong Heart', null, 'hp_pct', 0.035, 3, -1.94, 2.67, '{nc_thin_blood,nc_fever}', null, 1, null),
('nc_blood_price', 'necromancer', 'sanguinist', null, 2, 33, 'minor', 'Blood Price', null, 'lifesteal', 0.02, 3, -2.12, 3.77, '{nc_strong_heart}', null, 1, null),
('nc_red_rage', 'necromancer', 'sanguinist', null, 2, 34, 'minor', 'Red Rage', null, 'crit', 0.012, 3, -2.93, 3.18, '{nc_strong_heart}', null, 1, null),
('nc_sanguine', 'necromancer', 'sanguinist', null, 3, 35, 'notable', 'Sanguine', null, 'lifesteal', 0.03, 2, -2.55, 4.7, '{nc_blood_price}', null, 1, null),
('nc_iron_veins', 'necromancer', 'sanguinist', null, 3, 36, 'notable', 'Iron Veins', null, 'hp_pct', 0.05, 2, -3.68, 3.88, '{nc_red_rage}', null, 1, null),
('nc_sanguinist', 'necromancer', 'sanguinist', null, 4, 37, 'keystone', 'Sanguinist', null, 'lifesteal', 0.05, 1, -3.7, 5.1, '{nc_sanguine,nc_iron_veins}', 'sanguinist', 20, null),
('nc_clotting', 'necromancer', 'sanguinist', null, 4, 38, 'minor', 'Clotting', null, 'regen', 0.002, 2, -3.03, 5.83, '{nc_sanguine}', null, 1, null),
('nc_blood_frenzy', 'necromancer', 'sanguinist', null, 4, 39, 'minor', 'Blood Frenzy', null, 'crit_dmg', 0.1, 2, -4.61, 4.68, '{nc_iron_veins}', null, 1, null),
('nc_crimson_lord', 'necromancer', 'sanguinist', null, 5, 40, 'keystone', 'Crimson Lord', null, 'spell_pct', 0.18, 1, -4.38, 6.03, '{nc_sanguinist}', 'sanguinist', 35, null),
('nc_buzzing', 'necromancer', 'rotcaller', null, 1, 41, 'minor', 'Buzzing', null, 'pet', 0.05, 3, -2.29, 0.24, '{nc_grave_breath}', null, 1, null),
('nc_rot_lore', 'necromancer', 'rotcaller', null, 1, 42, 'minor', 'Rot Lore', null, 'spell_pct', 0.035, 3, -3.28, 0.34, '{nc_buzzing}', null, 1, null),
('nc_breeding', 'necromancer', 'rotcaller', null, 2, 43, 'minor', 'Breeding', null, 'pet', 0.05, 3, -4.22, 0.95, '{nc_rot_lore}', null, 1, null),
('nc_filth', 'necromancer', 'rotcaller', null, 2, 44, 'minor', 'Filth', null, 'weaken', 0.03, 3, -4.33, -0.05, '{nc_rot_lore}', null, 1, null),
('nc_swarm_mind', 'necromancer', 'rotcaller', null, 3, 45, 'notable', 'Swarm Mind', null, 'pet', 0.08, 2, -5.2, 1.25, '{nc_breeding}', null, 1, null),
('nc_carrion_taste', 'necromancer', 'rotcaller', null, 3, 46, 'notable', 'Carrion Taste', null, 'lifesteal', 0.03, 2, -5.34, -0.14, '{nc_filth}', null, 1, null),
('nc_rotcaller', 'necromancer', 'rotcaller', null, 4, 47, 'keystone', 'Rotcaller', null, 'pet', 0.3, 1, -6.27, 0.66, '{nc_swarm_mind,nc_carrion_taste}', 'rotcaller', 20, null),
('nc_bloated_hide', 'necromancer', 'rotcaller', null, 4, 48, 'minor', 'Bloated Hide', null, 'hp_pct', 0.035, 2, -6.36, 1.65, '{nc_swarm_mind}', null, 1, null),
('nc_spoiled_ground', 'necromancer', 'rotcaller', null, 4, 49, 'minor', 'Spoiled Ground', null, 'spen', 0.012, 2, -6.57, -0.3, '{nc_carrion_taste}', null, 1, null),
('nc_lord_of_flies', 'necromancer', 'rotcaller', null, 5, 50, 'keystone', 'Lord of Flies', null, 'pet', 0.3, 1, -7.41, 0.78, '{nc_rotcaller}', 'rotcaller', 35, null),
('nc_cold_blood', 'necromancer', null, 'Marrow', 1, 51, 'minor', 'Cold Blood', null, 'hp_pct', 0.035, 3, 0.94, -2.1, '{nc_grave_breath}', null, 1, null),
('nc_grave_skin', 'necromancer', null, 'Marrow', 2, 52, 'minor', 'Grave Skin', null, 'def_pct', 0.035, 3, 1.36, -3.06, '{nc_cold_blood,nc_grave_order,nc_frost_rime}', null, 1, null),
('nc_bone_plates', 'necromancer', null, 'Marrow', 3, 53, 'minor', 'Bone Plates', null, 'res_all', 0.025, 3, 1.38, -4.09, '{nc_grave_skin}', null, 1, null),
('nc_deathly_pallor', 'necromancer', null, 'Marrow', 3, 54, 'minor', 'Deathly Pallor', null, 'tenacity', 0.03, 3, 2.11, -3.77, '{nc_grave_skin}', null, 1, null),
('nc_undying_flesh', 'necromancer', null, 'Marrow', 4, 55, 'notable', 'Undying Flesh', null, 'hp_pct', 0.05, 2, 2.14, -4.8, '{nc_bone_plates,nc_deathly_pallor}', null, 1, null),
('nc_tomb_walker', 'necromancer', null, 'Marrow', 5, 56, 'notable', 'Tomb Walker', null, 'def_pct', 0.05, 2, 2.52, -5.66, '{nc_undying_flesh}', null, 25, null),
('nc_black_ink', 'necromancer', null, 'Lore', 1, 57, 'minor', 'Black Ink', null, 'spell_pct', 0.035, 3, 2.29, 0.24, '{nc_grave_breath}', null, 1, null),
('nc_forbidden_pages', 'necromancer', null, 'Lore', 2, 58, 'minor', 'Forbidden Pages', null, 'spell_pct', 0.035, 3, 3.33, 0.35, '{nc_black_ink,nc_thick_hide,nc_chains}', null, 1, null),
('nc_cruel_insight', 'necromancer', null, 'Lore', 3, 59, 'minor', 'Cruel Insight', null, 'crit_dmg', 0.1, 3, 4.32, 0.05, '{nc_forbidden_pages}', null, 1, null),
('nc_quick_rites', 'necromancer', null, 'Lore', 3, 60, 'minor', 'Quick Rites', null, 'crit', 0.012, 3, 4.23, 0.85, '{nc_forbidden_pages}', null, 1, null),
('nc_dread_scholar', 'necromancer', null, 'Lore', 4, 61, 'notable', 'Dread Scholar', null, 'spen', 0.015, 2, 5.22, 0.55, '{nc_cruel_insight,nc_quick_rites}', null, 1, null),
('nc_necronomicon', 'necromancer', null, 'Lore', 5, 62, 'notable', 'Necronomicon', null, 'spell_pct', 0.06, 2, 6.17, 0.65, '{nc_dread_scholar}', null, 25, null),
('nc_grave_robber', 'necromancer', null, 'Spoils', 1, 63, 'minor', 'Grave Robber', null, 'gold_pct', 0.05, 3, 0.48, 2.25, '{nc_grave_breath}', null, 1, null),
('nc_tomb_lore', 'necromancer', null, 'Spoils', 2, 64, 'minor', 'Tomb Lore', null, 'xp_pct', 0.04, 3, 0.7, 3.28, '{nc_grave_robber,nc_black_plate,nc_fever}', null, 1, null),
('nc_burial_goods', 'necromancer', null, 'Spoils', 3, 65, 'minor', 'Burial Goods', null, 'loot_pct', 0.06, 3, 1.29, 4.12, '{nc_tomb_lore}', null, 1, null),
('nc_night_roads', 'necromancer', null, 'Spoils', 3, 66, 'minor', 'Night Roads', null, 'hunt_speed', 0.03, 3, 0.5, 4.29, '{nc_tomb_lore}', null, 1, null),
('nc_crypt_keys', 'necromancer', null, 'Spoils', 4, 67, 'notable', 'Crypt Keys', null, 'loot_pct', 0.08, 2, 1.09, 5.14, '{nc_burial_goods,nc_night_roads}', null, 1, null),
('nc_relic_hunter', 'necromancer', null, 'Spoils', 5, 68, 'notable', 'Relic Hunter', null, 'boss_pct', 0.08, 2, 1.29, 6.06, '{nc_crypt_keys}', null, 25, null),
('nc_leech', 'necromancer', null, 'Hunger', 1, 69, 'minor', 'Leech', null, 'lifesteal', 0.02, 3, -1.99, 1.15, '{nc_grave_breath}', null, 1, null),
('nc_black_pulse', 'necromancer', null, 'Hunger', 2, 70, 'minor', 'Black Pulse', null, 'regen', 0.002, 3, -2.9, 1.67, '{nc_leech,nc_strong_heart,nc_rot_lore}', null, 1, null),
('nc_soul_siphon', 'necromancer', null, 'Hunger', 3, 71, 'minor', 'Soul Siphon', null, 'mregen', 0.003, 3, -3.52, 2.5, '{nc_black_pulse}', null, 1, null),
('nc_withering_aura', 'necromancer', null, 'Hunger', 3, 72, 'minor', 'Withering Aura', null, 'weaken', 0.03, 3, -3.92, 1.8, '{nc_black_pulse}', null, 1, null),
('nc_feast', 'necromancer', null, 'Hunger', 4, 73, 'notable', 'Feast', null, 'lifesteal', 0.03, 2, -4.55, 2.62, '{nc_soul_siphon,nc_withering_aura}', null, 1, null),
('nc_eternal_hunger', 'necromancer', null, 'Hunger', 5, 74, 'notable', 'Eternal Hunger', null, 'mregen', 0.003, 2, -5.37, 3.1, '{nc_feast}', null, 25, null),
('nc_servant', 'necromancer', null, 'Legion', 1, 75, 'minor', 'Servant', null, 'pet', 0.05, 3, -1.71, -1.54, '{nc_grave_breath}', null, 1, null),
('nc_grave_call', 'necromancer', null, 'Legion', 2, 76, 'minor', 'Grave Call', null, 'pet', 0.05, 3, -2.49, -2.24, '{nc_servant,nc_charms,nc_rotting_edge}', null, 1, null),
('nc_ossuary', 'necromancer', null, 'Legion', 3, 77, 'minor', 'Ossuary', null, 'hp_pct', 0.035, 3, -3.46, -2.58, '{nc_grave_call}', null, 1, null),
('nc_bone_mender', 'necromancer', null, 'Legion', 3, 78, 'minor', 'Bone Mender', null, 'heal_power', 0.04, 3, -2.93, -3.17, '{nc_grave_call}', null, 1, null),
('nc_death_marshal', 'necromancer', null, 'Legion', 4, 79, 'notable', 'Death Marshal', null, 'pet', 0.08, 2, -3.9, -3.51, '{nc_ossuary,nc_bone_mender}', null, 1, null),
('nc_host_of_graves', 'necromancer', null, 'Legion', 5, 80, 'notable', 'Host of Graves', null, 'pet', 0.08, 2, -4.61, -4.15, '{nc_death_marshal}', null, 25, null),
('nc_strong_stitches', 'necromancer', 'fleshweaver', null, 1, 81, 'minor', 'Strong Stitches', null, 'pet', 0.05, 3, 2.19, -0.71, '{nc_grave_breath}', null, 1, null),
('nc_thick_hide', 'necromancer', 'fleshweaver', null, 1, 82, 'minor', 'Thick Hide', null, 'hp_pct', 0.035, 3, 3.14, -1.02, '{nc_strong_stitches,nc_frost_rime}', null, 1, null),
('nc_spare_parts', 'necromancer', 'fleshweaver', null, 2, 83, 'minor', 'Spare Parts', null, 'regen', 0.002, 3, 3.94, -1.8, '{nc_thick_hide}', null, 1, null),
('nc_bulk', 'necromancer', 'fleshweaver', null, 2, 84, 'minor', 'Bulk', null, 'def_pct', 0.035, 3, 4.24, -0.85, '{nc_thick_hide}', null, 1, null),
('nc_hulking_servants', 'necromancer', 'fleshweaver', null, 3, 85, 'notable', 'Hulking Servants', null, 'pet', 0.08, 2, 4.82, -2.3, '{nc_spare_parts}', null, 1, null),
('nc_graft', 'necromancer', 'fleshweaver', null, 3, 86, 'notable', 'Graft', null, 'hp_pct', 0.05, 2, 5.26, -0.97, '{nc_bulk}', null, 1, null),
('nc_fleshweaver', 'necromancer', 'fleshweaver', null, 4, 87, 'keystone', 'Fleshweaver', null, 'hp_pct', 0.2, 1, 5.99, -1.95, '{nc_hulking_servants,nc_graft}', 'fleshweaver', 20, null),
('nc_bile_sacs', 'necromancer', 'fleshweaver', null, 4, 88, 'minor', 'Bile Sacs', null, 'spell_pct', 0.035, 2, 5.88, -2.94, '{nc_hulking_servants}', null, 1, null),
('nc_butcher', 'necromancer', 'fleshweaver', null, 4, 89, 'minor', 'Butcher', null, 'lifesteal', 0.02, 2, 6.48, -1.08, '{nc_graft}', null, 1, null),
('nc_great_work', 'necromancer', 'fleshweaver', null, 5, 90, 'keystone', 'Great Work', null, 'pet', 0.3, 1, 7.09, -2.3, '{nc_fleshweaver}', 'fleshweaver', 35, null),
('nc_pale_hand', 'necromancer', 'wraithbinder', null, 1, 91, 'minor', 'Pale Hand', null, 'spell_pct', 0.035, 3, 1.99, 1.15, '{nc_grave_breath}', null, 1, null),
('nc_chains', 'necromancer', 'wraithbinder', null, 1, 92, 'minor', 'Chains', null, 'pet', 0.05, 3, 2.86, 1.65, '{nc_pale_hand}', null, 1, null),
('nc_thin_veil', 'necromancer', 'wraithbinder', null, 2, 93, 'minor', 'Thin Veil', null, 'dodge', 0.01, 3, 3.97, 1.72, '{nc_chains}', null, 1, null),
('nc_cold_whisper', 'necromancer', 'wraithbinder', null, 2, 94, 'minor', 'Cold Whisper', null, 'weaken', 0.03, 3, 3.47, 2.58, '{nc_chains}', null, 1, null),
('nc_spirit_thirst', 'necromancer', 'wraithbinder', null, 3, 95, 'notable', 'Spirit Thirst', null, 'lifesteal', 0.03, 2, 4.94, 2.04, '{nc_thin_veil}', null, 1, null),
('nc_wraith_lord', 'necromancer', 'wraithbinder', null, 3, 96, 'notable', 'Wraith Lord', null, 'pet', 0.08, 2, 4.24, 3.26, '{nc_cold_whisper}', null, 1, null),
('nc_wraithbinder', 'necromancer', 'wraithbinder', null, 4, 97, 'keystone', 'Wraithbinder', null, 'weaken', 0.12, 1, 5.46, 3.15, '{nc_spirit_thirst,nc_wraith_lord}', 'wraithbinder', 20, null),
('nc_ghost_step', 'necromancer', 'wraithbinder', null, 4, 98, 'minor', 'Ghost Step', null, 'dodge', 0.01, 2, 6.12, 2.4, '{nc_spirit_thirst}', null, 1, null),
('nc_hollow_voice', 'necromancer', 'wraithbinder', null, 4, 99, 'minor', 'Hollow Voice', null, 'spen', 0.012, 2, 5.14, 4.1, '{nc_wraith_lord}', null, 1, null),
('nc_lord_of_wails', 'necromancer', 'wraithbinder', null, 5, 100, 'keystone', 'Lord of Wails', null, 'spell_pct', 0.18, 1, 6.45, 3.72, '{nc_wraithbinder}', 'wraithbinder', 35, null),
('nc_scythe_drill', 'necromancer', 'deathknight', null, 1, 101, 'minor', 'Scythe Drill', null, 'skill_pct', 0.035, 3, 1.35, 1.86, '{nc_grave_breath}', null, 1, null),
('nc_black_plate', 'necromancer', 'deathknight', null, 1, 102, 'minor', 'Black Plate', null, 'def_pct', 0.035, 3, 1.94, 2.67, '{nc_scythe_drill,nc_chains}', null, 1, null),
('nc_cold_edge', 'necromancer', 'deathknight', null, 2, 103, 'minor', 'Cold Edge', null, 'crit', 0.012, 3, 2.93, 3.18, '{nc_black_plate}', null, 1, null),
('nc_leeching_blade', 'necromancer', 'deathknight', null, 2, 104, 'minor', 'Leeching Blade', null, 'lifesteal', 0.02, 3, 2.12, 3.77, '{nc_black_plate}', null, 1, null),
('nc_rider_of_the_dead', 'necromancer', 'deathknight', null, 3, 105, 'notable', 'Rider of the Dead', null, 'pet', 0.08, 2, 3.68, 3.88, '{nc_cold_edge}', null, 1, null),
('nc_grim_resolve', 'necromancer', 'deathknight', null, 3, 106, 'notable', 'Grim Resolve', null, 'tenacity', 0.03, 2, 2.55, 4.7, '{nc_leeching_blade}', null, 1, null),
('nc_deathknight', 'necromancer', 'deathknight', null, 4, 107, 'keystone', 'Deathknight', null, 'lifesteal', 0.05, 1, 3.7, 5.1, '{nc_rider_of_the_dead,nc_grim_resolve}', 'deathknight', 20, null),
('nc_iron_will', 'necromancer', 'deathknight', null, 4, 108, 'minor', 'Iron Will', null, 'hp_pct', 0.035, 2, 4.61, 4.68, '{nc_rider_of_the_dead}', null, 1, null),
('nc_wide_reap', 'necromancer', 'deathknight', null, 4, 109, 'minor', 'Wide Reap', null, 'double_strike', 0.035, 2, 3.03, 5.83, '{nc_grim_resolve}', null, 1, null),
('nc_herald_of_death', 'necromancer', 'deathknight', null, 5, 110, 'keystone', 'Herald of Death', null, 'skill_pct', 0.2, 1, 4.38, 6.03, '{nc_deathknight}', 'deathknight', 35, null),
('nc_needles', 'necromancer', 'hexdoctor', null, 1, 111, 'minor', 'Needles', null, 'weaken', 0.03, 3, -2.19, -0.71, '{nc_grave_breath}', null, 1, null),
('nc_charms', 'necromancer', 'hexdoctor', null, 1, 112, 'minor', 'Charms', null, 'res_all', 0.025, 3, -3.14, -1.02, '{nc_needles,nc_rot_lore}', null, 1, null),
('nc_bad_luck', 'necromancer', 'hexdoctor', null, 2, 113, 'minor', 'Bad Luck', null, 'weaken', 0.03, 3, -4.24, -0.85, '{nc_charms}', null, 1, null),
('nc_fetish', 'necromancer', 'hexdoctor', null, 2, 114, 'minor', 'Fetish', null, 'spell_pct', 0.035, 3, -3.94, -1.8, '{nc_charms}', null, 1, null),
('nc_black_mark', 'necromancer', 'hexdoctor', null, 3, 115, 'notable', 'Black Mark', null, 'crit_dmg', 0.12, 2, -5.26, -0.97, '{nc_bad_luck}', null, 1, null),
('nc_old_medicine', 'necromancer', 'hexdoctor', null, 3, 116, 'notable', 'Old Medicine', null, 'heal_power', 0.06, 2, -4.82, -2.3, '{nc_fetish}', null, 1, null),
('nc_hexdoctor', 'necromancer', 'hexdoctor', null, 4, 117, 'keystone', 'Hexdoctor', null, 'weaken', 0.12, 1, -5.99, -1.95, '{nc_black_mark,nc_old_medicine}', 'hexdoctor', 20, null),
('nc_dolls', 'necromancer', 'hexdoctor', null, 4, 118, 'minor', 'Dolls', null, 'tenacity', 0.03, 2, -6.48, -1.08, '{nc_black_mark}', null, 1, null),
('nc_bone_dice', 'necromancer', 'hexdoctor', null, 4, 119, 'minor', 'Bone Dice', null, 'crit', 0.012, 2, -5.88, -2.94, '{nc_old_medicine}', null, 1, null),
('nc_master_of_curses', 'necromancer', 'hexdoctor', null, 5, 120, 'keystone', 'Master of Curses', null, 'spell_pct', 0.18, 1, -7.09, -2.3, '{nc_hexdoctor}', 'hexdoctor', 35, null),
('nc_long_handle', 'necromancer', 'soulreaver', null, 1, 121, 'minor', 'Long Handle', null, 'skill_pct', 0.035, 3, -0.94, -2.1, '{nc_grave_breath}', null, 1, null),
('nc_rotting_edge', 'necromancer', 'soulreaver', null, 1, 122, 'minor', 'Rotting Edge', null, 'crit', 0.012, 3, -1.34, -3.01, '{nc_long_handle}', null, 1, null),
('nc_reaper', 'necromancer', 'soulreaver', null, 2, 123, 'minor', 'Reaper', null, 'crit_dmg', 0.1, 3, -2.21, -3.72, '{nc_rotting_edge}', null, 1, null),
('nc_soul_eater', 'necromancer', 'soulreaver', null, 2, 124, 'minor', 'Soul Eater', null, 'lifesteal', 0.02, 3, -1.29, -4.13, '{nc_rotting_edge}', null, 1, null),
('nc_grim_edge', 'necromancer', 'soulreaver', null, 3, 125, 'notable', 'Grim Edge', null, 'skill_pct', 0.05, 2, -2.8, -4.56, '{nc_reaper}', null, 1, null),
('nc_dark_shroud', 'necromancer', 'soulreaver', null, 3, 126, 'notable', 'Dark Shroud', null, 'def_pct', 0.05, 2, -1.52, -5.13, '{nc_soul_eater}', null, 1, null),
('nc_soulreaver', 'necromancer', 'soulreaver', null, 4, 127, 'keystone', 'Soulreaver', null, 'crit_dmg', 0.35, 1, -2.56, -5.76, '{nc_grim_edge,nc_dark_shroud}', 'soulreaver', 20, null),
('nc_pale_rider', 'necromancer', 'soulreaver', null, 4, 128, 'minor', 'Pale Rider', null, 'hp_pct', 0.035, 2, -3.54, -5.54, '{nc_grim_edge}', null, 1, null),
('nc_wide_swing', 'necromancer', 'soulreaver', null, 4, 129, 'minor', 'Wide Swing', null, 'double_strike', 0.035, 2, -1.75, -6.34, '{nc_dark_shroud}', null, 1, null),
('nc_angel_of_death', 'necromancer', 'soulreaver', null, 5, 130, 'keystone', 'Angel of Death', null, 'skill_pct', 0.2, 1, -3.03, -6.81, '{nc_soulreaver}', 'soulreaver', 35, null),
('dr_first_root', 'druid', null, null, 1, 0, 'root', 'First Root', null, 'hp_pct', 0.01, 1, 0, 0, '{}', null, 1, null),
('dr_heavy_paws', 'druid', 'ursine', null, 1, 1, 'minor', 'Heavy Paws', null, 'skill_pct', 0.035, 3, 0, -2.3, '{dr_first_root}', null, 1, null),
('dr_winter_fat', 'druid', 'ursine', null, 1, 2, 'minor', 'Winter Fat', null, 'hp_pct', 0.035, 3, 0, -3.3, '{dr_heavy_paws,dr_mycelium}', null, 1, null),
('dr_thick_fur', 'druid', 'ursine', null, 2, 3, 'minor', 'Thick Fur', null, 'def_pct', 0.035, 3, -0.5, -4.3, '{dr_winter_fat}', null, 1, null),
('dr_grizzled', 'druid', 'ursine', null, 2, 4, 'minor', 'Grizzled', null, 'tenacity', 0.03, 3, 0.5, -4.3, '{dr_winter_fat}', null, 1, null),
('dr_ursine_might', 'druid', 'ursine', null, 3, 5, 'notable', 'Ursine Might', null, 'hp_pct', 0.05, 2, -0.7, -5.3, '{dr_thick_fur}', null, 1, null),
('dr_scarred_hide', 'druid', 'ursine', null, 3, 6, 'notable', 'Scarred Hide', null, 'def_pct', 0.05, 2, 0.7, -5.3, '{dr_grizzled}', null, 1, null),
('dr_ursine', 'druid', 'ursine', null, 4, 7, 'keystone', 'Ursine', null, 'hp_pct', 0.2, 1, 0, -6.3, '{dr_ursine_might,dr_scarred_hide}', 'ursine', 20, null),
('dr_hibernation', 'druid', 'ursine', null, 4, 8, 'minor', 'Hibernation', null, 'regen', 0.002, 2, -0.98, -6.5, '{dr_ursine_might}', null, 1, null),
('dr_roar', 'druid', 'ursine', null, 4, 9, 'minor', 'Roar', null, 'weaken', 0.03, 2, 0.98, -6.5, '{dr_scarred_hide}', null, 1, null),
('dr_great_bear', 'druid', 'ursine', null, 5, 10, 'keystone', 'Great Bear', null, 'def_pct', 0.15, 1, 0, -7.45, '{dr_ursine}', 'ursine', 35, null),
('dr_rings', 'druid', 'ancient', null, 1, 11, 'minor', 'Rings', null, 'hp_pct', 0.035, 3, -0.48, 2.25, '{dr_first_root}', null, 1, null),
('dr_bark_plates', 'druid', 'ancient', null, 1, 12, 'minor', 'Bark Plates', null, 'def_pct', 0.035, 3, -0.69, 3.23, '{dr_rings}', null, 1, null),
('dr_thorny_bark', 'druid', 'ancient', null, 2, 13, 'minor', 'Thorny Bark', null, 'thorns', 0.1, 3, -0.4, 4.31, '{dr_bark_plates}', null, 1, null),
('dr_deep_roots', 'druid', 'ancient', null, 2, 14, 'minor', 'Deep Roots', null, 'tenacity', 0.03, 3, -1.38, 4.1, '{dr_bark_plates}', null, 1, null),
('dr_ancient_bark', 'druid', 'ancient', null, 3, 15, 'notable', 'Ancient Bark', null, 'def_pct', 0.05, 2, -0.42, 5.33, '{dr_thorny_bark}', null, 1, null),
('dr_slow_heal', 'druid', 'ancient', null, 3, 16, 'notable', 'Slow Heal', null, 'regen', 0.002, 2, -1.79, 5.04, '{dr_deep_roots}', null, 1, null),
('dr_ancient', 'druid', 'ancient', null, 4, 17, 'keystone', 'Ancient', null, 'hp_pct', 0.2, 1, -1.31, 6.16, '{dr_ancient_bark,dr_slow_heal}', 'ancient', 20, null),
('dr_thorns', 'druid', 'ancient', null, 4, 18, 'minor', 'Thorns', null, 'thorns', 0.1, 2, -0.39, 6.56, '{dr_ancient_bark}', null, 1, null),
('dr_moss', 'druid', 'ancient', null, 4, 19, 'minor', 'Moss', null, 'res_all', 0.025, 2, -2.31, 6.15, '{dr_slow_heal}', null, 1, null),
('dr_eldest', 'druid', 'ancient', null, 5, 20, 'keystone', 'Eldest', null, 'def_pct', 0.15, 1, -1.55, 7.29, '{dr_ancient}', 'ancient', 35, null),
('dr_quick_paws', 'druid', 'packrunner', null, 1, 21, 'minor', 'Quick Paws', null, 'double_strike', 0.035, 3, 1.71, -1.54, '{dr_first_root}', null, 1, null),
('dr_keen_nose', 'druid', 'packrunner', null, 1, 22, 'minor', 'Keen Nose', null, 'crit', 0.012, 3, 2.45, -2.21, '{dr_quick_paws}', null, 1, null),
('dr_bloodlust', 'druid', 'packrunner', null, 2, 23, 'minor', 'Bloodlust', null, 'crit_dmg', 0.1, 3, 2.86, -3.25, '{dr_keen_nose}', null, 1, null),
('dr_light_feet', 'druid', 'packrunner', null, 2, 24, 'minor', 'Light Feet', null, 'dodge', 0.01, 3, 3.53, -2.51, '{dr_keen_nose}', null, 1, null),
('dr_pack_leader', 'druid', 'packrunner', null, 3, 25, 'notable', 'Pack Leader', null, 'skill_pct', 0.05, 2, 3.47, -4.07, '{dr_bloodlust}', null, 1, null),
('dr_hunger', 'druid', 'packrunner', null, 3, 26, 'notable', 'Hunger', null, 'lifesteal', 0.03, 2, 4.41, -3.03, '{dr_light_feet}', null, 1, null),
('dr_packrunner', 'druid', 'packrunner', null, 4, 27, 'keystone', 'Packrunner', null, 'crit', 0.06, 1, 4.68, -4.22, '{dr_pack_leader,dr_hunger}', 'packrunner', 20, null),
('dr_long_run', 'druid', 'packrunner', null, 4, 28, 'minor', 'Long Run', null, 'hunt_speed', 0.03, 2, 4.17, -5.08, '{dr_pack_leader}', null, 1, null),
('dr_howl', 'druid', 'packrunner', null, 4, 29, 'minor', 'Howl', null, 'pet', 0.05, 2, 5.49, -3.62, '{dr_hunger}', null, 1, null),
('dr_alpha_wolf', 'druid', 'packrunner', null, 5, 30, 'keystone', 'Alpha Wolf', null, 'crit_dmg', 0.4, 1, 5.54, -4.99, '{dr_packrunner}', 'packrunner', 35, null),
('dr_sprout', 'druid', 'bloomcaller', null, 1, 31, 'minor', 'Sprout', null, 'heal_power', 0.04, 3, -1.35, 1.86, '{dr_first_root}', null, 1, null),
('dr_blossom', 'druid', 'bloomcaller', null, 1, 32, 'minor', 'Blossom', null, 'mregen', 0.003, 3, -1.94, 2.67, '{dr_sprout,dr_bark_plates}', null, 1, null),
('dr_petals', 'druid', 'bloomcaller', null, 2, 33, 'minor', 'Petals', null, 'heal_power', 0.04, 3, -2.12, 3.77, '{dr_blossom}', null, 1, null),
('dr_honey', 'druid', 'bloomcaller', null, 2, 34, 'minor', 'Honey', null, 'regen', 0.002, 3, -2.93, 3.18, '{dr_blossom}', null, 1, null),
('dr_full_bloom', 'druid', 'bloomcaller', null, 3, 35, 'notable', 'Full Bloom', null, 'heal_power', 0.06, 2, -2.55, 4.7, '{dr_petals}', null, 1, null),
('dr_garden_wall', 'druid', 'bloomcaller', null, 3, 36, 'notable', 'Garden Wall', null, 'res_all', 0.04, 2, -3.68, 3.88, '{dr_honey}', null, 1, null),
('dr_bloomcaller', 'druid', 'bloomcaller', null, 4, 37, 'keystone', 'Bloomcaller', null, 'heal_power', 0.2, 1, -3.7, 5.1, '{dr_full_bloom,dr_garden_wall}', 'bloomcaller', 20, null),
('dr_seeds', 'druid', 'bloomcaller', null, 4, 38, 'minor', 'Seeds', null, 'hp_pct', 0.035, 2, -3.03, 5.83, '{dr_full_bloom}', null, 1, null),
('dr_rain', 'druid', 'bloomcaller', null, 4, 39, 'minor', 'Rain', null, 'mregen', 0.003, 2, -4.61, 4.68, '{dr_garden_wall}', null, 1, null),
('dr_spring_eternal', 'druid', 'bloomcaller', null, 5, 40, 'keystone', 'Spring Eternal', null, 'heal_power', 0.25, 1, -4.38, 6.03, '{dr_bloomcaller}', 'bloomcaller', 35, null),
('dr_briars', 'druid', 'thornweaver', null, 1, 41, 'minor', 'Briars', null, 'spell_pct', 0.035, 3, -2.29, 0.24, '{dr_first_root}', null, 1, null),
('dr_thick_hedge', 'druid', 'thornweaver', null, 1, 42, 'minor', 'Thick Hedge', null, 'def_pct', 0.035, 3, -3.28, 0.34, '{dr_briars}', null, 1, null),
('dr_barbs', 'druid', 'thornweaver', null, 2, 43, 'minor', 'Barbs', null, 'thorns', 0.1, 3, -4.22, 0.95, '{dr_thick_hedge}', null, 1, null),
('dr_snare', 'druid', 'thornweaver', null, 2, 44, 'minor', 'Snare', null, 'weaken', 0.03, 3, -4.33, -0.05, '{dr_thick_hedge}', null, 1, null),
('dr_bramble', 'druid', 'thornweaver', null, 3, 45, 'notable', 'Bramble', null, 'spell_pct', 0.06, 2, -5.2, 1.25, '{dr_barbs}', null, 1, null),
('dr_hedge_wall', 'druid', 'thornweaver', null, 3, 46, 'notable', 'Hedge Wall', null, 'hp_pct', 0.05, 2, -5.34, -0.14, '{dr_snare}', null, 1, null),
('dr_thornweaver', 'druid', 'thornweaver', null, 4, 47, 'keystone', 'Thornweaver', null, 'weaken', 0.12, 1, -6.27, 0.66, '{dr_bramble,dr_hedge_wall}', 'thornweaver', 20, null),
('dr_long_thorns', 'druid', 'thornweaver', null, 4, 48, 'minor', 'Long Thorns', null, 'spen', 0.012, 2, -6.36, 1.65, '{dr_bramble}', null, 1, null),
('dr_old_hedge', 'druid', 'thornweaver', null, 4, 49, 'minor', 'Old Hedge', null, 'tenacity', 0.03, 2, -6.57, -0.3, '{dr_hedge_wall}', null, 1, null),
('dr_briar_lord', 'druid', 'thornweaver', null, 5, 50, 'keystone', 'Briar Lord', null, 'spell_pct', 0.18, 1, -7.41, 0.78, '{dr_thornweaver}', 'thornweaver', 35, null),
('dr_thick_bark', 'druid', null, 'Bark', 1, 51, 'minor', 'Thick Bark', null, 'hp_pct', 0.035, 3, 0.94, -2.1, '{dr_first_root}', null, 1, null),
('dr_hardwood', 'druid', null, 'Bark', 2, 52, 'minor', 'Hardwood', null, 'def_pct', 0.035, 3, 1.36, -3.06, '{dr_thick_bark,dr_winter_fat,dr_keen_nose}', null, 1, null),
('dr_weathered', 'druid', null, 'Bark', 3, 53, 'minor', 'Weathered', null, 'res_all', 0.025, 3, 1.38, -4.09, '{dr_hardwood}', null, 1, null),
('dr_old_growth', 'druid', null, 'Bark', 3, 54, 'minor', 'Old Growth', null, 'tenacity', 0.03, 3, 2.11, -3.77, '{dr_hardwood}', null, 1, null),
('dr_heartwood', 'druid', null, 'Bark', 4, 55, 'notable', 'Heartwood', null, 'hp_pct', 0.05, 2, 2.14, -4.8, '{dr_weathered,dr_old_growth}', null, 1, null),
('dr_ironbark', 'druid', null, 'Bark', 5, 56, 'notable', 'Ironbark', null, 'def_pct', 0.05, 2, 2.52, -5.66, '{dr_heartwood}', null, 25, null),
('dr_sharp_teeth', 'druid', null, 'Tooth', 1, 57, 'minor', 'Sharp Teeth', null, 'skill_pct', 0.035, 3, 2.29, 0.24, '{dr_first_root}', null, 1, null),
('dr_hunting_instinct', 'druid', null, 'Tooth', 2, 58, 'minor', 'Hunting Instinct', null, 'crit', 0.012, 3, 3.33, 0.35, '{dr_sharp_teeth,dr_sure_hooves,dr_tides}', null, 1, null),
('dr_pack_sense', 'druid', null, 'Tooth', 3, 59, 'minor', 'Pack Sense', null, 'double_strike', 0.035, 3, 4.32, 0.05, '{dr_hunting_instinct}', null, 1, null),
('dr_torn_flesh', 'druid', null, 'Tooth', 3, 60, 'minor', 'Torn Flesh', null, 'crit_dmg', 0.1, 3, 4.23, 0.85, '{dr_hunting_instinct}', null, 1, null),
('dr_apex_instinct', 'druid', null, 'Tooth', 4, 61, 'notable', 'Apex Instinct', null, 'skill_pct', 0.05, 2, 5.22, 0.55, '{dr_pack_sense,dr_torn_flesh}', null, 1, null),
('dr_alpha', 'druid', null, 'Tooth', 5, 62, 'notable', 'Alpha', null, 'atk_pct', 0.05, 2, 6.17, 0.65, '{dr_apex_instinct}', null, 25, null),
('dr_foraging', 'druid', null, 'Forage', 1, 63, 'minor', 'Foraging', null, 'loot_pct', 0.06, 3, 0.48, 2.25, '{dr_first_root}', null, 1, null),
('dr_wild_paths', 'druid', null, 'Forage', 2, 64, 'minor', 'Wild Paths', null, 'hunt_speed', 0.03, 3, 0.7, 3.28, '{dr_foraging,dr_shared_scent,dr_bark_plates}', null, 1, null),
('dr_acorn_hoard', 'druid', null, 'Forage', 3, 65, 'minor', 'Acorn Hoard', null, 'gold_pct', 0.05, 3, 1.29, 4.12, '{dr_wild_paths}', null, 1, null),
('dr_old_trails', 'druid', null, 'Forage', 3, 66, 'minor', 'Old Trails', null, 'xp_pct', 0.04, 3, 0.5, 4.29, '{dr_wild_paths}', null, 1, null),
('dr_bountiful', 'druid', null, 'Forage', 4, 67, 'notable', 'Bountiful', null, 'loot_pct', 0.08, 2, 1.09, 5.14, '{dr_acorn_hoard,dr_old_trails}', null, 1, null),
('dr_keeper_of_secrets', 'druid', null, 'Forage', 5, 68, 'notable', 'Keeper of Secrets', null, 'boss_pct', 0.08, 2, 1.29, 6.06, '{dr_bountiful}', null, 25, null),
('dr_green_fingers', 'druid', null, 'Bloom', 1, 69, 'minor', 'Green Fingers', null, 'heal_power', 0.04, 3, -1.99, 1.15, '{dr_first_root}', null, 1, null),
('dr_sap', 'druid', null, 'Bloom', 2, 70, 'minor', 'Sap', null, 'regen', 0.002, 3, -2.9, 1.67, '{dr_green_fingers,dr_blossom,dr_thick_hedge}', null, 1, null),
('dr_spring_rain', 'druid', null, 'Bloom', 3, 71, 'minor', 'Spring Rain', null, 'mregen', 0.003, 3, -3.52, 2.5, '{dr_sap}', null, 1, null),
('dr_pollen', 'druid', null, 'Bloom', 3, 72, 'minor', 'Pollen', null, 'heal_power', 0.04, 3, -3.92, 1.8, '{dr_sap}', null, 1, null),
('dr_wild_growth', 'druid', null, 'Bloom', 4, 73, 'notable', 'Wild Growth', null, 'hp_pct', 0.05, 2, -4.55, 2.62, '{dr_spring_rain,dr_pollen}', null, 1, null),
('dr_evergreen', 'druid', null, 'Bloom', 5, 74, 'notable', 'Evergreen', null, 'heal_power', 0.06, 2, -5.37, 3.1, '{dr_wild_growth}', null, 25, null),
('dr_moonlight', 'druid', null, 'Moon', 1, 75, 'minor', 'Moonlight', null, 'spell_pct', 0.035, 3, -1.71, -1.54, '{dr_first_root}', null, 1, null),
('dr_starlit', 'druid', null, 'Moon', 2, 76, 'minor', 'Starlit', null, 'spen', 0.012, 3, -2.49, -2.24, '{dr_moonlight,dr_clear_sky,dr_mycelium}', null, 1, null),
('dr_lunar_tide', 'druid', null, 'Moon', 3, 77, 'minor', 'Lunar Tide', null, 'spell_pct', 0.035, 3, -3.46, -2.58, '{dr_starlit}', null, 1, null),
('dr_night_eyes', 'druid', null, 'Moon', 3, 78, 'minor', 'Night Eyes', null, 'dodge', 0.01, 3, -2.93, -3.17, '{dr_starlit}', null, 1, null),
('dr_full_moon', 'druid', null, 'Moon', 4, 79, 'notable', 'Full Moon', null, 'crit_dmg', 0.12, 2, -3.9, -3.51, '{dr_lunar_tide,dr_night_eyes}', null, 1, null),
('dr_balance_of_seasons', 'druid', null, 'Moon', 5, 80, 'notable', 'Balance of Seasons', null, 'spell_pct', 0.06, 2, -4.61, -4.15, '{dr_full_moon}', null, 25, null),
('dr_charged', 'druid', 'thunderhoof', null, 1, 81, 'minor', 'Charged', null, 'skill_pct', 0.035, 3, 2.19, -0.71, '{dr_first_root}', null, 1, null),
('dr_sure_hooves', 'druid', 'thunderhoof', null, 1, 82, 'minor', 'Sure Hooves', null, 'tenacity', 0.03, 3, 3.14, -1.02, '{dr_charged,dr_keen_nose}', null, 1, null),
('dr_static', 'druid', 'thunderhoof', null, 2, 83, 'minor', 'Static', null, 'crit', 0.012, 3, 3.94, -1.8, '{dr_sure_hooves}', null, 1, null),
('dr_thunder_lungs', 'druid', 'thunderhoof', null, 2, 84, 'minor', 'Thunder Lungs', null, 'hp_pct', 0.035, 3, 4.24, -0.85, '{dr_sure_hooves}', null, 1, null),
('dr_storm_blood', 'druid', 'thunderhoof', null, 3, 85, 'notable', 'Storm Blood', null, 'skill_pct', 0.05, 2, 4.82, -2.3, '{dr_static}', null, 1, null),
('dr_grounded', 'druid', 'thunderhoof', null, 3, 86, 'notable', 'Grounded', null, 'res_all', 0.04, 2, 5.26, -0.97, '{dr_thunder_lungs}', null, 1, null),
('dr_thunderhoof', 'druid', 'thunderhoof', null, 4, 87, 'keystone', 'Thunderhoof', null, 'skill_pct', 0.15, 1, 5.99, -1.95, '{dr_storm_blood,dr_grounded}', 'thunderhoof', 20, null),
('dr_swift_hooves', 'druid', 'thunderhoof', null, 4, 88, 'minor', 'Swift Hooves', null, 'first_strike', 0.15, 2, 5.88, -2.94, '{dr_storm_blood}', null, 1, null),
('dr_ozone', 'druid', 'thunderhoof', null, 4, 89, 'minor', 'Ozone', null, 'crit_dmg', 0.1, 2, 6.48, -1.08, '{dr_grounded}', null, 1, null),
('dr_living_storm', 'druid', 'thunderhoof', null, 5, 90, 'keystone', 'Living Storm', null, 'crit', 0.06, 1, 7.09, -2.3, '{dr_thunderhoof}', 'thunderhoof', 35, null),
('dr_silver', 'druid', 'moonfang', null, 1, 91, 'minor', 'Silver', null, 'skill_pct', 0.035, 3, 1.99, 1.15, '{dr_first_root}', null, 1, null),
('dr_tides', 'druid', 'moonfang', null, 1, 92, 'minor', 'Tides', null, 'regen', 0.002, 3, 2.86, 1.65, '{dr_silver}', null, 1, null),
('dr_phases', 'druid', 'moonfang', null, 2, 93, 'minor', 'Phases', null, 'double_strike', 0.035, 3, 3.97, 1.72, '{dr_tides}', null, 1, null),
('dr_moon_hide', 'druid', 'moonfang', null, 2, 94, 'minor', 'Moon Hide', null, 'def_pct', 0.035, 3, 3.47, 2.58, '{dr_tides}', null, 1, null),
('dr_lunacy', 'druid', 'moonfang', null, 3, 95, 'notable', 'Lunacy', null, 'crit_dmg', 0.12, 2, 4.94, 2.04, '{dr_phases}', null, 1, null),
('dr_moonlit_path', 'druid', 'moonfang', null, 3, 96, 'notable', 'Moonlit Path', null, 'dodge', 0.015, 2, 4.24, 3.26, '{dr_moon_hide}', null, 1, null),
('dr_moonfang', 'druid', 'moonfang', null, 4, 97, 'keystone', 'Moonfang', null, 'skill_pct', 0.15, 1, 5.46, 3.15, '{dr_lunacy,dr_moonlit_path}', 'moonfang', 20, null),
('dr_night_hunter', 'druid', 'moonfang', null, 4, 98, 'minor', 'Night Hunter', null, 'crit', 0.012, 2, 6.12, 2.4, '{dr_lunacy}', null, 1, null),
('dr_silver_blood', 'druid', 'moonfang', null, 4, 99, 'minor', 'Silver Blood', null, 'lifesteal', 0.02, 2, 5.14, 4.1, '{dr_moonlit_path}', null, 1, null),
('dr_child_of_the_moon', 'druid', 'moonfang', null, 5, 100, 'keystone', 'Child of the Moon', null, 'skill_pct', 0.2, 1, 6.45, 3.72, '{dr_moonfang}', 'moonfang', 35, null),
('dr_friend_of_beasts', 'druid', 'feralbond', null, 1, 101, 'minor', 'Friend of Beasts', null, 'pet', 0.05, 3, 1.35, 1.86, '{dr_first_root}', null, 1, null),
('dr_shared_scent', 'druid', 'feralbond', null, 1, 102, 'minor', 'Shared Scent', null, 'skill_pct', 0.035, 3, 1.94, 2.67, '{dr_friend_of_beasts,dr_tides}', null, 1, null),
('dr_loyal', 'druid', 'feralbond', null, 2, 103, 'minor', 'Loyal', null, 'pet', 0.05, 3, 2.93, 3.18, '{dr_shared_scent}', null, 1, null),
('dr_tough_hide', 'druid', 'feralbond', null, 2, 104, 'minor', 'Tough Hide', null, 'hp_pct', 0.035, 3, 2.12, 3.77, '{dr_shared_scent}', null, 1, null),
('dr_pack_bond', 'druid', 'feralbond', null, 3, 105, 'notable', 'Pack Bond', null, 'pet', 0.08, 2, 3.68, 3.88, '{dr_loyal}', null, 1, null),
('dr_wild_heart', 'druid', 'feralbond', null, 3, 106, 'notable', 'Wild Heart', null, 'regen', 0.002, 2, 2.55, 4.7, '{dr_tough_hide}', null, 1, null),
('dr_feralbond', 'druid', 'feralbond', null, 4, 107, 'keystone', 'Feralbond', null, 'pet', 0.3, 1, 3.7, 5.1, '{dr_pack_bond,dr_wild_heart}', 'feralbond', 20, null),
('dr_trail_sense', 'druid', 'feralbond', null, 4, 108, 'minor', 'Trail Sense', null, 'hunt_speed', 0.03, 2, 4.61, 4.68, '{dr_pack_bond}', null, 1, null),
('dr_fur_and_feather', 'druid', 'feralbond', null, 4, 109, 'minor', 'Fur and Feather', null, 'res_all', 0.025, 2, 3.03, 5.83, '{dr_wild_heart}', null, 1, null),
('dr_lord_of_beasts', 'druid', 'feralbond', null, 5, 110, 'keystone', 'Lord of Beasts', null, 'pet', 0.3, 1, 4.38, 6.03, '{dr_feralbond}', 'feralbond', 35, null),
('dr_charged_air', 'druid', 'stormwarden', null, 1, 111, 'minor', 'Charged Air', null, 'spell_pct', 0.035, 3, -2.19, -0.71, '{dr_first_root}', null, 1, null),
('dr_clear_sky', 'druid', 'stormwarden', null, 1, 112, 'minor', 'Clear Sky', null, 'mregen', 0.003, 3, -3.14, -1.02, '{dr_charged_air,dr_thick_hedge}', null, 1, null),
('dr_thunderhead', 'druid', 'stormwarden', null, 2, 113, 'minor', 'Thunderhead', null, 'crit', 0.012, 3, -4.24, -0.85, '{dr_clear_sky}', null, 1, null),
('dr_lightning_rod', 'druid', 'stormwarden', null, 2, 114, 'minor', 'Lightning Rod', null, 'res_all', 0.025, 3, -3.94, -1.8, '{dr_clear_sky}', null, 1, null),
('dr_storm_lore', 'druid', 'stormwarden', null, 3, 115, 'notable', 'Storm Lore', null, 'spell_pct', 0.06, 2, -5.26, -0.97, '{dr_thunderhead}', null, 1, null),
('dr_high_winds', 'druid', 'stormwarden', null, 3, 116, 'notable', 'High Winds', null, 'crit_dmg', 0.12, 2, -4.82, -2.3, '{dr_lightning_rod}', null, 1, null),
('dr_stormwarden', 'druid', 'stormwarden', null, 4, 117, 'keystone', 'Stormwarden', null, 'spell_pct', 0.15, 1, -5.99, -1.95, '{dr_storm_lore,dr_high_winds}', 'stormwarden', 20, null),
('dr_weather_eye', 'druid', 'stormwarden', null, 4, 118, 'minor', 'Weather Eye', null, 'spen', 0.012, 2, -6.48, -1.08, '{dr_storm_lore}', null, 1, null),
('dr_rain_shield', 'druid', 'stormwarden', null, 4, 119, 'minor', 'Rain Shield', null, 'hp_pct', 0.035, 2, -5.88, -2.94, '{dr_high_winds}', null, 1, null),
('dr_voice_of_thunder', 'druid', 'stormwarden', null, 5, 120, 'keystone', 'Voice of Thunder', null, 'crit_dmg', 0.4, 1, -7.09, -2.3, '{dr_stormwarden}', 'stormwarden', 35, null),
('dr_spores', 'druid', 'sporemother', null, 1, 121, 'minor', 'Spores', null, 'spell_pct', 0.035, 3, -0.94, -2.1, '{dr_first_root}', null, 1, null),
('dr_mycelium', 'druid', 'sporemother', null, 1, 122, 'minor', 'Mycelium', null, 'pet', 0.05, 3, -1.34, -3.01, '{dr_spores}', null, 1, null),
('dr_damp', 'druid', 'sporemother', null, 2, 123, 'minor', 'Damp', null, 'regen', 0.002, 3, -2.21, -3.72, '{dr_mycelium}', null, 1, null),
('dr_toxic', 'druid', 'sporemother', null, 2, 124, 'minor', 'Toxic', null, 'weaken', 0.03, 3, -1.29, -4.13, '{dr_mycelium}', null, 1, null),
('dr_shroom_kin', 'druid', 'sporemother', null, 3, 125, 'notable', 'Shroom Kin', null, 'pet', 0.08, 2, -2.8, -4.56, '{dr_damp}', null, 1, null),
('dr_rot_feeder', 'druid', 'sporemother', null, 3, 126, 'notable', 'Rot Feeder', null, 'lifesteal', 0.03, 2, -1.52, -5.13, '{dr_toxic}', null, 1, null),
('dr_sporemother', 'druid', 'sporemother', null, 4, 127, 'keystone', 'Sporemother', null, 'pet', 0.3, 1, -2.56, -5.76, '{dr_shroom_kin,dr_rot_feeder}', 'sporemother', 20, null),
('dr_deep_network', 'druid', 'sporemother', null, 4, 128, 'minor', 'Deep Network', null, 'heal_power', 0.04, 2, -3.54, -5.54, '{dr_shroom_kin}', null, 1, null),
('dr_mould', 'druid', 'sporemother', null, 4, 129, 'minor', 'Mould', null, 'spen', 0.012, 2, -1.75, -6.34, '{dr_rot_feeder}', null, 1, null),
('dr_queen_of_the_deep', 'druid', 'sporemother', null, 5, 130, 'keystone', 'Queen of the Deep', null, 'spell_pct', 0.18, 1, -3.03, -6.81, '{dr_sporemother}', 'sporemother', 35, null),
('bd_first_note', 'bard', null, null, 1, 0, 'root', 'First Note', null, 'crit', 0.005, 1, 0, 0, '{}', null, 1, null),
('bd_loud', 'bard', 'warchanter', null, 1, 1, 'minor', 'Loud', null, 'skill_pct', 0.035, 3, 0, -2.3, '{bd_first_note}', null, 1, null),
('bd_broad_chest', 'bard', 'warchanter', null, 1, 2, 'minor', 'Broad Chest', null, 'hp_pct', 0.035, 3, 0, -3.3, '{bd_loud,bd_deep_water}', null, 1, null),
('bd_war_song', 'bard', 'warchanter', null, 2, 3, 'minor', 'War Song', null, 'atk_pct', 0.03, 3, -0.5, -4.3, '{bd_broad_chest}', null, 1, null),
('bd_battle_rhythm', 'bard', 'warchanter', null, 2, 4, 'minor', 'Battle Rhythm', null, 'double_strike', 0.035, 3, 0.5, -4.3, '{bd_broad_chest}', null, 1, null),
('bd_warchant', 'bard', 'warchanter', null, 3, 5, 'notable', 'Warchant', null, 'skill_pct', 0.05, 2, -0.7, -5.3, '{bd_war_song}', null, 1, null),
('bd_shoulder_to_shoulder', 'bard', 'warchanter', null, 3, 6, 'notable', 'Shoulder to Shoulder', null, 'def_pct', 0.05, 2, 0.7, -5.3, '{bd_battle_rhythm}', null, 1, null),
('bd_warchanter', 'bard', 'warchanter', null, 4, 7, 'keystone', 'Warchanter', null, 'atk_pct', 0.12, 1, 0, -6.3, '{bd_warchant,bd_shoulder_to_shoulder}', 'warchanter', 20, null),
('bd_iron_lungs', 'bard', 'warchanter', null, 4, 8, 'minor', 'Iron Lungs', null, 'tenacity', 0.03, 2, -0.98, -6.5, '{bd_warchant}', null, 1, null),
('bd_blood_song', 'bard', 'warchanter', null, 4, 9, 'minor', 'Blood Song', null, 'lifesteal', 0.02, 2, 0.98, -6.5, '{bd_shoulder_to_shoulder}', null, 1, null),
('bd_voice_of_war', 'bard', 'warchanter', null, 5, 10, 'keystone', 'Voice of War', null, 'skill_pct', 0.2, 1, 0, -7.45, '{bd_warchanter}', 'warchanter', 35, null),
('bd_charm', 'bard', 'enchanter', null, 1, 11, 'minor', 'Charm', null, 'weaken', 0.03, 3, -0.48, 2.25, '{bd_first_note}', null, 1, null),
('bd_pretty_voice', 'bard', 'enchanter', null, 1, 12, 'minor', 'Pretty Voice', null, 'skill_pct', 0.035, 3, -0.69, 3.23, '{bd_charm}', null, 1, null),
('bd_allure', 'bard', 'enchanter', null, 2, 13, 'minor', 'Allure', null, 'weaken', 0.03, 3, -0.4, 4.31, '{bd_pretty_voice}', null, 1, null),
('bd_smile', 'bard', 'enchanter', null, 2, 14, 'minor', 'Smile', null, 'dodge', 0.01, 3, -1.38, 4.1, '{bd_pretty_voice}', null, 1, null),
('bd_glamour', 'bard', 'enchanter', null, 3, 15, 'notable', 'Glamour', null, 'weaken', 0.04, 2, -0.42, 5.33, '{bd_allure}', null, 1, null),
('bd_persuasion', 'bard', 'enchanter', null, 3, 16, 'notable', 'Persuasion', null, 'skill_pct', 0.05, 2, -1.79, 5.04, '{bd_smile}', null, 1, null),
('bd_enchanter', 'bard', 'enchanter', null, 4, 17, 'keystone', 'Enchanter', null, 'weaken', 0.12, 1, -1.31, 6.16, '{bd_glamour,bd_persuasion}', 'enchanter', 20, null),
('bd_admirers', 'bard', 'enchanter', null, 4, 18, 'minor', 'Admirers', null, 'gold_pct', 0.05, 2, -0.39, 6.56, '{bd_glamour}', null, 1, null),
('bd_poise', 'bard', 'enchanter', null, 4, 19, 'minor', 'Poise', null, 'tenacity', 0.03, 2, -2.31, 6.15, '{bd_persuasion}', null, 1, null),
('bd_irresistible', 'bard', 'enchanter', null, 5, 20, 'keystone', 'Irresistible', null, 'skill_pct', 0.2, 1, -1.55, 7.29, '{bd_enchanter}', 'enchanter', 35, null),
('bd_heavy_sticks', 'bard', 'battledrummer', null, 1, 21, 'minor', 'Heavy Sticks', null, 'skill_pct', 0.035, 3, 1.71, -1.54, '{bd_first_note}', null, 1, null),
('bd_steady_hands', 'bard', 'battledrummer', null, 1, 22, 'minor', 'Steady Hands', null, 'acc', 0.015, 3, 2.45, -2.21, '{bd_heavy_sticks}', null, 1, null),
('bd_booming', 'bard', 'battledrummer', null, 2, 23, 'minor', 'Booming', null, 'weaken', 0.03, 3, 2.86, -3.25, '{bd_steady_hands}', null, 1, null),
('bd_thick_arms', 'bard', 'battledrummer', null, 2, 24, 'minor', 'Thick Arms', null, 'hp_pct', 0.035, 3, 3.53, -2.51, '{bd_steady_hands}', null, 1, null),
('bd_drummer', 'bard', 'battledrummer', null, 3, 25, 'notable', 'Drummer', null, 'skill_pct', 0.05, 2, 3.47, -4.07, '{bd_booming}', null, 1, null),
('bd_cadence', 'bard', 'battledrummer', null, 3, 26, 'notable', 'Cadence', null, 'double_strike', 0.04, 2, 4.41, -3.03, '{bd_thick_arms}', null, 1, null),
('bd_battledrummer', 'bard', 'battledrummer', null, 4, 27, 'keystone', 'Battledrummer', null, 'skill_pct', 0.15, 1, 4.68, -4.22, '{bd_drummer,bd_cadence}', 'battledrummer', 20, null),
('bd_endurance', 'bard', 'battledrummer', null, 4, 28, 'minor', 'Endurance', null, 'tenacity', 0.03, 2, 4.17, -5.08, '{bd_drummer}', null, 1, null),
('bd_big_drum', 'bard', 'battledrummer', null, 4, 29, 'minor', 'Big Drum', null, 'def_pct', 0.035, 2, 5.49, -3.62, '{bd_cadence}', null, 1, null),
('bd_heartbeat_of_war', 'bard', 'battledrummer', null, 5, 30, 'keystone', 'Heartbeat of War', null, 'crit_dmg', 0.4, 1, 5.54, -4.99, '{bd_battledrummer}', 'battledrummer', 35, null),
('bd_sharp_notes', 'bard', 'dissonant', null, 1, 31, 'minor', 'Sharp Notes', null, 'skill_pct', 0.035, 3, -1.35, 1.86, '{bd_first_note}', null, 1, null),
('bd_ringing', 'bard', 'dissonant', null, 1, 32, 'minor', 'Ringing', null, 'crit', 0.012, 3, -1.94, 2.67, '{bd_sharp_notes,bd_pretty_voice}', null, 1, null),
('bd_shrill', 'bard', 'dissonant', null, 2, 33, 'minor', 'Shrill', null, 'spen', 0.012, 3, -2.12, 3.77, '{bd_ringing}', null, 1, null),
('bd_calloused_ears', 'bard', 'dissonant', null, 2, 34, 'minor', 'Calloused Ears', null, 'hp_pct', 0.035, 3, -2.93, 3.18, '{bd_ringing}', null, 1, null),
('bd_dissonance', 'bard', 'dissonant', null, 3, 35, 'notable', 'Dissonance', null, 'skill_pct', 0.05, 2, -2.55, 4.7, '{bd_shrill}', null, 1, null),
('bd_echo', 'bard', 'dissonant', null, 3, 36, 'notable', 'Echo', null, 'crit_dmg', 0.12, 2, -3.68, 3.88, '{bd_calloused_ears}', null, 1, null),
('bd_dissonant', 'bard', 'dissonant', null, 4, 37, 'keystone', 'Dissonant', null, 'skill_pct', 0.15, 1, -3.7, 5.1, '{bd_dissonance,bd_echo}', 'dissonant', 20, null),
('bd_tinnitus', 'bard', 'dissonant', null, 4, 38, 'minor', 'Tinnitus', null, 'weaken', 0.03, 2, -3.03, 5.83, '{bd_dissonance}', null, 1, null),
('bd_earplugs', 'bard', 'dissonant', null, 4, 39, 'minor', 'Earplugs', null, 'res_all', 0.025, 2, -4.61, 4.68, '{bd_echo}', null, 1, null),
('bd_shattering_voice', 'bard', 'dissonant', null, 5, 40, 'keystone', 'Shattering Voice', null, 'crit_dmg', 0.4, 1, -4.38, 6.03, '{bd_dissonant}', 'dissonant', 35, null),
('bd_masks', 'bard', 'mummer', null, 1, 41, 'minor', 'Masks', null, 'dodge', 0.01, 3, -2.29, 0.24, '{bd_first_note}', null, 1, null),
('bd_costumes', 'bard', 'mummer', null, 1, 42, 'minor', 'Costumes', null, 'def_pct', 0.035, 3, -3.28, 0.34, '{bd_masks}', null, 1, null),
('bd_stagecraft', 'bard', 'mummer', null, 2, 43, 'minor', 'Stagecraft', null, 'pet', 0.05, 3, -4.22, 0.95, '{bd_costumes}', null, 1, null),
('bd_smoke', 'bard', 'mummer', null, 2, 44, 'minor', 'Smoke', null, 'dodge', 0.01, 3, -4.33, -0.05, '{bd_costumes}', null, 1, null),
('bd_double', 'bard', 'mummer', null, 3, 45, 'notable', 'Double', null, 'pet', 0.08, 2, -5.2, 1.25, '{bd_stagecraft}', null, 1, null),
('bd_quick_change', 'bard', 'mummer', null, 3, 46, 'notable', 'Quick Change', null, 'hp_pct', 0.05, 2, -5.34, -0.14, '{bd_smoke}', null, 1, null),
('bd_mummer', 'bard', 'mummer', null, 4, 47, 'keystone', 'Mummer', null, 'dodge', 0.06, 1, -6.27, 0.66, '{bd_double,bd_quick_change}', 'mummer', 20, null),
('bd_trapdoor', 'bard', 'mummer', null, 4, 48, 'minor', 'Trapdoor', null, 'first_strike', 0.15, 2, -6.36, 1.65, '{bd_double}', null, 1, null),
('bd_applause', 'bard', 'mummer', null, 4, 49, 'minor', 'Applause', null, 'gold_pct', 0.05, 2, -6.57, -0.3, '{bd_quick_change}', null, 1, null),
('bd_master_of_masks', 'bard', 'mummer', null, 5, 50, 'keystone', 'Master of Masks', null, 'pet', 0.3, 1, -7.41, 0.78, '{bd_mummer}', 'mummer', 35, null),
('bd_strong_lungs', 'bard', null, 'Voice', 1, 51, 'minor', 'Strong Lungs', null, 'hp_pct', 0.035, 3, 0.94, -2.1, '{bd_first_note}', null, 1, null),
('bd_stage_presence', 'bard', null, 'Voice', 2, 52, 'minor', 'Stage Presence', null, 'def_pct', 0.035, 3, 1.36, -3.06, '{bd_strong_lungs,bd_broad_chest,bd_steady_hands}', null, 1, null),
('bd_thick_skin', 'bard', null, 'Voice', 3, 53, 'minor', 'Thick Skin', null, 'res_all', 0.025, 3, 1.38, -4.09, '{bd_stage_presence}', null, 1, null),
('bd_hecklers', 'bard', null, 'Voice', 3, 54, 'minor', 'Hecklers', null, 'tenacity', 0.03, 3, 2.11, -3.77, '{bd_stage_presence}', null, 1, null),
('bd_big_voice', 'bard', null, 'Voice', 4, 55, 'notable', 'Big Voice', null, 'hp_pct', 0.05, 2, 2.14, -4.8, '{bd_thick_skin,bd_hecklers}', null, 1, null),
('bd_iron_throat', 'bard', null, 'Voice', 5, 56, 'notable', 'Iron Throat', null, 'def_pct', 0.05, 2, 2.52, -5.66, '{bd_big_voice}', null, 25, null),
('bd_quick_fingers', 'bard', null, 'Tempo', 1, 57, 'minor', 'Quick Fingers', null, 'double_strike', 0.035, 3, 2.29, 0.24, '{bd_first_note}', null, 1, null),
('bd_rhythm', 'bard', null, 'Tempo', 2, 58, 'minor', 'Rhythm', null, 'skill_pct', 0.035, 3, 3.33, 0.35, '{bd_quick_fingers,bd_good_memory,bd_nimble}', null, 1, null),
('bd_sharp_ear', 'bard', null, 'Tempo', 3, 59, 'minor', 'Sharp Ear', null, 'crit', 0.012, 3, 4.32, 0.05, '{bd_rhythm}', null, 1, null),
('bd_tempo', 'bard', null, 'Tempo', 3, 60, 'minor', 'Tempo', null, 'double_strike', 0.035, 3, 4.23, 0.85, '{bd_rhythm}', null, 1, null),
('bd_showstopper', 'bard', null, 'Tempo', 4, 61, 'notable', 'Showstopper', null, 'crit_dmg', 0.12, 2, 5.22, 0.55, '{bd_sharp_ear,bd_tempo}', null, 1, null),
('bd_virtuoso', 'bard', null, 'Tempo', 5, 62, 'notable', 'Virtuoso', null, 'skill_pct', 0.05, 2, 6.17, 0.65, '{bd_showstopper}', null, 25, null),
('bd_passing_hat', 'bard', null, 'Tips', 1, 63, 'minor', 'Passing Hat', null, 'gold_pct', 0.05, 3, 0.48, 2.25, '{bd_first_note}', null, 1, null),
('bd_tall_tales', 'bard', null, 'Tips', 2, 64, 'minor', 'Tall Tales', null, 'xp_pct', 0.04, 3, 0.7, 3.28, '{bd_passing_hat,bd_hearth,bd_pretty_voice}', null, 1, null),
('bd_fans', 'bard', null, 'Tips', 3, 65, 'minor', 'Fans', null, 'loot_pct', 0.06, 3, 1.29, 4.12, '{bd_tall_tales}', null, 1, null),
('bd_tour', 'bard', null, 'Tips', 3, 66, 'minor', 'Tour', null, 'hunt_speed', 0.03, 3, 0.5, 4.29, '{bd_tall_tales}', null, 1, null),
('bd_royal_patron', 'bard', null, 'Tips', 4, 67, 'notable', 'Royal Patron', null, 'gold_pct', 0.08, 2, 1.09, 5.14, '{bd_fans,bd_tour}', null, 1, null),
('bd_legend', 'bard', null, 'Tips', 5, 68, 'notable', 'Legend', null, 'boss_pct', 0.08, 2, 1.29, 6.06, '{bd_royal_patron}', null, 25, null),
('bd_soothing_voice', 'bard', null, 'Harmony', 1, 69, 'minor', 'Soothing Voice', null, 'heal_power', 0.04, 3, -1.99, 1.15, '{bd_first_note}', null, 1, null),
('bd_breath_control', 'bard', null, 'Harmony', 2, 70, 'minor', 'Breath Control', null, 'mregen', 0.003, 3, -2.9, 1.67, '{bd_soothing_voice,bd_ringing,bd_costumes}', null, 1, null),
('bd_warm_up', 'bard', null, 'Harmony', 3, 71, 'minor', 'Warm Up', null, 'regen', 0.002, 3, -3.52, 2.5, '{bd_breath_control}', null, 1, null),
('bd_lullaby', 'bard', null, 'Harmony', 3, 72, 'minor', 'Lullaby', null, 'weaken', 0.03, 3, -3.92, 1.8, '{bd_breath_control}', null, 1, null),
('bd_chorus', 'bard', null, 'Harmony', 4, 73, 'notable', 'Chorus', null, 'heal_power', 0.06, 2, -4.55, 2.62, '{bd_warm_up,bd_lullaby}', null, 1, null),
('bd_perfect_pitch', 'bard', null, 'Harmony', 5, 74, 'notable', 'Perfect Pitch', null, 'mregen', 0.003, 2, -5.37, 3.1, '{bd_chorus}', null, 25, null),
('bd_light_step', 'bard', null, 'Footwork', 1, 75, 'minor', 'Light Step', null, 'dodge', 0.01, 3, -1.71, -1.54, '{bd_first_note}', null, 1, null),
('bd_dance', 'bard', null, 'Footwork', 2, 76, 'minor', 'Dance', null, 'dodge', 0.01, 3, -2.49, -2.24, '{bd_light_step,bd_tumbling,bd_deep_water}', null, 1, null),
('bd_stage_fighting', 'bard', null, 'Footwork', 3, 77, 'minor', 'Stage Fighting', null, 'atk_pct', 0.03, 3, -3.46, -2.58, '{bd_dance}', null, 1, null),
('bd_exit_stage_left', 'bard', null, 'Footwork', 3, 78, 'minor', 'Exit Stage Left', null, 'first_strike', 0.15, 3, -2.93, -3.17, '{bd_dance}', null, 1, null),
('bd_swagger', 'bard', null, 'Footwork', 4, 79, 'notable', 'Swagger', null, 'acc', 0.02, 2, -3.9, -3.51, '{bd_stage_fighting,bd_exit_stage_left}', null, 1, null),
('bd_dancing_master', 'bard', null, 'Footwork', 5, 80, 'notable', 'Dancing Master', null, 'dodge', 0.015, 2, -4.61, -4.15, '{bd_swagger}', null, 25, null),
('bd_old_tales', 'bard', 'lorekeeper', null, 1, 81, 'minor', 'Old Tales', null, 'skill_pct', 0.035, 3, 2.19, -0.71, '{bd_first_note}', null, 1, null),
('bd_good_memory', 'bard', 'lorekeeper', null, 1, 82, 'minor', 'Good Memory', null, 'mregen', 0.003, 3, 3.14, -1.02, '{bd_old_tales,bd_steady_hands}', null, 1, null),
('bd_storyteller', 'bard', 'lorekeeper', null, 2, 83, 'minor', 'Storyteller', null, 'crit_dmg', 0.1, 3, 3.94, -1.8, '{bd_good_memory}', null, 1, null),
('bd_ink', 'bard', 'lorekeeper', null, 2, 84, 'minor', 'Ink', null, 'xp_pct', 0.04, 3, 4.24, -0.85, '{bd_good_memory}', null, 1, null),
('bd_sagaman', 'bard', 'lorekeeper', null, 3, 85, 'notable', 'Sagaman', null, 'skill_pct', 0.05, 2, 4.82, -2.3, '{bd_storyteller}', null, 1, null),
('bd_tall_tale', 'bard', 'lorekeeper', null, 3, 86, 'notable', 'Tall Tale', null, 'heal_power', 0.06, 2, 5.26, -0.97, '{bd_ink}', null, 1, null),
('bd_lorekeeper', 'bard', 'lorekeeper', null, 4, 87, 'keystone', 'Lorekeeper', null, 'crit_dmg', 0.35, 1, 5.99, -1.95, '{bd_sagaman,bd_tall_tale}', 'lorekeeper', 20, null),
('bd_old_scrolls', 'bard', 'lorekeeper', null, 4, 88, 'minor', 'Old Scrolls', null, 'res_all', 0.025, 2, 5.88, -2.94, '{bd_sagaman}', null, 1, null),
('bd_long_breath', 'bard', 'lorekeeper', null, 4, 89, 'minor', 'Long Breath', null, 'hp_pct', 0.035, 2, 6.48, -1.08, '{bd_tall_tale}', null, 1, null),
('bd_keeper_of_legends', 'bard', 'lorekeeper', null, 5, 90, 'keystone', 'Keeper of Legends', null, 'skill_pct', 0.2, 1, 7.09, -2.3, '{bd_lorekeeper}', 'lorekeeper', 35, null),
('bd_light_blade', 'bard', 'bladesinger', null, 1, 91, 'minor', 'Light Blade', null, 'double_strike', 0.035, 3, 1.99, 1.15, '{bd_first_note}', null, 1, null),
('bd_nimble', 'bard', 'bladesinger', null, 1, 92, 'minor', 'Nimble', null, 'dodge', 0.01, 3, 2.86, 1.65, '{bd_light_blade}', null, 1, null),
('bd_quick_cut', 'bard', 'bladesinger', null, 2, 93, 'minor', 'Quick Cut', null, 'crit', 0.012, 3, 3.97, 1.72, '{bd_nimble}', null, 1, null),
('bd_spinning', 'bard', 'bladesinger', null, 2, 94, 'minor', 'Spinning', null, 'double_strike', 0.035, 3, 3.47, 2.58, '{bd_nimble}', null, 1, null),
('bd_bladesong', 'bard', 'bladesinger', null, 3, 95, 'notable', 'Bladesong', null, 'skill_pct', 0.05, 2, 4.94, 2.04, '{bd_quick_cut}', null, 1, null),
('bd_grace', 'bard', 'bladesinger', null, 3, 96, 'notable', 'Grace', null, 'dodge', 0.015, 2, 4.24, 3.26, '{bd_spinning}', null, 1, null),
('bd_bladesinger', 'bard', 'bladesinger', null, 4, 97, 'keystone', 'Bladesinger', null, 'double_strike', 0.12, 1, 5.46, 3.15, '{bd_bladesong,bd_grace}', 'bladesinger', 20, null),
('bd_showmanship', 'bard', 'bladesinger', null, 4, 98, 'minor', 'Showmanship', null, 'crit_dmg', 0.1, 2, 6.12, 2.4, '{bd_bladesong}', null, 1, null),
('bd_footwork', 'bard', 'bladesinger', null, 4, 99, 'minor', 'Footwork', null, 'dodge', 0.01, 2, 5.14, 4.1, '{bd_grace}', null, 1, null),
('bd_dancing_death', 'bard', 'bladesinger', null, 5, 100, 'keystone', 'Dancing Death', null, 'crit_dmg', 0.4, 1, 6.45, 3.72, '{bd_bladesinger}', 'bladesinger', 35, null),
('bd_warm_voice', 'bard', 'hearthsinger', null, 1, 101, 'minor', 'Warm Voice', null, 'heal_power', 0.04, 3, 1.35, 1.86, '{bd_first_note}', null, 1, null),
('bd_hearth', 'bard', 'hearthsinger', null, 1, 102, 'minor', 'Hearth', null, 'hp_pct', 0.035, 3, 1.94, 2.67, '{bd_warm_voice,bd_nimble}', null, 1, null),
('bd_kindness', 'bard', 'hearthsinger', null, 2, 103, 'minor', 'Kindness', null, 'heal_power', 0.04, 3, 2.93, 3.18, '{bd_hearth}', null, 1, null),
('bd_shelter', 'bard', 'hearthsinger', null, 2, 104, 'minor', 'Shelter', null, 'res_all', 0.025, 3, 2.12, 3.77, '{bd_hearth}', null, 1, null),
('bd_homely', 'bard', 'hearthsinger', null, 3, 105, 'notable', 'Homely', null, 'heal_power', 0.06, 2, 3.68, 3.88, '{bd_kindness}', null, 1, null),
('bd_hearthstone', 'bard', 'hearthsinger', null, 3, 106, 'notable', 'Hearthstone', null, 'def_pct', 0.05, 2, 2.55, 4.7, '{bd_shelter}', null, 1, null),
('bd_hearthsinger', 'bard', 'hearthsinger', null, 4, 107, 'keystone', 'Hearthsinger', null, 'heal_power', 0.2, 1, 3.7, 5.1, '{bd_homely,bd_hearthstone}', 'hearthsinger', 20, null),
('bd_bread_and_salt', 'bard', 'hearthsinger', null, 4, 108, 'minor', 'Bread and Salt', null, 'regen', 0.002, 2, 4.61, 4.68, '{bd_homely}', null, 1, null),
('bd_long_evenings', 'bard', 'hearthsinger', null, 4, 109, 'minor', 'Long Evenings', null, 'mregen', 0.003, 2, 3.03, 5.83, '{bd_hearthstone}', null, 1, null),
('bd_heart_of_home', 'bard', 'hearthsinger', null, 5, 110, 'keystone', 'Heart of Home', null, 'hp_pct', 0.2, 1, 4.38, 6.03, '{bd_hearthsinger}', 'hearthsinger', 35, null),
('bd_lucky', 'bard', 'jester', null, 1, 111, 'minor', 'Lucky', null, 'crit', 0.012, 3, -2.19, -0.71, '{bd_first_note}', null, 1, null),
('bd_tumbling', 'bard', 'jester', null, 1, 112, 'minor', 'Tumbling', null, 'dodge', 0.01, 3, -3.14, -1.02, '{bd_lucky,bd_costumes}', null, 1, null),
('bd_knife_tricks', 'bard', 'jester', null, 2, 113, 'minor', 'Knife Tricks', null, 'crit_dmg', 0.1, 3, -4.24, -0.85, '{bd_tumbling}', null, 1, null),
('bd_fools_gold', 'bard', 'jester', null, 2, 114, 'minor', 'Fool''s Gold', null, 'gold_pct', 0.05, 3, -3.94, -1.8, '{bd_tumbling}', null, 1, null),
('bd_wild_card', 'bard', 'jester', null, 3, 115, 'notable', 'Wild Card', null, 'crit', 0.02, 2, -5.26, -0.97, '{bd_knife_tricks}', null, 1, null),
('bd_rubber_bones', 'bard', 'jester', null, 3, 116, 'notable', 'Rubber Bones', null, 'tenacity', 0.03, 2, -4.82, -2.3, '{bd_fools_gold}', null, 1, null),
('bd_jester', 'bard', 'jester', null, 4, 117, 'keystone', 'Jester', null, 'crit', 0.06, 1, -5.99, -1.95, '{bd_wild_card,bd_rubber_bones}', 'jester', 20, null),
('bd_slapstick', 'bard', 'jester', null, 4, 118, 'minor', 'Slapstick', null, 'skill_pct', 0.035, 2, -6.48, -1.08, '{bd_wild_card}', null, 1, null),
('bd_pockets', 'bard', 'jester', null, 4, 119, 'minor', 'Pockets', null, 'loot_pct', 0.06, 2, -5.88, -2.94, '{bd_rubber_bones}', null, 1, null),
('bd_king_of_fools', 'bard', 'jester', null, 5, 120, 'keystone', 'King of Fools', null, 'crit_dmg', 0.4, 1, -7.09, -2.3, '{bd_jester}', 'jester', 35, null),
('bd_sweet_voice', 'bard', 'siren', null, 1, 121, 'minor', 'Sweet Voice', null, 'skill_pct', 0.035, 3, -0.94, -2.1, '{bd_first_note}', null, 1, null),
('bd_deep_water', 'bard', 'siren', null, 1, 122, 'minor', 'Deep Water', null, 'lifesteal', 0.02, 3, -1.34, -3.01, '{bd_sweet_voice}', null, 1, null),
('bd_cold_tide', 'bard', 'siren', null, 2, 123, 'minor', 'Cold Tide', null, 'weaken', 0.03, 3, -2.21, -3.72, '{bd_deep_water}', null, 1, null),
('bd_sea_skin', 'bard', 'siren', null, 2, 124, 'minor', 'Sea Skin', null, 'res_all', 0.025, 3, -1.29, -4.13, '{bd_deep_water}', null, 1, null),
('bd_siren_call', 'bard', 'siren', null, 3, 125, 'notable', 'Siren Call', null, 'lifesteal', 0.03, 2, -2.8, -4.56, '{bd_cold_tide}', null, 1, null),
('bd_salt', 'bard', 'siren', null, 3, 126, 'notable', 'Salt', null, 'hp_pct', 0.05, 2, -1.52, -5.13, '{bd_sea_skin}', null, 1, null),
('bd_siren', 'bard', 'siren', null, 4, 127, 'keystone', 'Siren', null, 'lifesteal', 0.05, 1, -2.56, -5.76, '{bd_siren_call,bd_salt}', 'siren', 20, null),
('bd_rocks', 'bard', 'siren', null, 4, 128, 'minor', 'Rocks', null, 'def_pct', 0.035, 2, -3.54, -5.54, '{bd_siren_call}', null, 1, null),
('bd_foam', 'bard', 'siren', null, 4, 129, 'minor', 'Foam', null, 'dodge', 0.01, 2, -1.75, -6.34, '{bd_salt}', null, 1, null),
('bd_queen_of_the_deep_song', 'bard', 'siren', null, 5, 130, 'keystone', 'Queen of the Deep Song', null, 'skill_pct', 0.2, 1, -3.03, -6.81, '{bd_siren}', 'siren', 35, null)
on conflict (id) do update set name = excluded.name, effect = excluded.effect, per_rank = excluded.per_rank, x = excluded.x, y = excluded.y, links = excluded.links;

-- masteries
insert into public.masteries (id, class, subclass, name, flavor, effects, sort) values
('m_lord_of_death', 'necromancer', null, 'Lord of Death', null, '{"spell_pct":0.2,"pet":0.15}', 0),
('m_phylactery', 'necromancer', null, 'Phylactery', null, '{"hp_pct":0.15,"res_all":0.1}', 1),
('m_black_sacrament', 'necromancer', null, 'Black Sacrament', null, '{"lifesteal":0.08,"spell_pct":0.1,"hp_pct":-0.1}', 2),
('m_gravedigger', 'necromancer', null, 'Gravedigger', null, '{"gold_pct":0.25,"loot_pct":0.25,"xp_pct":0.1}', 3),
('m_skeleton_king', 'necromancer', 'gravelord', 'Skeleton King', null, '{"pet":0.4,"hp_pct":0.05}', 4),
('m_bone_legion', 'necromancer', 'gravelord', 'Bone Legion', null, '{"pet":0.2,"spell_pct":0.15}', 5),
('m_frozen_throne', 'necromancer', 'lichborn', 'Frozen Throne', null, '{"spell_pct":0.2,"res_all":0.08}', 6),
('m_deathless', 'necromancer', 'lichborn', 'Deathless', null, '{"hp_pct":0.2,"tenacity":0.1}', 7),
('m_abominable', 'necromancer', 'fleshweaver', 'Abominable', null, '{"hp_pct":0.2,"pet":0.2}', 8),
('m_butcher_of_the_vale', 'necromancer', 'fleshweaver', 'Butcher of the Vale', null, '{"spell_pct":0.15,"lifesteal":0.05}', 9),
('m_wraithlord', 'necromancer', 'wraithbinder', 'Wraithlord', null, '{"pet":0.25,"weaken":0.1}', 10),
('m_between_worlds', 'necromancer', 'wraithbinder', 'Between Worlds', null, '{"dodge":0.06,"lifesteal":0.06}', 11),
('m_unholy_champion', 'necromancer', 'deathknight', 'Unholy Champion', null, '{"skill_pct":0.2,"lifesteal":0.05}', 12),
('m_black_knight', 'necromancer', 'deathknight', 'Black Knight', null, '{"def_pct":0.2,"hp_pct":0.1}', 13),
('m_patient_zero', 'necromancer', 'pestilent', 'Patient Zero', null, '{"spell_pct":0.25,"spen":0.04}', 14),
('m_contagion', 'necromancer', 'pestilent', 'Contagion', null, '{"weaken":0.12,"res_all":0.08}', 15),
('m_bloodbound', 'necromancer', 'sanguinist', 'Bloodbound', null, '{"lifesteal":0.08,"hp_pct":0.1}', 16),
('m_red_tithe', 'necromancer', 'sanguinist', 'Red Tithe', null, '{"spell_pct":0.2,"crit_dmg":0.2,"hp_pct":-0.1}', 17),
('m_swarm_lord', 'necromancer', 'rotcaller', 'Swarm Lord', null, '{"pet":0.3,"spell_pct":0.05}', 18),
('m_carrion_king', 'necromancer', 'rotcaller', 'Carrion King', null, '{"lifesteal":0.06,"hp_pct":0.1}', 19),
('m_curse_weaver', 'necromancer', 'hexdoctor', 'Curse Weaver', null, '{"weaken":0.15,"spell_pct":0.1}', 20),
('m_lucky_bones', 'necromancer', 'hexdoctor', 'Lucky Bones', null, '{"crit":0.05,"crit_dmg":0.25}', 21),
('m_grim_reaper', 'necromancer', 'soulreaver', 'Grim Reaper', null, '{"crit_dmg":0.3,"skill_pct":0.1}', 22),
('m_soul_harvest', 'necromancer', 'soulreaver', 'Soul Harvest', null, '{"lifesteal":0.06,"crit":0.04}', 23),
('m_heart_of_the_forest', 'druid', null, 'Heart of the Forest', null, '{"hp_pct":0.15,"heal_power":0.2}', 0),
('m_shapeless', 'druid', null, 'Shapeless', null, '{"skill_pct":0.15,"spell_pct":0.15}', 1),
('m_moonkin', 'druid', null, 'Moonkin', null, '{"spell_pct":0.25,"def_pct":-0.1}', 2),
('m_wanderer_of_the_wild', 'druid', null, 'Wanderer of the Wild', null, '{"hunt_speed":0.1,"loot_pct":0.25,"xp_pct":0.1}', 3),
('m_cave_bear', 'druid', 'ursine', 'Cave Bear', null, '{"hp_pct":0.25,"def_pct":0.1}', 4),
('m_ironfur', 'druid', 'ursine', 'Ironfur', null, '{"def_pct":0.2,"res_all":0.08}', 5),
('m_leader_of_the_pack', 'druid', 'packrunner', 'Leader of the Pack', null, '{"crit":0.06,"crit_dmg":0.25}', 6),
('m_swift_hunter', 'druid', 'packrunner', 'Swift Hunter', null, '{"double_strike":0.1,"dodge":0.05}', 7),
('m_stormstag', 'druid', 'thunderhoof', 'Stormstag', null, '{"skill_pct":0.2,"crit":0.04}', 8),
('m_lightning_rod', 'druid', 'thunderhoof', 'Lightning Rod', null, '{"res_all":0.1,"hp_pct":0.1}', 9),
('m_werebeast', 'druid', 'moonfang', 'Werebeast', null, '{"skill_pct":0.2,"lifesteal":0.04}', 10),
('m_silver_moon', 'druid', 'moonfang', 'Silver Moon', null, '{"crit":0.05,"def_pct":0.1}', 11),
('m_beastmaster_of_the_wild', 'druid', 'feralbond', 'Beastmaster of the Wild', null, '{"pet":0.35,"hp_pct":0.05}', 12),
('m_one_pack', 'druid', 'feralbond', 'One Pack', null, '{"pet":0.15,"skill_pct":0.15}', 13),
('m_oaken_heart', 'druid', 'ancient', 'Oaken Heart', null, '{"hp_pct":0.2,"thorns":0.2}', 14),
('m_petrified_wood', 'druid', 'ancient', 'Petrified Wood', null, '{"def_pct":0.25,"res_all":0.05}', 15),
('m_gardener', 'druid', 'bloomcaller', 'Gardener', null, '{"heal_power":0.4,"mregen":0.01}', 16),
('m_rose_wall', 'druid', 'bloomcaller', 'Rose Wall', null, '{"res_all":0.1,"hp_pct":0.15}', 17),
('m_bramble_crown', 'druid', 'thornweaver', 'Bramble Crown', null, '{"spell_pct":0.2,"weaken":0.06}', 18),
('m_hedge_knight', 'druid', 'thornweaver', 'Hedge Knight', null, '{"thorns":0.25,"def_pct":0.1}', 19),
('m_tempest_lord', 'druid', 'stormwarden', 'Tempest Lord', null, '{"spell_pct":0.25,"crit":0.03}', 20),
('m_weatherwise', 'druid', 'stormwarden', 'Weatherwise', null, '{"mregen":0.02,"spen":0.06}', 21),
('m_fungal_host', 'druid', 'sporemother', 'Fungal Host', null, '{"pet":0.25,"spell_pct":0.1}', 22),
('m_underground', 'druid', 'sporemother', 'Underground', null, '{"lifesteal":0.05,"heal_power":0.2}', 23),
('m_headliner', 'bard', null, 'Headliner', null, '{"skill_pct":0.2,"crit":0.04}', 0),
('m_troubadour', 'bard', null, 'Troubadour', null, '{"heal_power":0.25,"hp_pct":0.1}', 1),
('m_rockstar', 'bard', null, 'Rockstar', null, '{"crit_dmg":0.35,"def_pct":-0.1}', 2),
('m_wandering_minstrel', 'bard', null, 'Wandering Minstrel', null, '{"gold_pct":0.3,"hunt_speed":0.1,"xp_pct":0.1}', 3),
('m_warsinger', 'bard', 'warchanter', 'Warsinger', null, '{"atk_pct":0.15,"skill_pct":0.1}', 4),
('m_iron_chorus', 'bard', 'warchanter', 'Iron Chorus', null, '{"hp_pct":0.15,"def_pct":0.1}', 5),
('m_drum_major', 'bard', 'battledrummer', 'Drum Major', null, '{"skill_pct":0.2,"acc":0.05}', 6),
('m_marching_line', 'bard', 'battledrummer', 'Marching Line', null, '{"def_pct":0.15,"res_all":0.06}', 7),
('m_saga_singer', 'bard', 'lorekeeper', 'Saga Singer', null, '{"crit_dmg":0.3,"skill_pct":0.1}', 8),
('m_living_memory', 'bard', 'lorekeeper', 'Living Memory', null, '{"heal_power":0.2,"mregen":0.02}', 9),
('m_blade_dancer', 'bard', 'bladesinger', 'Blade Dancer', null, '{"double_strike":0.12,"dodge":0.04}', 10),
('m_fencers_song', 'bard', 'bladesinger', 'Fencer''s Song', null, '{"crit":0.05,"crit_dmg":0.25}', 11),
('m_hearthkeeper', 'bard', 'hearthsinger', 'Hearthkeeper', null, '{"heal_power":0.4,"hp_pct":0.05}', 12),
('m_shelter_of_song', 'bard', 'hearthsinger', 'Shelter of Song', null, '{"res_all":0.1,"def_pct":0.15}', 13),
('m_charmer', 'bard', 'enchanter', 'Charmer', null, '{"weaken":0.15,"dodge":0.04}', 14),
('m_silver_tongue', 'bard', 'enchanter', 'Silver Tongue', null, '{"skill_pct":0.2,"gold_pct":0.15}', 15),
('m_noisemaker', 'bard', 'dissonant', 'Noisemaker', null, '{"skill_pct":0.25,"crit":0.03}', 16),
('m_shatterer', 'bard', 'dissonant', 'Shatterer', null, '{"crit_dmg":0.3,"spen":0.05}', 17),
('m_thousand_faces', 'bard', 'mummer', 'Thousand Faces', null, '{"dodge":0.07,"pet":0.15}', 18),
('m_theatre_of_shadows', 'bard', 'mummer', 'Theatre of Shadows', null, '{"pet":0.25,"def_pct":0.1}', 19),
('m_lucky_fool', 'bard', 'jester', 'Lucky Fool', null, '{"crit":0.07,"crit_dmg":0.2}', 20),
('m_court_jester', 'bard', 'jester', 'Court Jester', null, '{"dodge":0.05,"gold_pct":0.2,"skill_pct":0.1}', 21),
('m_drowner', 'bard', 'siren', 'Drowner', null, '{"lifesteal":0.07,"skill_pct":0.1}', 22),
('m_sea_witch', 'bard', 'siren', 'Sea Witch', null, '{"weaken":0.1,"res_all":0.08}', 23)
on conflict (id) do update set name = excluded.name, effects = excluded.effects, subclass = excluded.subclass;

-- subclass drills at the Class Master
insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort) values
('necromancer_role_bonelord', 'necromancer', 'class', 'Command of the Dead', 'Bonelord only. Your raised dead hit harder.', 'skill_dmg', 0.03, 5, 450, 10, 4, 'bonelord', null, 19),
('necromancer_role_plaguebringer', 'necromancer', 'class', 'Contagion', 'Plaguebringer only. Every cooldown is shorter.', 'cdr', 0.02, 5, 450, 10, 4, 'plaguebringer', null, 20),
('druid_role_wildshaper', 'druid', 'class', 'Second Skin', 'Wildshaper only. More skill damage.', 'skill_dmg', 0.03, 5, 450, 10, 4, 'wildshaper', null, 19),
('druid_role_grovewarden', 'druid', 'class', 'Deep Roots', 'Grovewarden only. Every cooldown is shorter.', 'cdr', 0.02, 5, 450, 10, 4, 'grovewarden', null, 20),
('bard_role_skald', 'bard', 'class', 'War Drums', 'Skald only. More skill damage.', 'skill_dmg', 0.03, 5, 450, 10, 4, 'skald', null, 19),
('bard_role_trickster', 'bard', 'class', 'Sleight of Hand', 'Trickster only. Every cooldown is shorter.', 'cdr', 0.02, 5, 450, 10, 4, 'trickster', null, 20)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Class Master: the same seven drills every class has, and a study for each class-wide mastery
-- ---------------------------------------------------------------------------
insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort)
select replace(t.id, 'monk_', c.cls || '_'), c.cls, t.kind, t.name, t.blurb, t.effect, t.per_rank, t.max_rank, t.cost, t.req_level, t.req_step, null, null, t.sort
  from public.trainings t, (values ('necromancer'), ('druid'), ('bard')) c(cls)
 where t.master = 'monk' and t.role is null and t.mastery is null
on conflict (id) do nothing;
insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort)
select 'study_' || m.id, m.class, 'class', 'Study: ' || m.name, 'The bonuses of the ' || m.name || ' mastery grow while you wear it.',
       'mastery_one', 0.10, 3, 400, 12, 6, null, m.id, 20 + m.sort
  from public.masteries m
 where m.class in ('necromancer', 'druid', 'bard') and m.subclass is null
on conflict (id) do nothing;
