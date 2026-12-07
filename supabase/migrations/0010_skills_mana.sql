-- v0.1.8: skills and mana.
-- Skills are universal, class or subclass skills. Each must be learned (level + gold,
-- the strongest also an Ancient Tome from a boss) and then equipped in a limited
-- number of slots (2, +1 every 5 levels, max 8). Most skills cost mana. Mana is full
-- at the start of every fight and recovers a little each turn. Intellect raises
-- maximum mana and adds 1.5% magic skill damage per point.

-- ---------------------------------------------------------------------------
-- Skill data
-- ---------------------------------------------------------------------------

alter table public.skills alter column class drop not null;
alter table public.skills
  add column scope       text not null default 'class' check (scope in ('universal','class','subclass')),
  add column subclass    text references public.subclasses(id),
  add column kind        text not null default 'physical' check (kind in ('physical','magic','support')),
  add column mana        int not null default 0,
  add column unlock_gold int not null default 0,
  add column tome        boolean not null default false,
  -- effect: damage = mult x attack per hit (magic skills also x magic power)
  add column mult        numeric not null default 0,
  add column hits        int not null default 1,
  add column crit        boolean not null default false,
  add column stun        boolean not null default false,
  add column heal_pct    numeric not null default 0,
  add column mana_pct    numeric not null default 0,
  add column weak_pct    numeric not null default 0,
  add column weak_turns  int not null default 0,
  add column exec_below  numeric not null default 0,
  add column exec_mult   numeric not null default 0,
  add column dot_pct     numeric not null default 0,
  add column dot_turns   int not null default 0,
  add column guard       boolean not null default false,
  add column drain_pct   numeric not null default 0,
  add column shield_pct  numeric not null default 0;

-- Gold to learn a skill of a given level.
create or replace function public.skill_cost(lvl int) returns int
language sql immutable as $$ select case when lvl <= 1 then 20 else round(15 * power(lvl, 1.6))::int end $$;

-- The original nine class skills, now data-driven.
update public.skills set mana = 10, mult = 1.2, stun = true where id = 'bash';
update public.skills set mana = 20, kind = 'support', heal_pct = 0.25 where id = 'rally';
update public.skills set mana = 18, mult = 1.5, exec_below = 0.3, exec_mult = 3.0 where id = 'execute';
update public.skills set mana = 12, kind = 'magic', mult = 2.0 where id = 'firebolt';
update public.skills set mana = 18, kind = 'magic', weak_pct = 0.5, weak_turns = 2 where id = 'frostward';
update public.skills set mana = 25, kind = 'magic', mult = 0.8, hits = 3 where id = 'barrage';
update public.skills set mana = 10, mult = 1.0, crit = true where id = 'aimed';
update public.skills set mana = 15, mult = 1.0, weak_pct = 0.3, weak_turns = 3 where id = 'cripple';
update public.skills set mana = 25, mult = 0.55, hits = 4 where id = 'volley';
update public.skills set unlock_gold = public.skill_cost(min_level) where scope = 'class';
update public.skills set unlock_gold = 0 where min_level = 1;

insert into public.skills (id, scope, class, subclass, name, description, min_level, cooldown, sort, kind, mana, tome,
                           mult, hits, crit, stun, heal_pct, mana_pct, weak_pct, weak_turns, exec_below, exec_mult,
                           dot_pct, dot_turns, guard, drain_pct, shield_pct) values
-- Universal: anyone can learn these.
('heavy_blow',  'universal', null, null, 'Heavy Blow', 'Hit for 160% damage.', 1, 3, 10, 'physical', 10, false,
  1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0),
('second_wind', 'universal', null, null, 'Second Wind', 'Recover 20% of your max HP.', 3, 6, 11, 'support', 15, false,
  0, 1, false, false, 0.2, 0, 0, 0, 0, 0, 0, 0, false, 0, 0),
('quick_jab',   'universal', null, null, 'Quick Jab', 'Two fast hits of 70% damage.', 4, 2, 12, 'physical', 8, false,
  0.7, 2, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0),
('focus',       'universal', null, null, 'Focus', 'Recover 40% of your max mana. Costs no mana.', 6, 8, 13, 'support', 0, false,
  0, 1, false, false, 0, 0.4, 0, 0, 0, 0, 0, 0, false, 0, 0),
('iron_skin',   'universal', null, null, 'Iron Skin', 'A shield that absorbs damage equal to 20% of your max HP.', 8, 6, 14, 'support', 15, false,
  0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.2),
('throw_sand',  'universal', null, null, 'Throw Sand', 'The monster deals 40% less damage for 2 turns.', 12, 6, 15, 'support', 12, false,
  0, 1, false, false, 0, 0, 0.4, 2, 0, 0, 0, 0, false, 0, 0),
('poison_blade','universal', null, null, 'Poisoned Blade', 'Hit for 80% damage and poison it: 30% damage every turn for 4 turns.', 16, 6, 16, 'physical', 20, false,
  0.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0.3, 4, false, 0, 0),
-- Class skills, later tiers.
('shield_wall', 'class', 'warden', null, 'Shield Wall', 'Defend this turn and raise a shield worth 35% of your max HP.', 15, 6, 4, 'support', 25, false,
  0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.35),
