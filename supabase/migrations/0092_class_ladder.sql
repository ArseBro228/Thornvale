-- v0.13.8: the three-tier ladder. Class at level 5, subclass at level 10, specialization at level 20.
--
-- * Subclass (new, table class_roles, characters.role): two per class, each a role with a package of
--   strengths and costs written straight onto the stat sheet (role_fx -> char_stats) and four skills of
--   its own for levels 10 to 19.
-- * Specialization: the 25 existing ones (table subclasses), now chosen at level 20 from the ones under
--   your subclass. Their eight skills move to levels 20, 22, 24, 27, 30, 33, 36 and 40.
-- * The second specialization is gone.
-- * One-time: every hero's skill tree points come back; skills a hero may no longer use are refunded
--   (gold, skill points and Ancient Tomes); heroes of level 20+ keep their specialization and get the
--   subclass above it.
-- Re-runnable.

create table if not exists public.class_roles (
  id text primary key, class text not null, name text not null, role text not null, blurb text not null,
  effects jsonb not null default '{}'::jsonb, sort int not null default 0);
alter table public.class_roles enable row level security;
drop policy if exists "content is public" on public.class_roles;
create policy "content is public" on public.class_roles for select using (true);
grant select on public.class_roles to anon, authenticated;

alter table public.characters add column if not exists role text;
alter table public.subclasses add column if not exists role text;
create table if not exists public.migration_flags (id text primary key, done_at timestamptz not null default now());

insert into public.class_roles (id, class, name, role, blurb, effects, sort) values
  ('guardian', 'warden', 'Guardian', 'Tank',
   'Stands in front and does not fall. More armor, health, block and tenacity, and with a shield in hand every blow lands a quarter harder.',
   '{"def_pct": 0.20, "hp_pct": 0.15, "block": 0.10, "tenacity": 0.10, "shield_dmg": 0.25}', 1),
  ('warlord', 'warden', 'Warlord', 'Melee damage',
   'Ends fights with heavy blows. More damage and crits, thinner armor.',
   '{"dmg_pct": 0.18, "crit": 0.05, "def_pct": -0.10}', 2),
  ('elementalist', 'arcanist', 'Elementalist', 'Burst spells',
   'Fire, frost and lightning thrown as hard as possible. More spell damage and spell penetration, less health.',
   '{"dmg_pct": 0.12, "spen": 0.10, "hp_pct": -0.05}', 3),
  ('occultist', 'arcanist', 'Occultist', 'Curses and control',
   'Wears the enemy down with curses and growing things, and outlasts it. Steadier mana, tenacity and stronger shields.',
   '{"dmg_pct": 0.04, "tenacity": 0.10, "mregen": 0.02, "heal_pow": 0.15, "hp_pct": 0.05}', 4),
  ('marksman', 'ranger', 'Marksman', 'Ranged damage',
   'Wins from a distance with aimed shots and trained beasts. More damage, accuracy and crits, less dodge.',
   '{"dmg_pct": 0.10, "acc": 0.10, "crit": 0.05, "dodge": -0.05}', 5),
  ('stalker', 'ranger', 'Stalker', 'Skirmisher',
   'Close, fast and hard to hit. More dodge, speed and double strikes, less health.',
   '{"dmg_pct": 0.04, "dodge": 0.08, "speed": 0.15, "double": 0.05, "hp_pct": -0.05}', 6),
  ('shepherd', 'priest', 'Shepherd', 'Healer',
   'Keeps the party alive. Much stronger healing and shields, more health and mana recovery, far less damage.',
   '{"heal_pow": 0.30, "hp_pct": 0.10, "mregen": 0.02, "dmg_pct": -0.15}', 7),
  ('purifier', 'priest', 'Purifier', 'Holy damage',
   'Burns the unclean. More spell damage and spell penetration, weaker healing.',
   '{"dmg_pct": 0.12, "spen": 0.10, "heal_pow": -0.15}', 8),
  ('striker', 'monk', 'Striker', 'Melee damage',
   'Fists and feet, one opening after another. More damage, speed and crits, thinner armor.',
   '{"dmg_pct": 0.10, "speed": 0.15, "crit": 0.05, "def_pct": -0.10}', 9),
  ('sage', 'monk', 'Sage', 'Support and endurance',
   'Balance before force. More health, armor, tenacity and healing, less damage.',
   '{"hp_pct": 0.10, "def_pct": 0.10, "tenacity": 0.10, "heal_pow": 0.20, "dmg_pct": -0.10}', 10)