('earthshaker', 'class', 'warden', null, 'Earthshaker', 'Hit for 180% damage and stun.', 22, 6, 5, 'physical', 30, false,
  1.8, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0),
('unbreakable', 'class', 'warden', null, 'Unbreakable', 'Recover 40% of your max HP and raise a shield worth 30%.', 30, 9, 6, 'support', 40, true,
  0, 1, false, false, 0.4, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.3),
('chain_lightning','class','arcanist', null, 'Chain Lightning', 'Three bolts of 90% magic damage.', 15, 5, 4, 'magic', 30, false,
  0.9, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0),
('immolate',    'class', 'arcanist', null, 'Immolate', 'Hit for 150% magic damage and set it alight: 60% every turn for 3 turns.', 22, 6, 5, 'magic', 35, false,
  1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0.6, 3, false, 0, 0),
('starfall',    'class', 'arcanist', null, 'Starfall', 'Five falling stars of 90% magic damage.', 30, 8, 6, 'magic', 55, true,
  0.9, 5, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0),
('poison_arrow','class', 'ranger', null, 'Poison Arrow', 'Hit for 100% damage and poison it: 40% every turn for 4 turns.', 15, 5, 4, 'physical', 22, false,
  1.0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.4, 4, false, 0, 0),
('hunters_mark','class', 'ranger', null, 'Hunter''s Mark', 'Hit for 120% damage; it deals 40% less damage for 3 turns.', 22, 6, 5, 'physical', 28, false,
  1.2, 1, false, false, 0, 0, 0.4, 3, 0, 0, 0, 0, false, 0, 0),
('deadeye',     'class', 'ranger', null, 'Deadeye', 'Three guaranteed critical shots of 100% damage.', 30, 8, 6, 'physical', 50, true,
  1.0, 3, true, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0),
-- Subclass skills.
('bastion',     'subclass', null, 'bulwark', 'Bastion', 'Defend this turn and raise a shield worth 50% of your max HP.', 8, 6, 20, 'support', 25, false,
  0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.5),
('fortress',    'subclass', null, 'bulwark', 'Fortress', 'Recover 30% of your max HP; it deals 50% less damage for 3 turns.', 18, 8, 21, 'support', 40, true,
  0, 1, false, false, 0.3, 0, 0.5, 3, 0, 0, 0, 0, false, 0, 0),
('briar_lash',  'subclass', null, 'thornguard', 'Briar Lash', 'Hit for 140% damage and drain 30% of it as HP.', 8, 4, 20, 'physical', 18, false,
  1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.3, 0),
('thorn_nova',  'subclass', null, 'thornguard', 'Thorn Nova', 'Four bursts of thorns at 70% damage, and a shield worth 20% of your max HP.', 18, 7, 21, 'physical', 40, true,
  0.7, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.2),
('cleave',      'subclass', null, 'warbringer', 'Cleave', 'Two heavy swings of 110% damage.', 8, 4, 20, 'physical', 18, false,
  1.1, 2, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0),
('decapitate',  'subclass', null, 'warbringer', 'Decapitate', 'Hit for 200% damage, or 400% if it is below 40% HP.', 18, 7, 21, 'physical', 40, true,
  2.0, 1, false, false, 0, 0, 0, 0, 0.4, 4.0, 0, 0, false, 0, 0),
('fireball',    'subclass', null, 'emberwright', 'Fireball', 'Hit for 280% magic damage.', 8, 4, 20, 'magic', 25, false,
  2.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0),
('inferno',     'subclass', null, 'emberwright', 'Inferno', 'Hit for 200% magic damage and burn it: 80% every turn for 4 turns.', 18, 7, 21, 'magic', 50, true,
  2.0, 1, false, false, 0, 0, 0, 0, 0, 0, 0.8, 4, false, 0, 0),
('soul_drain',  'subclass', null, 'hexweaver', 'Soul Drain', 'Hit for 150% magic damage and drain 60% of it as HP.', 8, 4, 20, 'magic', 22, false,
  1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.6, 0),
('withering',   'subclass', null, 'hexweaver', 'Withering Curse', 'It deals 60% less damage for 4 turns and withers: 50% damage every turn for 4 turns.', 18, 8, 21, 'magic', 45, true,
  0, 1, false, false, 0, 0, 0.6, 4, 0, 0, 0.5, 4, false, 0, 0),
('grasping_roots','subclass', null, 'rootcaller', 'Grasping Roots', 'Hit for 100% magic damage and root it: it skips its next attack.', 8, 4, 20, 'magic', 20, false,
  1.0, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0),
('wild_growth', 'subclass', null, 'rootcaller', 'Wild Growth', 'Recover 35% of your max HP while thorny vines deal 50% magic damage every turn for 4 turns.', 18, 8, 21, 'magic', 45, true,
  0, 1, false, false, 0.35, 0, 0, 0, 0, 0, 0.5, 4, false, 0, 0),
('piercing_shot','subclass', null, 'sharpshooter', 'Piercing Shot', 'A guaranteed critical hit of 220% damage.', 8, 5, 20, 'physical', 25, false,
  2.2, 1, true, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0),