on conflict (id) do update set class = excluded.class, name = excluded.name, role = excluded.role, blurb = excluded.blurb,
  effects = excluded.effects, sort = excluded.sort;

update public.subclasses s set role = m.role from (values
  ('bulwark', 'guardian'), ('thornguard', 'guardian'), ('warbringer', 'warlord'), ('bloodsworn', 'warlord'), ('stormhammer', 'warlord'),
  ('emberwright', 'elementalist'), ('frostbinder', 'elementalist'), ('stormcaller', 'elementalist'), ('hexweaver', 'occultist'), ('rootcaller', 'occultist'),
  ('sharpshooter', 'marksman'), ('beastmaster', 'marksman'), ('shadowstalker', 'stalker'), ('venomfang', 'stalker'), ('windrunner', 'stalker'),
  ('lightbringer', 'shepherd'), ('oracle', 'shepherd'), ('inquisitor', 'purifier'), ('zealot', 'purifier'), ('shadowpriest', 'purifier'),
  ('iron_fist', 'striker'), ('shadow_palm', 'striker'), ('ember_ascetic', 'striker'), ('lotus_sage', 'sage'), ('staffmaster', 'sage')
) m(id, role) where s.id = m.id and s.role is distinct from m.role;

create or replace function public.role_level() returns int language sql immutable as $$ select 10 $$;
create or replace function public.spec_level() returns int language sql immutable as $$ select 20 $$;
create or replace function public.class_level() returns int language sql immutable as $$ select 5 $$;