('killshot',    'subclass', null, 'sharpshooter', 'Killshot', 'A critical hit of 150%, or 500% if it is below 35% HP.', 18, 8, 21, 'physical', 45, true,
  1.5, 1, true, false, 0, 0, 0, 0, 0.35, 5.0, 0, 0, false, 0, 0),
('shadowstep',  'subclass', null, 'shadowstalker', 'Shadowstep', 'Three quick cuts of 60% damage, then a shield worth 15% of your max HP.', 8, 4, 20, 'physical', 18, false,
  0.6, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.15),
('thousand_cuts','subclass', null, 'shadowstalker', 'Thousand Cuts', 'Six cuts of 45% damage. Each can crit.', 18, 7, 21, 'physical', 40, true,
  0.45, 6, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0),
('maul',        'subclass', null, 'beastmaster', 'Maul', 'Your wolf mauls it twice for 100% damage and it staggers: it skips its next attack.', 8, 5, 20, 'physical', 22, false,
  1.0, 2, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0),
('pack_hunt',   'subclass', null, 'beastmaster', 'Pack Hunt', 'The pack strikes four times for 80% damage; it deals 30% less damage for 2 turns.', 18, 7, 21, 'physical', 45, true,
  0.8, 4, false, false, 0, 0, 0.3, 2, 0, 0, 0, 0, false, 0, 0);

update public.skills set unlock_gold = public.skill_cost(min_level) where unlock_gold = 0 and min_level > 1;
update public.skills set unlock_gold = 20 where id = 'heavy_blow';

-- Tomes: needed (and used up) to learn the strongest skills. Bosses drop them.
alter table public.item_templates drop constraint item_templates_slot_check;
alter table public.item_templates add constraint item_templates_slot_check
  check (slot in ('weapon','armor','trinket','backpack','tome'));
insert into public.item_templates (id, name, slot, rarity, min_level, value, flavor) values
('ancient_tome', 'Ancient Tome', 'tome', 'epic', 1, 120, 'Its pages turn by themselves to the part you need.');
insert into public.monster_loot (monster_id, item_id)
select id, 'ancient_tome' from public.monsters where kind = 'boss';

-- ---------------------------------------------------------------------------
-- Learned skills
-- ---------------------------------------------------------------------------

create table public.character_skills (
  character_id uuid not null references public.characters(id) on delete cascade,
  skill_id     text not null references public.skills(id),
  equipped     boolean not null default false,
  learned_at   timestamptz not null default now(),
  primary key (character_id, skill_id)
);
alter table public.character_skills enable row level security;  -- read through get_my_state only

-- Everyone keeps the class skills they could already use, equipped.
insert into public.character_skills (character_id, skill_id, equipped)
select c.id, s.id, true from public.characters c
  join public.skills s on s.scope = 'class' and s.class = c.class and s.min_level <= least(c.level, 10);

-- New heroes start with their first class skill.
create or replace function public.starter_skill() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.character_skills (character_id, skill_id, equipped)
  select new.id, s.id, true from public.skills s where s.scope = 'class' and s.class = new.class and s.min_level = 1
  on conflict do nothing;
  return new;
end $$;
create trigger starter_skill after insert on public.characters
  for each row execute function public.starter_skill();

create or replace function public.skill_slots(lvl int) returns int
language sql immutable as $$ select least(8, 2 + lvl / 5) $$;

create or replace function public.max_mana(intellect int, lvl int, cls text) returns int
language sql immutable as $$
  select 30 + intellect * 4 + lvl * 2 + case when cls = 'arcanist' then 20 else 0 end
$$;

create or replace function public.magic_power(intellect int) returns numeric
language sql immutable as $$ select round(1 + intellect * 0.015, 3) $$;

-- Can this hero use (and learn) this skill?
create or replace function public.skill_open(c public.characters, s public.skills) returns boolean
language sql immutable as $$
  select s.scope = 'universal' or (s.scope = 'class' and s.class = c.class)
      or (s.scope = 'subclass' and s.subclass is not distinct from c.subclass and c.subclass is not null)
$$;

create or replace function public.learn_skill(p_skill text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; s public.skills; tome_id bigint; used int;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  select * into s from public.skills where id = p_skill;
  if s.id is null then raise exception 'No such skill'; end if;
  if not public.skill_open(c, s) then raise exception 'That skill is not for your class or subclass'; end if;
  if c.level < s.min_level then raise exception 'You need level % to learn %', s.min_level, s.name; end if;
  if exists (select 1 from public.character_skills where character_id = c.id and skill_id = s.id) then
    raise exception 'You already know %', s.name;
  end if;
  if c.gold < s.unlock_gold then raise exception '% costs % gold', s.name, s.unlock_gold; end if;
  if s.tome then
    select id into tome_id from public.inventory
     where character_id = c.id and item_id = 'ancient_tome' and not equipped order by id limit 1;
    if tome_id is null then raise exception '% also needs an Ancient Tome. Bosses drop them', s.name; end if;
    delete from public.inventory where id = tome_id;
  end if;
  update public.characters set gold = gold - s.unlock_gold where id = c.id;
  select count(*) into used from public.character_skills cs join public.skills k on k.id = cs.skill_id
   where cs.character_id = c.id and cs.equipped and public.skill_open(c, k);
  insert into public.character_skills (character_id, skill_id, equipped)
  values (c.id, s.id, used < public.skill_slots(c.level));
  perform public.write_log(c.id, 'level', format('You learned %s%s.', s.name,
    case when used < public.skill_slots(c.level) then ' and equipped it' else '. Equip it on the Skills tab' end));
end $$;

create or replace function public.equip_skill(p_skill text, p_equip boolean) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; s public.skills; used int;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.action = 'fight' then raise exception 'Finish your fight first'; end if;
  select k.* into s from public.character_skills cs join public.skills k on k.id = cs.skill_id
   where cs.character_id = c.id and cs.skill_id = p_skill;
  if s.id is null then raise exception 'You have not learned that skill'; end if;
  if p_equip then
    if not public.skill_open(c, s) then raise exception 'Your current subclass cannot use %', s.name; end if;
    select count(*) into used from public.character_skills cs join public.skills k on k.id = cs.skill_id
     where cs.character_id = c.id and cs.equipped and cs.skill_id <> p_skill and public.skill_open(c, k);
    if used >= public.skill_slots(c.level) then
      raise exception 'All % skill slots are full. Unequip a skill first', public.skill_slots(c.level);
    end if;
  end if;
  update public.character_skills set equipped = p_equip where character_id = c.id and skill_id = p_skill;
end $$;

-- ---------------------------------------------------------------------------
-- Combat
-- ---------------------------------------------------------------------------

alter table public.battles
  add column mana      int not null default 0,
  add column max_mana  int not null default 0,
  add column shield    int not null default 0,
  add column dot_dmg   int not null default 0,
  add column dot_turns int not null default 0;

-- Equipped skills the hero in this battle can use.
create or replace function public.battle_skills(b public.battles) returns setof public.skills
language sql stable security definer set search_path = public as $$
  select s.* from public.character_skills cs
    join public.skills s on s.id = cs.skill_id
    join public.characters c on c.id = cs.character_id
   where cs.character_id = b.character_id and cs.equipped and public.skill_open(c, s)
     and s.min_level <= coalesce((b.hero ->> 'level')::int, 1)
   order by s.scope = 'universal', s.min_level, s.sort
$$;

-- The best ready skill right now (used by the Skills shortcut and by auto-combat).
create or replace function public.pick_skill(b public.battles) returns text
language sql stable security definer set search_path = public as $$
  select s.id from public.battle_skills(b) s
   where coalesce((b.skill_cds ->> s.id)::int, 0) = 0
     and s.mana <= b.mana
     and (s.heal_pct = 0 or s.mult > 0 or b.hero_hp < b.hero_max_hp * 0.5)
     and (s.mana_pct = 0 or b.mana < b.max_mana * 0.4)
     and (s.weak_turns = 0 or s.mult > 0 or b.m_weak_turns = 0)
     and (s.shield_pct = 0 or s.mult > 0 or (b.shield = 0 and b.hero_hp < b.hero_max_hp * 0.8))
     and (s.dot_turns = 0 or s.mult > 0 or b.dot_turns = 0)
     and (not s.guard or (b.monster_heavy is not null and b.turn % b.monster_heavy = 0)
                       or b.hero_hp < b.hero_max_hp * 0.35)
   order by
     case when s.heal_pct > 0 and b.hero_hp < b.hero_max_hp * 0.5 then 100
          when s.guard and b.monster_heavy is not null and b.turn % b.monster_heavy = 0 then 95
          when s.exec_below > 0 and b.monster_hp < b.monster_max_hp * s.exec_below then 90
          when s.mana_pct > 0 then 80
          else 0 end desc,
     s.mult * s.hits * case when s.kind = 'magic' then coalesce((b.hero ->> 'magic')::numeric, 1) else 1 end
       * case when s.crit then 2 else 1 end
       + case when s.stun then 0.4 else 0 end + s.weak_pct + s.dot_pct * s.dot_turns * 0.5 desc
   limit 1
$$;

-- Uses one skill. Damage is mult x attack per hit; magic skills also x magic power.
create or replace function public.battle_use_skill(b public.battles, sk public.skills) returns public.battles
language plpgsql security definer set search_path = public as $$
declare pw numeric; m numeric; before int; heal int; got int; bits text[] := '{}';
begin
  if b.mana < sk.mana then raise exception '% needs % mana (you have %)', sk.name, sk.mana, b.mana; end if;
  b.mana := b.mana - sk.mana;
  pw := case when sk.kind = 'magic' then coalesce((b.hero ->> 'magic')::numeric, 1) else 1 end;
  m := sk.mult;
  if sk.exec_below > 0 and b.monster_hp < b.monster_max_hp * sk.exec_below then m := sk.exec_mult; end if;
  before := b.dmg_dealt;
  if m > 0 then
    for i in 1 .. greatest(1, sk.hits) loop
      exit when b.status <> 'active';
      b := public.battle_hit(b, m * pw, sk.crit, case when i = 1 then sk.name || ' hits' else sk.name || ' hits again' end);
    end loop;
  else
    b.log := b.log || public.log_entry(b.turn, 'hero', sk.name || '!');
  end if;
  if sk.drain_pct > 0 then
    heal := least(b.hero_max_hp - b.hero_hp, round((b.dmg_dealt - before) * sk.drain_pct)::int);
    if heal > 0 then b.hero_hp := b.hero_hp + heal; bits := bits || format('you drain %s HP', heal); end if;
  end if;
  if sk.heal_pct > 0 then
    heal := least(b.hero_max_hp - b.hero_hp, round(b.hero_max_hp * sk.heal_pct)::int);
    b.hero_hp := b.hero_hp + heal;
    bits := bits || format('you recover %s HP', heal);
  end if;
  if sk.mana_pct > 0 then
    got := least(b.max_mana - b.mana, round(b.max_mana * sk.mana_pct)::int);
    b.mana := b.mana + got;
    bits := bits || format('you recover %s mana', got);
  end if;
  if sk.shield_pct > 0 then
    b.shield := b.shield + round(b.hero_max_hp * sk.shield_pct)::int;
    bits := bits || format('a shield of %s rises around you', b.shield);
  end if;
  if b.status = 'active' then
    if sk.stun then b.stunned := true; bits := bits || 'it will miss its next attack'; end if;
    if sk.weak_turns > 0 then
      b.m_weak_turns := greatest(b.m_weak_turns, sk.weak_turns);
      b.m_weak_pct := greatest(case when b.m_weak_turns > 0 then b.m_weak_pct else 0 end, sk.weak_pct);
      bits := bits || format('it is %s%% weaker for %s turns', round(sk.weak_pct * 100), sk.weak_turns);
    end if;
    if sk.dot_turns > 0 then
      b.dot_dmg := greatest(1, round(public.hn(b, 'atk') * sk.dot_pct * pw))::int;
      b.dot_turns := sk.dot_turns;
      bits := bits || format('it takes %s every turn for %s turns', b.dot_dmg, sk.dot_turns);
    end if;
  end if;
  if sk.guard then
    b.guarding := true;
    b.swings_left := 0;
    bits := bits || 'you defend';
  end if;
  if array_length(bits, 1) > 0 then
    b.log := b.log || public.log_entry(b.turn, 'hero', initcap(left(array_to_string(bits, ', '), 1))
                                       || substr(array_to_string(bits, ', '), 2) || '.');
  end if;
  b.skill_cds := b.skill_cds || jsonb_build_object(sk.id, sk.cooldown);
  b.swings_left := b.swings_left - 1;
  return b;
end $$;

create or replace function public.battle_act(b public.battles, act text) returns public.battles
language plpgsql security definer set search_path = public as $$
declare heal int; chance numeric; sk public.skills; sid text;
begin
  if b.status <> 'active' then raise exception 'This fight is over'; end if;
  if act = 'defend' then act := 'guard'; end if;
  if act = 'skill' then
    sid := public.pick_skill(b);
    if sid is null then raise exception 'No skill is ready (or not enough mana)'; end if;
    act := 'skill:' || sid;
  end if;

  if act = 'attack' then
    b := public.battle_hit(b, 1, false, 'You strike');
    if b.status = 'active' and random() < public.hn(b, 'double') then
      b := public.battle_hit(b, 1, false, 'Double strike! You hit again');
    end if;
    b.swings_left := b.swings_left - 1;

  elsif act like 'skill:%' then
    sid := substr(act, 7);
    select * into sk from public.battle_skills(b) s where s.id = sid;
    if sk.id is null then raise exception 'That skill is not equipped'; end if;
    if coalesce((b.skill_cds ->> sid)::int, 0) > 0 then
      raise exception '% is ready in % turns', sk.name, (b.skill_cds ->> sid)::int;
    end if;
    b := public.battle_use_skill(b, sk);

  elsif act = 'guard' then
    b.guarding := true;
    b.swings_left := 0;
    b.log := b.log || public.log_entry(b.turn, 'hero', 'You defend.');
  elsif act = 'skip' then
    b.swings_left := 0;
    b.log := b.log || public.log_entry(b.turn, 'hero', 'You wait.');
  elsif act = 'bandage' then
    if b.bandages < 1 then raise exception 'No bandages left'; end if;
    heal := least(b.hero_max_hp - b.hero_hp, round(b.hero_max_hp * 0.3)::int);
    b.hero_hp := b.hero_hp + heal;
    b.bandages := b.bandages - 1;
    b.swings_left := 0;
    b.log := b.log || public.log_entry(b.turn, 'hero', format('You bind your wounds (+%s HP).', heal));
  elsif act = 'flee' then
    chance := least(0.9, 0.5 + public.hn(b, 'dodge'));
    b.swings_left := 0;
    if random() < chance then
      b.status := 'fled';
      b.log := b.log || public.log_entry(b.turn, 'hero', 'You slip away into the thorns.');
    else
      b.log := b.log || public.log_entry(b.turn, 'hero', 'You try to run, but it cuts you off.');
    end if;
  else
    raise exception 'Unknown action';
  end if;

  if b.status = 'active' and b.swings_left <= 0 then
    b := public.battle_monster_turn(b);
  end if;
  return b;
end $$;

create or replace function public.battle_begin_turn(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
begin
  b.turn := b.turn + 1;
  if b.turn > 40 then
    b.status := 'fled';
    b.log := b.log || public.log_entry(b.turn, 'info', format('%s loses interest and slinks away.', public.mthe(b)));
    return b;
  end if;
  b.guarding := false;
  b.skill_cd := greatest(0, b.skill_cd - 1);
  b.skill_cds := coalesce((select jsonb_object_agg(key, greatest(0, value::int - 1))
                             from jsonb_each_text(b.skill_cds)), '{}'::jsonb);
  if b.turn > 1 then
    b.mana := least(b.max_mana, b.mana + greatest(1, round(b.max_mana * 0.05))::int);
  end if;
  b.speed_meter := b.speed_meter + public.hn(b, 'speed');
  b.swings_left := greatest(1, floor(b.speed_meter)::int);
  b.speed_meter := greatest(0, b.speed_meter - b.swings_left);
  b.swings_total := b.swings_left;
  if b.monster_heavy is not null and b.turn % b.monster_heavy = 0 then
    b.log := b.log || public.log_entry(b.turn, 'monster',
      format('%s gathers itself for a crushing blow. Defend!', public.mthe(b)));
  end if;
  return b;
end $$;

create or replace function public.battle_monster_turn(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare dmg int;
begin
  if b.status <> 'active' then return b; end if;
  if b.dot_turns > 0 then
    dmg := least(b.dot_dmg, b.monster_hp);
    b.dmg_dealt := b.dmg_dealt + dmg;
    b.monster_hp := b.monster_hp - dmg;
    b.dot_turns := b.dot_turns - 1;
    b.log := b.log || public.log_entry(b.turn, 'pet', format('It suffers %s from your lingering spell.', dmg));
    if b.monster_hp <= 0 then
      b.status := 'won';
      b.log := b.log || public.log_entry(b.turn, 'info', format('%s falls.', public.mthe(b)));
      return b;
    end if;
  end if;
  if public.hn(b, 'pet') > 0 then
    dmg := greatest(1, round(public.hn(b, 'atk') * public.hn(b, 'pet')))::int;
    b.dmg_dealt := b.dmg_dealt + least(dmg, b.monster_hp);
    b.monster_hp := greatest(0, b.monster_hp - dmg);
    b.log := b.log || public.log_entry(b.turn, 'pet', format('Your companion strikes for %s.', dmg));
    if b.monster_hp <= 0 then
      b.status := 'won';
      b.log := b.log || public.log_entry(b.turn, 'info', format('%s falls.', public.mthe(b)));
      return b;
    end if;
  end if;
  b := public.battle_monster_strike(b);
  if b.status <> 'active' then return b; end if;
  return public.battle_begin_turn(b);
end $$;

create or replace function public.battle_monster_strike(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare raw numeric; taken int; refl int; heavy boolean; absorbed int := 0;
begin
  heavy := b.monster_heavy is not null and b.turn > 0 and b.turn % b.monster_heavy = 0;
  if b.stunned then
    b.stunned := false;
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s is stunned and cannot strike.', public.mthe(b)));
  elsif random() < public.hn(b, 'dodge') then
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s attacks. You dodge.', public.mthe(b)));
  else
    raw := b.monster_atk * (0.85 + random() * 0.3) * case when heavy then 2 else 1 end;
    if b.m_weak_turns > 0 then raw := raw * (1 - b.m_weak_pct); end if;
    taken := greatest(1, round(raw - public.hn(b, 'def') / 2.0))::int;
    if b.guarding then taken := greatest(1, round(taken * 0.5))::int; end if;
    if b.shield > 0 then
      absorbed := least(b.shield, taken);
      b.shield := b.shield - absorbed;
      taken := taken - absorbed;
    end if;
    b.hero_hp := greatest(0, b.hero_hp - taken);
    b.dmg_taken := b.dmg_taken + taken;
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s %s you for %s%s%s.',
      public.mthe(b), case when heavy then 'crushes' else 'hits' end, taken,
      case when b.guarding then ' (defended, half)' else '' end,
      case when absorbed > 0 then format(', your shield absorbs %s', absorbed) else '' end));
    if b.hero_hp <= 0 then
      b.status := 'lost';
      b.log := b.log || public.log_entry(b.turn, 'info', 'You fall.');
      return b;
    end if;
    refl := round(case when b.hero ->> 'subclass' = 'thornguard' then raw else taken end
                   * public.hn(b, 'thorns'))::int;
    if refl > 0 then
      b.dmg_dealt := b.dmg_dealt + least(refl, b.monster_hp);
      b.monster_hp := greatest(0, b.monster_hp - refl);
      b.log := b.log || public.log_entry(b.turn, 'pet', format('Your thorns tear it for %s.', refl));
      if b.monster_hp <= 0 then
        b.status := 'won';
        b.log := b.log || public.log_entry(b.turn, 'info', format('%s falls.', public.mthe(b)));
      end if;
    end if;
  end if;
  if b.m_weak_turns > 0 then b.m_weak_turns := b.m_weak_turns - 1; end if;
  return b;
end $$;

create or replace function public.battle_new(cid uuid, mid text, p_mode text, p_at timestamptz default now(),
                                  p_ambush boolean default false) returns public.battles
language plpgsql security definer set search_path = public as $$
declare c public.characters; m public.monsters; st record; pk record; snap jsonb; b public.battles;
begin
  select * into c from public.characters where id = cid;
  select * into m from public.monsters where id = mid;
  select * into st from public.char_stats(cid);
  select * into pk from public.perk_set(cid);
  snap := to_jsonb(st) || to_jsonb(pk)
          || jsonb_build_object('class', c.class, 'level', c.level, 'subclass', c.subclass,
                                'lifesteal', least(0.40, pk.lifesteal + st.gear_lifesteal),
                                'magic', public.magic_power(st.intellect),
                                'max_mana', public.max_mana(st.intellect, c.level, c.class));
  insert into public.battles (character_id, monster_id, monster_name, monster_level, monster_atk, mode, kind,
                              ambush, monster_heavy, hero_hp, hero_max_hp, monster_hp, monster_max_hp, hero, log,
                              started_at, mana, max_mana)
  values (cid, m.id, m.name, m.level, round(m.atk * (1 - pk.weaken), 2), p_mode, m.kind,
          p_ambush, m.heavy_every, public.hp_at(cid, p_at), st.max_hp, m.hp, m.hp, snap,
          jsonb_build_array(public.log_entry(case when p_ambush then 0 else 1 end, 'info',
            case when p_ambush then format('Ambush! %s%s (lv %s) leaps at you.',
                                           case when m.name like 'The %' then '' else 'A ' end, m.name, m.level)
                 when m.kind = 'boss' then format('%s (lv %s) rises before you.', m.name, m.level)
                 else format('%s%s (lv %s) blocks your path.',
                             case when m.name like 'The %' then '' else 'A ' end, m.name, m.level) end)),
          p_at, public.max_mana(st.intellect, c.level, c.class), public.max_mana(st.intellect, c.level, c.class))
  returning * into b;
  if p_ambush then
    b := public.battle_monster_strike(b);
  end if;
  if b.status = 'active' then
    b := public.battle_begin_turn(b);
  end if;
  perform public.battle_save(b);
  if b.status <> 'active' then
    b := public.battle_conclude(b);
  end if;
  return b;
end $$;

-- Tomes are not rolled.
create or replace function public.roll_item(cid uuid, p_item text) returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare
  t public.item_templates; r numeric; q text; qm numeric; rar text; n int; ench boolean;
  b jsonb := '{}'; k text; lvl int; pool text[]; v numeric; dur int; id_ bigint; c public.characters;
begin
  select * into t from public.item_templates where id = p_item;
  lvl := greatest(1, t.min_level);
  r := random();
  if t.slot = 'tome' then  -- tomes are plain
    insert into public.inventory (character_id, item_id) values (cid, t.id) returning id into id_;
    return id_;
  end if;
  q := case when r < 0.15 then 'crude' when r < 0.65 then 'normal' when r < 0.90 then 'fine'
            when r < 0.99 then 'superior' else 'masterwork' end;
  ench := random() < 0.002;
  if ench and q in ('crude','normal','fine') then q := 'superior'; end if;
  qm := case q when 'crude' then 0.85 when 'normal' then 1 when 'fine' then 1.1 when 'superior' then 1.2 else 1.3 end;
  rar := t.rarity;
  if random() < 0.06 then
    rar := case t.rarity when 'common' then 'uncommon' when 'uncommon' then 'rare' else 'epic' end;
  end if;
  n := case rar when 'common' then (random() < 0.3)::int when 'uncommon' then 1
                when 'rare' then 1 + (random() < 0.5)::int else 2 end;
  if ench then n := n + 1; end if;

  pool := array['str','agi','intellect','vit','hp_pct','crit','dodge','speed','double','lifesteal']
          || case t.slot when 'weapon' then array['atk','atk'] when 'armor' then array['def','def'] else '{}'::text[] end;
  for i in 1 .. n loop
    k := pool[1 + floor(random() * array_length(pool, 1))::int];
    continue when b ? k;
    v := case k
      when 'atk' then 1 + floor(random() * (1 + lvl / 3.0))
      when 'def' then 1 + floor(random() * (1 + lvl / 3.0))
      when 'hp_pct' then round((0.02 + random() * 0.03)::numeric, 3)
      when 'crit' then round((0.01 + random() * 0.02)::numeric, 3)
      when 'dodge' then round((0.01 + random() * 0.01)::numeric, 3)
      when 'speed' then round((0.05 + random() * 0.05)::numeric, 2)
      when 'double' then round((0.01 + random() * 0.03)::numeric, 3)
      when 'lifesteal' then round((0.01 + random() * 0.02)::numeric, 3)
      else 1 + floor(random() * (1 + lvl / 4.0)) end;
    if ench and i = n then v := v * 2; end if;
    b := b || jsonb_build_object(k, v);
  end loop;

  if t.slot in ('weapon','armor') then
    dur := round((40 + random() * 40) * case q when 'crude' then 0.7 when 'normal' then 1 when 'fine' then 1.1
                                               when 'superior' then 1.2 else 1.3 end);
  end if;
  insert into public.inventory (character_id, item_id, quality, quality_mult, rarity, bonus, durability,
                                max_durability, enchanted)
  values (cid, t.id, q, qm, rar, b, dur, dur, ench)
  returning id into id_;
  if ench then
    select * into c from public.characters where id = cid;
    perform public.system_chat(format('%s found a Thornblessed %s! The thorns themselves bless it.', c.name, t.name));
  end if;
  return id_;
end $$;

create or replace function public.equip_item(p_inventory_id bigint)
returns void language plpgsql security definer set search_path = public as $$
declare c public.characters; t public.item_templates;
begin
  c := public.my_character();
  select it.* into t from public.inventory i join public.item_templates it on it.id = i.item_id
   where i.id = p_inventory_id and i.character_id = c.id;
  if t.id is null then raise exception 'Item not found'; end if;
  if t.slot = 'tome' then raise exception 'Tomes are read, not worn. Use one to learn a skill'; end if;
  if t.min_level > c.level then raise exception 'You need level % for that', t.min_level; end if;
  if c.action is not null then raise exception 'Finish your hunt first'; end if;
  perform public.set_hp(c.id, public.current_hp(c.id));
  update public.inventory i set equipped = false
    from public.item_templates it
   where it.id = i.item_id and i.character_id = c.id and it.slot = t.slot;
  update public.inventory set equipped = true where id = p_inventory_id;
end $$;

create or replace function public.get_my_state() returns json
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; st record;
begin
  c := public.my_character();
  if c.id is null then return null; end if;
  select * into st from public.char_stats(c.id);
  return json_build_object(
    'character', row_to_json(c),
    'stats', row_to_json(st),
    'perk_effects', (select row_to_json(p) from public.perk_set(c.id) p),
    'hp', public.current_hp(c.id),
    'xp_to_next', public.xp_to_next(c.level),
    'perk_points', public.perk_points_total(c.level)
                   - coalesce((select sum(rank) from public.character_perks where character_id = c.id), 0),
    'perks', coalesce((select json_object_agg(perk_id, rank) from public.character_perks
                        where character_id = c.id), '{}'::json),
    'battle', (select row_to_json(b) from public.battles b where b.character_id = c.id and b.status = 'active'),
    'records', coalesce((select json_object_agg(r.monster_id, json_build_object(
        'fights', r.fights, 'kills', r.kills, 'deaths', r.deaths, 'fled', r.fled,
        'dmg_dealt', r.dmg_dealt, 'dmg_taken', r.dmg_taken, 'crits', r.crits, 'best_hit', r.best_hit,
        'last_win_at', r.last_win_at,
        'auto_style', public.default_auto_style() || coalesce(r.auto_style, '{}'::jsonb)))
      from public.monster_records r where r.character_id = c.id), '{}'::json),
    'server_time', now(),
    'max_mana', public.max_mana(st.intellect, c.level, c.class),
    'magic_power', public.magic_power(st.intellect),
    'skill_slots', public.skill_slots(c.level),
    'my_skills', coalesce((select json_object_agg(cs.skill_id, cs.equipped)
                            from public.character_skills cs where cs.character_id = c.id), '{}'::json),
    'bag', json_build_object('used', public.bag_used(c.id), 'capacity', public.bag_capacity(c.id),
                             'from_str', (select s.str from public.char_stats(c.id) s) / 5),
    'inventory', coalesce((select json_agg(json_build_object(
        'id', i.id, 'equipped', i.equipped, 'item', row_to_json(t),
        'name', public.inv_name(i, t), 'quality', i.quality, 'quality_mult', i.quality_mult,
        'rarity', coalesce(i.rarity, t.rarity), 'bonus', i.bonus, 'durability', i.durability,
        'max_durability', i.max_durability, 'enchanted', i.enchanted, 'locked', i.locked, 'acquired_at', i.acquired_at,
        'value', public.inv_value(i, t), 'repair_cost', public.repair_cost(i, t))
        order by i.equipped desc, t.slot, i.id)
      from public.inventory i join public.item_templates t on t.id = i.item_id
      where i.character_id = c.id), '[]'::json),
    'log', coalesce((select json_agg(l order by l.id desc) from
      (select id, kind, body, created_at from public.adventure_log
        where character_id = c.id order by id desc limit 30) l), '[]'::json)
  );
end $$;

-- ---------------------------------------------------------------------------
-- Permissions
-- ---------------------------------------------------------------------------

revoke execute on function public.starter_skill(), public.battle_use_skill(public.battles, public.skills),
  public.battle_skills(public.battles), public.pick_skill(public.battles), public.battle_act(public.battles, text),
  public.battle_begin_turn(public.battles), public.battle_monster_turn(public.battles),
  public.battle_monster_strike(public.battles), public.battle_new(uuid, text, text, timestamptz, boolean),
  public.roll_item(uuid, text)
  from public, anon, authenticated;
revoke execute on function public.learn_skill(text), public.equip_skill(text, boolean), public.equip_item(bigint),
  public.get_my_state()
  from public, anon;
grant execute on function public.learn_skill(text), public.equip_skill(text, boolean), public.equip_item(bigint),
  public.get_my_state()
  to authenticated;