-- What the subclass adds to the stat sheet (read by char_stats).
create or replace function public.role_fx(cid uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce((select r.effects from public.characters c join public.class_roles r on r.id = c.role and r.class = c.class
                    where c.id = cid), '{}'::jsonb)
$$;

-- ---------------------------------------------------------------------------
-- One-time: move every hero onto the ladder (before skill levels and prices change)
-- ---------------------------------------------------------------------------
do $$
declare r record; n int; lost record;
begin
  if exists (select 1 from public.migration_flags where id = 'v0138_ladder') then return; end if;
  -- Every skill tree point comes back.
  delete from public.character_perks;
  for r in select * from public.characters where class is not null loop
    -- Skills of a specialization the hero will no longer have (the second one, or any below level 20):
    -- gold, skill points and tomes come back.
    for lost in
      select cs.skill_id, s.unlock_gold, s.tome from public.character_skills cs join public.skills s on s.id = cs.skill_id
       where cs.character_id = r.id and s.scope = 'subclass'
         and (r.level < 20 or s.subclass is distinct from r.subclass)
    loop
      update public.characters set gold = least(2000000000, gold::bigint + lost.unlock_gold)::int where id = r.id;
      if lost.tome then
        insert into public.inventory (character_id, item_id, equipped) values (r.id, 'ancient_tome', false);
      end if;
      delete from public.character_skills where character_id = r.id and skill_id = lost.skill_id;
    end loop;
    update public.characters c
       set subclass2 = null,
           role = case when r.level >= 10 and r.subclass is not null then (select s.role from public.subclasses s where s.id = r.subclass) else null end,
           subclass = case when r.level >= 20 then r.subclass else null end
     where c.id = r.id;
  end loop;
  -- Specialization skills a level 20+ hero keeps but is now too low for: refunded the same way.
  for lost in
    select cs.character_id, cs.skill_id, s.unlock_gold, s.tome
      from public.character_skills cs join public.skills s on s.id = cs.skill_id join public.characters c on c.id = cs.character_id
     where s.scope = 'subclass'
       and c.level < (array[20,22,24,27,30,33,36,40])[(select count(*) from public.skills o where o.scope = 'subclass' and o.subclass = s.subclass
                                                        and (o.min_level, o.id) <= (s.min_level, s.id))::int]
  loop
    update public.characters set gold = least(2000000000, gold::bigint + lost.unlock_gold)::int where id = lost.character_id;
    if lost.tome then
      insert into public.inventory (character_id, item_id, equipped) values (lost.character_id, 'ancient_tome', false);
    end if;
    delete from public.character_skills where character_id = lost.character_id and skill_id = lost.skill_id;
  end loop;
  -- Specialization skills move to levels 20 to 40, in their old order.
  update public.skills s set min_level = v.lvl, unlock_gold = public.skill_cost(v.lvl)
    from (select o.id, (array[20,22,24,27,30,33,36,40])[least(8, row_number() over (partition by o.subclass order by o.min_level, o.id))::int] lvl
            from public.skills o where o.scope = 'subclass') v
   where v.id = s.id;
  insert into public.migration_flags (id) values ('v0138_ladder');
end $$;

-- Class trainers take pupils from level 5.
update public.quests set min_level = public.class_level() where reward_class is not null and min_level < public.class_level();

-- ---------------------------------------------------------------------------
-- Subclass skills: four each, levels 10, 13, 16 and 19
-- ---------------------------------------------------------------------------
alter table public.skills add column if not exists role text references public.class_roles(id);
alter table public.skills drop constraint if exists skills_scope_check;
alter table public.skills add constraint skills_scope_check
  check (scope in ('universal', 'class', 'subclass', 'classless', 'wanderer', 'role'));
insert into public.skills (id, class, name, description, min_level, cooldown, sort, scope, role, kind, mana, unlock_gold,
                           mult, hits, crit, stun, heal_pct, mana_pct, weak_pct, weak_turns, exec_below, exec_mult,
                           dot_pct, dot_turns, guard, drain_pct, shield_pct, skill_points, dmg_type, buff_k, buff_add, buff_turns)
select v.id, r.class, v.name, v.description, v.lvl, v.cd, 500 + row_number() over (), 'role', v.role, v.kind, v.mana, public.skill_cost(v.lvl),
       v.mult, v.hits, v.crit, v.stun, v.heal, v.mana_pct, v.weak, v.weak_t, v.exec_below, v.exec_mult,
       v.dot, v.dot_t, v.guard, v.drain, v.shield, 1, v.dtype, v.buff_k, v.buff_add, v.buff_t
from (values
  -- id, role, name, description, lvl, cd, kind, mana, mult, hits, crit, stun, heal, mana_pct, weak, weak_t, exec_below, exec_mult, dot, dot_t, guard, drain, shield, dtype, buff_k, buff_add, buff_t
  ('r_shield_charge', 'guardian', 'Shield Charge', 'Slam into the monster for 120% damage. It misses its next attack.', 10, 6, 'physical', 20, 1.2, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 'physical', null, 0, 0),
  ('r_taunting_roar', 'guardian', 'Taunting Roar', 'The monster is 25% weaker for 3 turns.', 13, 6, 'support', 22, 0, 1, false, false, 0, 0, 0.25, 3, 0, 0, 0, 0, false, 0, 0, 'physical', null, 0, 0),
  ('r_second_wind', 'guardian', 'Hold the Line', 'Recover 30% of your max HP.', 16, 8, 'support', 28, 0, 1, false, false, 0.30, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 'physical', null, 0, 0),
  ('r_bulwark_stance', 'guardian', 'Bulwark Stance', '+20% to every resistance for 4 turns and a shield worth 20% of your max HP.', 19, 8, 'support', 30, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.20, 'physical', 'ward', 0.20, 4),
  ('r_cleave', 'warlord', 'Twin Sweep', 'Two sweeping blows of 80% damage each.', 10, 5, 'physical', 20, 0.8, 2, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 'physical', null, 0, 0),
  ('r_battle_cry', 'warlord', 'Battle Cry', '+25% attack for 3 turns.', 13, 7, 'support', 22, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 'physical', 'atk', 0.25, 3),
  ('r_rend', 'warlord', 'Rend', 'Hit for 110% damage and open a wound that bleeds for 35% of your attack over each of 3 turns.', 16, 6, 'physical', 26, 1.1, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 'physical', null, 0, 0),
  ('r_decapitate', 'warlord', 'Finishing Blow', 'Hit for 160% damage, or 320% if the monster is below 35% HP.', 19, 7, 'physical', 30, 1.6, 1, false, false, 0, 0, 0, 0, 0.35, 3.2, 0, 0, false, 0, 0, 'physical', null, 0, 0),
  ('r_flame_lance', 'elementalist', 'Flame Lance', 'A lance of fire for 170% damage.', 10, 4, 'magic', 24, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 'fire', null, 0, 0),
  ('r_frost_nova', 'elementalist', 'Frost Nova', 'Frost for 110% damage. The monster is 25% weaker for 2 turns.', 13, 6, 'magic', 26, 1.1, 1, false, false, 0, 0, 0.25, 2, 0, 0, 0, 0, false, 0, 0, 'frost', null, 0, 0),
  ('r_thunderclap', 'elementalist', 'Shockfall', 'Lightning for 130% damage. The monster misses its next attack.', 16, 7, 'magic', 30, 1.3, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 'lightning', null, 0, 0),
  ('r_elemental_surge', 'elementalist', 'Elemental Surge', '+30% attack and spell attack for 3 turns, and recover 15% of your mana.', 19, 9, 'support', 0, 0, 1, false, false, 0, 0.15, 0, 0, 0, 0, 0, 0, false, 0, 0, 'arcane', 'atk', 0.30, 3),
  ('r_withering_curse', 'occultist', 'Creeping Rot', 'Shadow for 60% damage, then 40% of your attack every turn for 4 turns.', 10, 5, 'magic', 22, 0.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0.40, 4, false, 0, 0, 'shadow', null, 0, 0),
  ('r_hex_of_frailty', 'occultist', 'Hex of Frailty', 'The monster is 30% weaker for 3 turns.', 13, 6, 'support', 22, 0, 1, false, false, 0, 0, 0.30, 3, 0, 0, 0, 0, false, 0, 0, 'shadow', null, 0, 0),
  ('r_soul_siphon', 'occultist', 'Soul Siphon', 'Shadow for 130% damage. You heal for half of it.', 16, 6, 'magic', 28, 1.3, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.5, 0, 'shadow', null, 0, 0),
  ('r_dark_pact', 'occultist', 'Night Bargain', 'Recover 40% of your mana and raise a shield worth 15% of your max HP.', 19, 9, 'support', 0, 0, 1, false, false, 0, 0.40, 0, 0, 0, 0, 0, 0, false, 0, 0.15, 'shadow', null, 0, 0),
  ('r_aimed_shot', 'marksman', 'Dead Eye', 'A careful shot for 90% damage that always crits.', 10, 6, 'physical', 20, 0.9, 1, true, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 'physical', null, 0, 0),
  ('r_pinning_shot', 'marksman', 'Hamstring Shot', 'Hit for 100% damage. The monster is 25% weaker for 2 turns.', 13, 5, 'physical', 20, 1.0, 1, false, false, 0, 0, 0.25, 2, 0, 0, 0, 0, false, 0, 0, 'physical', null, 0, 0),
  ('r_steady_aim', 'marksman', 'Steady Aim', '+25% critical hit chance for 3 turns.', 16, 7, 'support', 22, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 'physical', 'crit', 0.25, 3),
  ('r_piercing_volley', 'marksman', 'Piercing Volley', 'Three shots of 75% damage each.', 19, 6, 'physical', 30, 0.75, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 'physical', null, 0, 0),
  ('r_ambush', 'stalker', 'Ambush', 'Strike from the blind side for 160% damage.', 10, 5, 'physical', 20, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 'physical', null, 0, 0),
  ('r_crippling_strike', 'stalker', 'Crippling Strike', 'Hit for 100% damage. The monster misses its next attack.', 13, 7, 'physical', 22, 1.0, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 'physical', null, 0, 0),
  ('r_envenom', 'stalker', 'Envenom', 'Poison for 70% damage, then 40% of your attack every turn for 4 turns.', 16, 5, 'physical', 24, 0.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0.40, 4, false, 0, 0, 'poison', null, 0, 0),
  ('r_vanish', 'stalker', 'Vanish', 'Defend this turn, recover 15% of your max HP and gain +20% critical hit chance for 2 turns.', 19, 8, 'support', 28, 0, 1, false, false, 0.15, 0, 0, 0, 0, 0, 0, 0, true, 0, 0, 'physical', 'crit', 0.20, 2),
  ('r_mending_prayer', 'shepherd', 'Mending Prayer', 'Recover 30% of your max HP.', 10, 5, 'support', 24, 0, 1, false, false, 0.30, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 'arcane', null, 0, 0),
  ('r_sacred_ward', 'shepherd', 'Sacred Ward', 'A shield worth 30% of your max HP.', 13, 6, 'support', 26, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.30, 'arcane', null, 0, 0),
  ('r_rebuke', 'shepherd', 'Rebuke', 'Holy light for 130% damage. The monster is 20% weaker for 2 turns.', 16, 5, 'magic', 26, 1.3, 1, false, false, 0, 0, 0.20, 2, 0, 0, 0, 0, false, 0, 0, 'arcane', null, 0, 0),
  ('r_haven', 'shepherd', 'Haven', 'Defend this turn, recover 20% of your max HP and gain +20% to every resistance for 3 turns.', 19, 8, 'support', 32, 0, 1, false, false, 0.20, 0, 0, 0, 0, 0, 0, 0, true, 0, 0, 'arcane', 'ward', 0.20, 3),
  ('r_scourge', 'purifier', 'Scourge', 'Holy light for 170% damage.', 10, 4, 'magic', 22, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 'arcane', null, 0, 0),
  ('r_brand', 'purifier', 'Brand', 'Fire for 60% damage, then 40% of your attack every turn for 4 turns.', 13, 5, 'magic', 24, 0.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0.40, 4, false, 0, 0, 'fire', null, 0, 0),
  ('r_verdict', 'purifier', 'Pyre of Truth', 'Hit for 150% damage, or 300% if the monster is below 30% HP.', 16, 7, 'magic', 30, 1.5, 1, false, false, 0, 0, 0, 0, 0.30, 3.0, 0, 0, false, 0, 0, 'arcane', null, 0, 0),
  ('r_zeal', 'purifier', 'Zeal', '+30% attack and spell attack for 3 turns.', 19, 8, 'support', 24, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 'arcane', 'atk', 0.30, 3),
  ('r_one_inch_punch', 'striker', 'One-Inch Punch', 'A short, perfect blow for 170% damage.', 10, 4, 'physical', 18, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 'physical', null, 0, 0),
  ('r_rapid_blows', 'striker', 'Rapid Blows', 'Four blows of 55% damage each.', 13, 6, 'physical', 24, 0.55, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 'physical', null, 0, 0),
  ('r_stunning_palm', 'striker', 'Stunning Palm', 'Hit for 110% damage. The monster misses its next attack.', 16, 7, 'physical', 24, 1.1, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 'physical', null, 0, 0),
  ('r_tiger_stance', 'striker', 'Tiger Stance', '+25% critical hit chance for 3 turns.', 19, 8, 'support', 22, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 'physical', 'crit', 0.25, 3),
  ('r_inner_peace', 'sage', 'Inner Peace', 'Recover 20% of your max HP and 20% of your mana.', 10, 7, 'support', 0, 0, 1, false, false, 0.20, 0.20, 0, 0, 0, 0, 0, 0, false, 0, 0, 'physical', null, 0, 0),
  ('r_flowing_guard', 'sage', 'Flowing Guard', 'Defend this turn and raise a shield worth 25% of your max HP.', 13, 5, 'support', 18, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.25, 'physical', null, 0, 0),
  ('r_pressure_point', 'sage', 'Pressure Point', 'Hit for 100% damage. The monster is 30% weaker for 3 turns.', 16, 6, 'physical', 22, 1.0, 1, false, false, 0, 0, 0.30, 3, 0, 0, 0, 0, false, 0, 0, 'physical', null, 0, 0),
  ('r_balance', 'sage', 'Balance', 'Recover 15% of your max HP and gain +25% to every resistance for 4 turns.', 19, 8, 'support', 26, 0, 1, false, false, 0.15, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 'physical', 'ward', 0.25, 4)
) v(id, role, name, description, lvl, cd, kind, mana, mult, hits, crit, stun, heal, mana_pct, weak, weak_t, exec_below, exec_mult, dot, dot_t, guard, drain, shield, dtype, buff_k, buff_add, buff_t)
join public.class_roles r on r.id = v.role
on conflict (id) do update set class = excluded.class, name = excluded.name, description = excluded.description, min_level = excluded.min_level,
  cooldown = excluded.cooldown, scope = excluded.scope, role = excluded.role, kind = excluded.kind, mana = excluded.mana,
  unlock_gold = excluded.unlock_gold, mult = excluded.mult, hits = excluded.hits, crit = excluded.crit, stun = excluded.stun,
  heal_pct = excluded.heal_pct, mana_pct = excluded.mana_pct, weak_pct = excluded.weak_pct, weak_turns = excluded.weak_turns,
  exec_below = excluded.exec_below, exec_mult = excluded.exec_mult, dot_pct = excluded.dot_pct, dot_turns = excluded.dot_turns,
  guard = excluded.guard, drain_pct = excluded.drain_pct, shield_pct = excluded.shield_pct, dmg_type = excluded.dmg_type,
  buff_k = excluded.buff_k, buff_add = excluded.buff_add, buff_turns = excluded.buff_turns;

-- ---------------------------------------------------------------------------
-- Rules
-- ---------------------------------------------------------------------------
-- One specialization only.
create or replace function public.has_spec(c public.characters, sub text) returns boolean language sql immutable as $$
  select sub is not null and c.subclass is not distinct from sub
$$;

create or replace function public.skill_open(c public.characters, s public.skills) returns boolean language sql immutable as $$
  select coalesce(s.scope = 'universal' or (s.scope = 'class' and s.class = c.class)
      or (s.scope = 'role' and c.class is not null and s.role is not distinct from c.role)
      or (s.scope = 'subclass' and c.class is not null and public.has_spec(c, s.subclass))
      or (s.scope = 'classless' and c.id is not null and c.class is null)
      or (s.scope = 'wanderer' and public.wanderer_open_for(c)), false)
$$;

-- A specialization must sit under the hero's subclass; leaving a class or subclass clears what hangs below it.
create or replace function public.characters_spec_guard() returns trigger language plpgsql as $$
begin
  new.subclass2 := null;
  if new.class is null or (new.role is not null and not exists (select 1 from public.class_roles r where r.id = new.role and r.class = new.class)) then
    new.role := null;
  end if;
  if new.subclass is not null and (new.role is null
       or not exists (select 1 from public.subclasses s where s.id = new.subclass and s.role = new.role)) then
    new.subclass := null;
  end if;
  return new;
end $$;
drop trigger if exists characters_spec_guard on public.characters;
create trigger characters_spec_guard before update of class, subclass, subclass2, role on public.characters
  for each row execute function public.characters_spec_guard();

create or replace function public.characters_spec_after() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.class is distinct from old.class or new.subclass is distinct from old.subclass
     or new.subclass2 is distinct from old.subclass2 or new.role is distinct from old.role then
    perform public.spec_cleanup(new.id);
    -- The subclass package changes max HP.
    update public.characters set hp = least(hp, (select max_hp from public.char_stats(new.id))) where id = new.id
       and hp > (select max_hp from public.char_stats(new.id));
  end if;
  return null;
end $$;
drop trigger if exists characters_spec_after on public.characters;
create trigger characters_spec_after after update of class, subclass, subclass2, role on public.characters
  for each row execute function public.characters_spec_after();

create or replace function public.choose_role(p_role text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; r public.class_roles;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.class is null then raise exception 'You have no class yet. Visit a trainer in the class hall'; end if;
  if c.level < public.role_level() then raise exception 'Subclasses open at level %', public.role_level(); end if;
  if c.role is not null then raise exception 'You already have a subclass. Your class trainer can change it.'; end if;
  select * into r from public.class_roles where id = p_role;
  if r.id is null or r.class <> c.class then raise exception 'That subclass is not for your class'; end if;
  perform public.set_hp(c.id, public.current_hp(c.id));
  update public.characters set role = r.id where id = c.id;
  perform public.write_log(c.id, 'level', format('You took the path of the %s.', r.name));
end $$;
revoke execute on function public.choose_role(text) from public, anon;
grant execute on function public.choose_role(text) to authenticated;

create or replace function public.choose_subclass_core(p_subclass text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; s public.subclasses;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.level < public.spec_level() then raise exception 'Specializations open at level %', public.spec_level(); end if;
  if c.role is null then raise exception 'Choose your subclass first'; end if;
  if c.subclass is not null then raise exception 'You already have a specialization. Your class trainer can change it.'; end if;
  select * into s from public.subclasses where id = p_subclass;
  if s.id is null or s.class <> c.class then raise exception 'That specialization is not for your class'; end if;
  if s.role is distinct from c.role then
    raise exception '% belongs to the % subclass', s.name, (select name from public.class_roles where id = s.role);
  end if;
  update public.characters set subclass = s.id where id = c.id;
  perform public.write_log(c.id, 'level', format('You chose to specialize in %s skills.', s.name));
end $$;

create or replace function public.choose_second_spec(p_subclass text) returns void
language plpgsql security definer set search_path = public as $$
begin
  raise exception 'A hero follows one specialization now';
end $$;

-- The trainer changes a specialization (p_which 1) within your subclass, for gold.
create or replace function public.trainer_switch_spec(p_which int, p_subclass text) returns int
language plpgsql security definer set search_path = public as $$
declare c public.characters; s public.subclasses; cost int; old text;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.class is null then raise exception 'You have no class yet. Visit a trainer in the class hall'; end if;
  perform public.city_require('trainer', c.class);
  select * into c from public.characters where id = c.id;
  if c.action = 'fight' then raise exception 'Finish your fight first'; end if;
  if p_which <> 1 then raise exception 'A hero follows one specialization now'; end if;
  old := c.subclass;
  if old is null then raise exception 'You have no specialization to switch yet'; end if;
  select * into s from public.subclasses where id = p_subclass;
  if s.id is null or s.class <> c.class then raise exception 'That specialization is not for your class'; end if;
  if s.id = c.subclass then raise exception 'You already follow %', s.name; end if;
  if s.role is distinct from c.role then
    raise exception '% belongs to the % subclass. Change your subclass first', s.name, (select name from public.class_roles where id = s.role);
  end if;
  cost := public.switch_spec_cost(c.level);
  if c.gold < cost then raise exception 'Switching costs % gold', cost; end if;
  update public.characters set subclass = s.id, gold = gold - cost where id = c.id;
  update public.characters set hp = least(hp, (select max_hp from public.char_stats(c.id))) where id = c.id;
  perform public.write_log(c.id, 'level', format('You switched from %s to %s skills (%s gold). Skills you learned stay yours.',
    (select name from public.subclasses where id = old), s.name, cost));
  return cost;
end $$;

-- The trainer changes your subclass too (same price). Your specialization is dropped with it.
create or replace function public.trainer_switch_role(p_role text) returns int
language plpgsql security definer set search_path = public as $$
declare c public.characters; r public.class_roles; cost int; old text;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.class is null then raise exception 'You have no class yet. Visit a trainer in the class hall'; end if;
  perform public.city_require('trainer', c.class);
  select * into c from public.characters where id = c.id;
  if c.action = 'fight' then raise exception 'Finish your fight first'; end if;
  old := c.role;
  if old is null then raise exception 'You have no subclass to change yet'; end if;
  select * into r from public.class_roles where id = p_role;
  if r.id is null or r.class <> c.class then raise exception 'That subclass is not for your class'; end if;
  if r.id = old then raise exception 'You are already %', r.name; end if;
  cost := public.switch_spec_cost(c.level);
  if c.gold < cost then raise exception 'Changing your subclass costs % gold', cost; end if;
  perform public.set_hp(c.id, public.current_hp(c.id));
  update public.characters set role = r.id, subclass = null, gold = gold - cost where id = c.id;
  update public.characters set hp = least(hp, (select max_hp from public.char_stats(c.id))) where id = c.id;
  perform public.write_log(c.id, 'level', format('You left the %s for the %s (%s gold). Choose a specialization again when you are ready.',
    (select name from public.class_roles where id = old), r.name, cost));
  return cost;
end $$;
revoke execute on function public.trainer_switch_role(text) from public, anon;
grant execute on function public.trainer_switch_role(text) to authenticated;

-- Resetting the tree no longer drops your subclass (only the specialization, as before).
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;  -- already patched
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- The client reads the hero's subclass and the new levels from its state.
select pg_temp.patch('public.get_my_state_core()'::regprocedure,
$a$'server_time', now(),$a$,
$b$'server_time', now(),
    'role_level', public.role_level(), 'spec_level', public.spec_level(), 'class_level', public.class_level(),$b$);
