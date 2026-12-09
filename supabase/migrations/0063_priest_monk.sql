-- v0.9.4: two new classes, the Priest and the Monk.
-- * Priest (Intellect): holy and shadow spells, heals and blessings. Specializations Lightbringer (party
--   healer), Inquisitor, Shadowpriest, Oracle, Zealot.
-- * Monk (Agility): martial arts. Specializations Lotus Sage (party support), Iron Fist (unarmed),
--   Staffmaster (quarterstaff), Shadow Palm, Ember Ascetic.
-- * Each: 7 class skills, 40 specialist skills, an 81-node tree, 14 masteries, a trainer in the
--   Hearthmoor class hall with an initiation quest, and a faction leader guild cities can hire.
-- * Skills can now reach the whole party (skills.party) and grant buffs (skills.buff_k/add/turns).
-- * New perk effects: heal_power (+% healing and shields), unarmed (+% attack bare-handed), staff
--   (+% attack with a quarterstaff).
-- Generated data from scripts/classes2.mjs. Every number is a guess to tune. Safe to run again.

-- ---------------------------------------------------------------------------
-- Class lists
-- ---------------------------------------------------------------------------
alter table public.characters drop constraint if exists characters_class_check;
alter table public.characters add constraint characters_class_check check (class in ('warden','arcanist','ranger','priest','monk'));
alter table public.subclasses drop constraint if exists subclasses_class_check;
alter table public.subclasses add constraint subclasses_class_check check (class in ('warden','arcanist','ranger','priest','monk'));
alter table public.skills drop constraint if exists skills_class_check;
alter table public.skills add constraint skills_class_check check (class in ('warden','arcanist','ranger','priest','monk'));
alter table public.quests drop constraint if exists quests_reward_class_check;
alter table public.quests add constraint quests_reward_class_check check (reward_class in ('warden','arcanist','ranger','priest','monk'));
alter table public.perks drop constraint if exists perks_class_check;
alter table public.perks add constraint perks_class_check check (class in ('warden','arcanist','ranger','priest','monk','wanderer'));
alter table public.masteries drop constraint if exists masteries_class_check;
alter table public.masteries add constraint masteries_class_check check (class in ('warden','arcanist','ranger','priest','monk','wanderer'));
alter table public.perks drop constraint if exists perks_effect_check;
alter table public.perks add constraint perks_effect_check check (effect in ('atk_pct','def_pct','hp_pct','crit','dodge','crit_dmg',
  'lifesteal','first_strike','double_strike','thorns','weaken','pet','xp_pct','gold_pct','loot_pct','boss_pct','hunt_speed',
  'skill_pct','spell_pct','res_all','heal_power','unarmed','staff'));

-- Party skills and buffs.
alter table public.skills add column if not exists party boolean not null default false;
alter table public.skills add column if not exists buff_k text;
alter table public.skills add column if not exists buff_add numeric not null default 0;
alter table public.skills add column if not exists buff_turns int not null default 0;
alter table public.skills drop constraint if exists skills_buff_k_check;
alter table public.skills add constraint skills_buff_k_check check (buff_k in ('atk','crit','ward'));

create or replace function public.class_base(cls text) returns int[]
language sql immutable as $$
  select case cls when 'warden' then array[7,3,2,7] when 'arcanist' then array[2,4,8,4]
                  when 'ranger' then array[3,8,2,5] when 'priest' then array[3,3,7,6]
                  when 'monk' then array[5,7,3,5] else array[4,4,4,5] end
$$;

create or replace function public.class_name(cls text) returns text
language sql immutable as $$
  select case cls when 'warden' then 'Warden' when 'arcanist' then 'Arcanist' when 'ranger' then 'Ranger'
                  when 'priest' then 'Priest' when 'monk' then 'Monk' else 'classless' end
$$;

create or replace function public.class_weapon(cls text) returns text
language sql immutable as $$
  select case cls when 'warden' then 'rusty_sword' when 'arcanist' then 'ash_wand'
                  when 'ranger' then 'hunting_bow' when 'priest' then 'chapel_mace'
                  when 'monk' then 'training_staff' else 'oak_cudgel' end
$$;

create or replace function public.max_mana(intellect integer, lvl integer, cls text) returns integer
language sql immutable as $$
  select 30 + intellect * 4 + lvl * 2 + case cls when 'arcanist' then 20 when 'priest' then 25 when 'monk' then 10 else 0 end
$$;

-- Starter weapons.
insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, str, agi, intellect, vit, value, flavor, wtype, req_str, prof) values
  ('chapel_mace', 'Chapel Mace', 'weapon', 'common', 1, 3, 0, 0, 0, 2, 1, 2,
   'Blessed, dented, and blessed again. The chapel has a lot of these.', 'blunt1', 0, 'blunt'),
  ('training_staff', 'Training Staff', 'weapon', 'common', 1, 4, 1, 0, 2, 0, 0, 2,
   'Worn smooth by a hundred students. Some of them were good.', 'qstaff', 0, 'quarterstaves')
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Stats: Priests cast with Intellect, Monks fight with Agility (bare fists hit like a weapon)
-- ---------------------------------------------------------------------------
create or replace function public.char_stats(cid uuid)
 RETURNS TABLE(str integer, agi integer, intellect integer, vit integer, atk integer, def integer, max_hp integer, crit numeric, dodge numeric, speed numeric, double numeric, gear_lifesteal numeric, res jsonb)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.characters;
  g record; hi jsonb;
  gres jsonb;
  primary_stat numeric; n_str numeric; n_agi numeric; n_int numeric; n_vit numeric;
  n_atk numeric; n_def numeric; n_hp numeric; r numeric; t text;
  fists boolean; staffed boolean; style numeric := 0;
begin
  select * into c from public.characters where id = cid;
  hi := public.gear_info(cid);
  -- Broken gear (durability 0) gives nothing.
  select coalesce(sum(round(tp.atk * i.quality_mult) + coalesce((i.bonus->>'atk')::numeric, 0)), 0) atk,
         coalesce(sum(round(tp.def * i.quality_mult) + coalesce((i.bonus->>'def')::numeric, 0)), 0) def,
         coalesce(sum(round(tp.str * i.quality_mult) + coalesce((i.bonus->>'str')::numeric, 0)), 0) str,
         coalesce(sum(round(tp.agi * i.quality_mult) + coalesce((i.bonus->>'agi')::numeric, 0)), 0) agi,
         coalesce(sum(round(tp.intellect * i.quality_mult) + coalesce((i.bonus->>'intellect')::numeric, 0)), 0) intellect,
         coalesce(sum(round(tp.vit * i.quality_mult) + coalesce((i.bonus->>'vit')::numeric, 0)), 0) vit,
         coalesce(sum(tp.speed + coalesce((i.bonus->>'speed')::numeric, 0)), 0) speed,
         coalesce(sum(coalesce((i.bonus->>'hp_pct')::numeric, 0)), 0) hp_pct,
         coalesce(sum(coalesce((i.bonus->>'crit')::numeric, 0)), 0) crit,
         coalesce(sum(coalesce((i.bonus->>'dodge')::numeric, 0)), 0) dodge,
         coalesce(sum(coalesce((i.bonus->>'double')::numeric, 0)), 0) dbl,
         coalesce(sum(coalesce((i.bonus->>'lifesteal')::numeric, 0)), 0) lifesteal,
         coalesce(sum(coalesce((i.bonus->>'res_magic')::numeric, 0)), 0) res_magic
    into g
    from public.inventory i join public.item_templates tp on tp.id = i.item_id
   where i.character_id = cid and i.equipped and coalesce(i.durability, 1) > 0;

  -- Gear resistances per type (res_fire, res_poison, ...).
  select coalesce(jsonb_object_agg(k, v), '{}'::jsonb) into gres from (
    select substr(e.key, 5) k, sum(e.value::numeric) v
      from public.inventory i, jsonb_each_text(i.bonus) e
     where i.character_id = cid and i.equipped and coalesce(i.durability, 1) > 0
       and jsonb_typeof(i.bonus) = 'object' and e.key like 'res\_%' and e.key <> 'res_magic'
     group by 1) s;

  -- Worked out in numeric and clamped, so admin test gear of any size cannot overflow an int
  -- here or in battle math later (monsters have at most ~25k HP, so the caps never matter in play).
  n_str := least(10000000, c.str + g.str);  n_agi := least(10000000, c.agi + g.agi);
  n_int := least(10000000, c.intellect + g.intellect);  n_vit := least(10000000, c.vit + g.vit);
  str := n_str; agi := n_agi; intellect := n_int; vit := n_vit;
  primary_stat := case c.class when 'warden' then n_str when 'arcanist' then n_int when 'priest' then n_int else n_agi end;
  -- v0.9.4: a Monk fights bare-handed (no weapon in either hand) or with a quarterstaff.
  fists := (hi ->> 'grip') = 'none';
  staffed := exists (select 1 from public.inventory i join public.item_templates tp on tp.id = i.item_id
                      where i.character_id = cid and i.equip_slot in ('hand1','hand2') and tp.wtype = 'qstaff' and coalesce(i.durability, 1) > 0);
  if fists then style := style + public.perk_bonus(cid, 'unarmed'); end if;
  if staffed then style := style + public.perk_bonus(cid, 'staff'); end if;

  n_atk := greatest(0, g.atk - (hi ->> 'raw_atk')::numeric + (hi ->> 'atk')::numeric) + primary_stat * 2 + c.level
           + case c.class when 'arcanist' then trunc(n_int * 0.4) when 'priest' then trunc(n_int * 0.4) else 0 end
           -- A Monk's fists hit like a weapon of their level.
           + case when c.class = 'monk' and fists then 3 + trunc(c.level * 1.5) else 0 end;
  n_def := g.def + trunc(n_vit / 2) + case c.class when 'warden' then trunc(n_str / 3) when 'monk' then trunc(n_agi / 4) else 0 end;
  n_hp  := 40 + n_vit * 8 + c.level * 5 + case c.class when 'warden' then 20 + c.level * 6
                                                  when 'monk' then 10 + c.level * 3 when 'priest' then 10 + c.level * 2 else 0 end;
  crit := 0.03 + least(1, agi * 0.005) + case c.class when 'ranger' then 0.05 else 0 end + least(1, g.crit) + (hi ->> 'crit')::numeric;
  dodge := greatest(0, case when c.class = 'monk' then 0.03 else 0 end + least(1, agi * 0.003) + least(1, g.dodge) + (hi ->> 'dodge')::numeric);

  atk    := greatest(0, least(100000,     round(n_atk * (1 + public.perk_bonus(cid, 'atk_pct') + style))));
  def    := greatest(0, least(100000,     round(n_def * (1 + public.perk_bonus(cid, 'def_pct')))));
  max_hp := greatest(1, least(1000000000, round(n_hp  * greatest(0, 1 + public.perk_bonus(cid, 'hp_pct') + g.hp_pct + (hi ->> 'hp_pct')::numeric))));
  crit   := least(0.50, crit  + public.perk_bonus(cid, 'crit'));
  dodge  := least(0.35, dodge + public.perk_bonus(cid, 'dodge'));
  speed  := least(3.0, greatest(0.3, round((hi ->> 'speed_mult')::numeric * (1 + least(10, agi * 0.02) + least(10, g.speed)
                       + least(0.50, public.perk_bonus(cid, 'double_strike'))) + (hi ->> 'speed_add')::numeric, 2)));
  -- Chance that a basic attack lands twice: 2% + 0.25% per Agility + gear, max 35%.
  double := least(0.35, round(0.02 + least(1, agi * 0.0025) + least(1, g.dbl) + (hi ->> 'double')::numeric, 4));
  gear_lifesteal := least(1, g.lifesteal);

  -- Resistances (fractions, max 75%). Physical resistance now comes from armor (gear armor,
  -- Vitality, a Warden's Strength and armor perks, all already in def), see phys_res().
  res := '{}'::jsonb;
  foreach t in array public.dmg_types() loop
    r := least(10, greatest(-10, coalesce((gres ->> t)::numeric, 0)));
    if t = 'physical' then
      r := r + public.phys_res(def, c.level);
    elsif t = 'poison' then
      r := r + public.res_from(n_vit);
    elsif t <> 'physical' then
      r := r + public.res_from(n_int) + least(10, greatest(-10, g.res_magic));
    end if;
    res := res || jsonb_build_object(t, round(least(0.75, greatest(-1, r)), 3));
  end loop;
  return next;
end $function$;


-- ---------------------------------------------------------------------------
-- Skills that reach the party, buffs, and healing power
-- ---------------------------------------------------------------------------
-- The old battle_use_skill, unchanged, under a new name.
create or replace function public.battle_use_skill_core(b battles, sk skills)
 RETURNS battles
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare pw numeric; m numeric; before int; heal int; got int; bits text[] := '{}'; dt text;
        wolf int; actor text; lbl text; sm jsonb;
begin
  if b.mana < sk.mana then raise exception '% needs % mana (you have %)', sk.name, sk.mana, b.mana; end if;
  b.mana := b.mana - sk.mana;
  dt := coalesce(sk.dmg_type, 'physical');
  pw := case when sk.kind = 'magic' then coalesce((b.hero ->> 'magic')::numeric, 1)
             else coalesce((b.hero ->> 'skill_power')::numeric, 1) end;
  m := sk.mult;
  if sk.exec_below > 0 and b.monster_hp < b.monster_max_hp * sk.exec_below then m := sk.exec_mult; end if;
  if sk.subclass = 'beastmaster' then
    wolf := public.pet_alive(b, 'wolf');
    if wolf is not null then actor := b.pets -> wolf ->> 'name'; end if;
  end if;
  before := b.dmg_dealt;
  if m > 0 then
    for i in 1 .. greatest(1, sk.hits) loop
      exit when b.status <> 'active';
      lbl := case when actor is not null and i = 1 then format('Your %s uses %s and hits', actor, sk.name)
                  when actor is not null then format('Your %s hits again', actor)
                  when i = 1 then sk.name || ' hits' else sk.name || ' hits again' end;
      b := public.battle_hit(b, m * pw, sk.crit, lbl, dt);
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
    b.shield := least(1000000000, b.shield::bigint + round(b.hero_max_hp::numeric * sk.shield_pct))::int;
    bits := bits || format('a shield of %s rises around you', b.shield);
  end if;
  if b.status = 'active' then
    if sk.stun then b.stunned := true; bits := bits || 'it will miss its next attack'::text; end if;
    if sk.weak_turns > 0 then
      b.m_weak_turns := greatest(b.m_weak_turns, sk.weak_turns);
      b.m_weak_pct := greatest(case when b.m_weak_turns > 0 then b.m_weak_pct else 0 end, sk.weak_pct);
      bits := bits || format('it is %s%% weaker for %s turns', round(sk.weak_pct * 100), sk.weak_turns);
    end if;
    if sk.dot_turns > 0 and sk.summon is not null then
      -- A summon: replaces an earlier one from the same skill.
      sm := jsonb_build_object('id', 'summon_' || sk.id, 'name', sk.summon, 'icon', '🌿', 'verb', 'lash',
                               'kind', 'summon', 'power', round(sk.dot_pct * pw, 4), 'dtype', dt,
                               'turns', sk.dot_turns, 'max_turns', sk.dot_turns);
      b.pets := coalesce((select jsonb_agg(p) from jsonb_array_elements(coalesce(b.pets, '[]'::jsonb)) p
                           where p ->> 'id' <> 'summon_' || sk.id), '[]'::jsonb) || jsonb_build_array(sm);
      bits := bits || format('%s rise to fight for %s turns', sk.summon, sk.dot_turns);
    elsif sk.dot_turns > 0 then
      b.dot_dmg := greatest(1, round(least(1e9, public.hn(b, 'atk') * sk.dot_pct * pw)))::int;
      b.dot_turns := sk.dot_turns;
      b.dot_type := dt;
      bits := bits || format('it takes %s%s every turn for %s turns', b.dot_dmg, public.dmg_word(dt), sk.dot_turns);
    end if;
  end if;
  if sk.guard then
    b.guarding := true;
    b.swings_left := 0;
    bits := bits || 'you defend'::text;
  end if;
  if array_length(bits, 1) > 0 then
    b.log := b.log || public.log_entry(b.turn, 'hero', initcap(left(array_to_string(bits, ', '), 1))
                                       || substr(array_to_string(bits, ', '), 2) || '.');
  end if;
  b.skill_cds := b.skill_cds || jsonb_build_object(sk.id, sk.cooldown);
  b.swings_left := b.swings_left - 1;
  return b;
end $function$;

-- Adds what 0063 knows on top: buffs, healing power, and the same heals/shields/mana/buffs for every
-- party member still fighting (each by their own max HP and mana).
create or replace function public.battle_use_skill(b public.battles, sk public.skills) returns public.battles
language plpgsql security definer set search_path = public as $$
declare hp numeric; extra int; a public.battles; n int := 0; h int; got int;
begin
  b := public.battle_use_skill_core(b, sk);
  hp := public.perk_bonus(b.character_id, 'heal_power');
  -- Healing power tops up what the skill already healed and shielded.
  if hp > 0 and sk.heal_pct > 0 then
    extra := least(b.hero_max_hp - b.hero_hp, round(b.hero_max_hp * sk.heal_pct * hp)::int);
    if extra > 0 then b.hero_hp := b.hero_hp + extra; end if;
  end if;
  if hp > 0 and sk.shield_pct > 0 then
    b.shield := least(1000000000, b.shield::bigint + round(b.hero_max_hp::numeric * sk.shield_pct * hp))::int;
  end if;
  if sk.buff_k is not null and sk.buff_turns > 0 then
    b := public.battle_add_buff(b, sk.buff_k, sk.buff_add, sk.buff_turns, sk.name);
    b.log := b.log || public.log_entry(b.turn, 'hero', format('%s: %s for %s turns.', sk.name,
      case sk.buff_k when 'atk' then format('+%s%% attack', round(sk.buff_add * 100))
                     when 'crit' then format('+%s%% critical hit chance', round(sk.buff_add * 100))
                     else format('+%s%% to every resistance', round(sk.buff_add * 100)) end, sk.buff_turns));
  end if;
  if sk.party and b.group_id is not null then
    for a in select * from public.battles where group_id = b.group_id and id <> b.id and status = 'active' for update loop
      if sk.heal_pct > 0 then
        h := least(a.hero_max_hp - a.hero_hp, round(a.hero_max_hp * sk.heal_pct * (1 + hp))::int);
        a.hero_hp := a.hero_hp + greatest(0, h);
      end if;
      if sk.shield_pct > 0 then
        a.shield := least(1000000000, a.shield::bigint + round(a.hero_max_hp::numeric * sk.shield_pct * (1 + hp)))::int;
      end if;
      if sk.mana_pct > 0 then
        got := least(a.max_mana - a.mana, round(a.max_mana * sk.mana_pct)::int);
        a.mana := a.mana + greatest(0, got);
      end if;
      if sk.buff_k is not null and sk.buff_turns > 0 then
        a := public.battle_add_buff(a, sk.buff_k, sk.buff_add, sk.buff_turns, sk.name);
      end if;
      update public.battles set hero_hp = a.hero_hp, shield = a.shield, mana = a.mana, hero = a.hero where id = a.id;
      n := n + 1;
    end loop;
    if n > 0 then
      b.log := b.log || public.log_entry(b.turn, 'hero', format('%s reaches %s %s of your party.', sk.name, n,
                                                               case when n = 1 then 'other member' else 'other members' end));
    end if;
  end if;
  return b;
end $$;
revoke execute on function public.battle_use_skill_core(public.battles, public.skills) from public, anon, authenticated;
revoke execute on function public.battle_use_skill(public.battles, public.skills) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Trainers in Hearthmoor, initiation quests, and faction leaders for guild cities
-- ---------------------------------------------------------------------------
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort) values
  ('hm_priest', 'hearthmoor', 'Priest trainer', 'trainer', 'priest', 'class_hall', 36, -4, '', 12),
  ('hm_monk', 'hearthmoor', 'Monk trainer', 'trainer', 'monk', 'class_hall', 24, -11, '', 13)
on conflict (id) do nothing;

insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, reward_qty, repeatable, sort, reward_class) values
  ('init_priest', 'priest', 'Lights in the Hollow',
   'The wisps in Mossy Hollow are the dead who lost their way. Go and give four of them their rest, and listen to what the quiet sounds like afterwards. Then come back and kneel.',
   1, 'kill', 'hollow_wisp', 4, 1, 15, 30, 0, true, 1, 'priest'),
  ('init_monk', 'monk', 'The Empty Hand',
   'Before I teach you anything, show me you can stand in a fight and keep your breath. Win six fights in Mossy Hollow. Do not hurry. Hurry is how you lose.',
   1, 'zone', 'mossy_hollow', 6, 1, 15, 30, 0, true, 1, 'monk')
on conflict (id) do nothing;

insert into public.city_facilities (id, name, kind, npc, area, x, y, blurb, leader, cost, res, inv_pop, inv_stab, sort) values
  ('priest', 'Priest trainer', 'trainer', 'priest', 'class_hall', 35, 68, 'A priest who came to bless the new walls and stayed.',
     true, 12000, '{}', 120, 60, 33),
  ('monk', 'Monk trainer', 'trainer', 'monk', 'class_hall', 65, 68, 'A monk who sweeps the yard every morning and teaches in the afternoon.',
     true, 12000, '{}', 120, 60, 34)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- GENERATED by scripts/classes2.mjs
-- ---------------------------------------------------------------------------
-- specializations
insert into public.subclasses (id, class, name, description, sort) values
('lightbringer', 'priest', 'Lightbringer', 'Healing and protection: prayers that mend, shield and bless your whole party. The healer every group wants.', 1),
('inquisitor', 'priest', 'Inquisitor', 'Holy fire: brands that burn, verdicts that stun, and judgments that finish the wicked.', 2),
('shadowpriest', 'priest', 'Shadowpriest', 'The other side of faith: shadow words that rot, mind flays that drain, and the hunger of the void.', 3),
('oracle', 'priest', 'Oracle', 'Foresight: visions that guide your party''s blows, curses of ill fate, and lightning that strikes where you knew it would.', 4),
('zealot', 'priest', 'Zealot', 'A priest with a mace: holy blows in the thick of the fight that heal you and your allies as you strike.', 5),
('lotus_sage', 'monk', 'Lotus Sage', 'The support monk: healing mists, chi wards and mantras that make the whole party stronger.', 1),
('iron_fist', 'monk', 'Iron Fist', 'Unarmed martial arts: fists, knees and palms. Strongest with no weapon in hand at all.', 2),
('staffmaster', 'monk', 'Staffmaster', 'The fighting staff: sweeps, spins and crushing blows. Strongest with a quarterstaff in hand.', 3),
('shadow_palm', 'monk', 'Shadow Palm', 'Pressure points: touches that paralyse, poison the blood and end a fight long after the blow lands.', 4),
('ember_ascetic', 'monk', 'Ember Ascetic', 'The inner fire: burning kicks, palms that drink life, and a body that will not stay down.', 5)
on conflict (id) do update set name = excluded.name, description = excluded.description, sort = excluded.sort;

-- skills
insert into public.skills (id, class, name, description, min_level, cooldown, sort, scope, subclass, kind, mana, unlock_gold, tome, mult, hits, crit, stun, heal_pct, mana_pct, weak_pct, weak_turns, exec_below, exec_mult, dot_pct, dot_turns, guard, drain_pct, shield_pct, skill_points, dmg_type, summon, party, buff_k, buff_add, buff_turns) values
('smite', 'priest', 'Smite', 'Call down a lance of light on the foe.', 1, 4, 1, 'class', null, 'magic', 12, 0, false, 1.9, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'arcane', null, false, null, 0, 0),
('mend', 'priest', 'Mend', 'A short prayer: you and your party heal 15% of max HP.', 5, 4, 5, 'class', null, 'support', 15, 197, false, 0, 1, false, false, 0.15, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, true, null, 0, 0),
('holy_fire', 'priest', 'Holy Fire', 'Sacred flame that keeps burning for 3 turns.', 10, 6, 10, 'class', null, 'magic', 25, 597, false, 1.3, 1, false, false, 0, 0, 0, 0, 0, 0, 0.4, 3, false, 0, 0, 1, 'fire', null, false, null, 0, 0),
('blessing_of_courage', 'priest', 'Blessing of Courage', 'Bless your allies: you and your party hit 15% harder for 3 turns.', 15, 5, 15, 'class', null, 'support', 30, 1142, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, true, 'atk', 0.15, 3),
('penance', 'priest', 'Penance', 'Three beams of judgment. You drain a fifth of the damage as HP.', 22, 6, 22, 'class', null, 'magic', 35, 2108, false, 0.8, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.2, 0, 1, 'arcane', null, false, null, 0, 0),
('sanctuary', 'priest', 'Sanctuary', 'Holy ground: you and your party get a 25% shield and +10% to every resistance for 3 turns.', 30, 8, 30, 'class', null, 'support', 55, 3463, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.25, 2, 'arcane', null, true, 'ward', 0.1, 3),
('judgment', 'priest', 'Judgment', 'Two blinding strikes of light, six times as strong on a foe under 30% HP.', 38, 9, 38, 'class', null, 'magic', 70, 5055, true, 2, 2, false, false, 0, 0, 0, 0, 0.3, 6, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0),
('palm_strike', 'monk', 'Palm Strike', 'A straight palm to the chest.', 1, 4, 1, 'class', null, 'physical', 12, 0, false, 1.7, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 'physical', null, false, null, 0, 0),
('inner_calm', 'monk', 'Inner Calm', 'Breathe: heal 15% of your max HP and recover 15% of your mana. Costs no mana.', 5, 4, 5, 'class', null, 'support', 0, 197, false, 0, 1, false, false, 0.15, 0.15, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0),
('flurry', 'monk', 'Flurry', 'Four quick blows.', 10, 6, 10, 'class', null, 'physical', 25, 597, false, 0.55, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0),
('sweeping_kick', 'monk', 'Sweeping Kick', 'Kick the legs out from under the foe: it misses its next attack.', 15, 5, 15, 'class', null, 'physical', 30, 1142, false, 1.3, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0),
('iron_body', 'monk', 'Iron Body', 'Harden the body: a shield of 30% of your max HP and +10% to every resistance for 3 turns.', 22, 6, 22, 'class', null, 'support', 35, 2108, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.3, 1, 'physical', null, false, 'ward', 0.1, 3),
('hundred_fists', 'monk', 'Hundred Fists', 'Eight blows faster than the eye can follow.', 30, 8, 30, 'class', null, 'physical', 55, 3463, true, 0.45, 8, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0),
('ascension_strike', 'monk', 'Ascension Strike', 'Everything you have learned in one blow: always a critical hit.', 38, 9, 38, 'class', null, 'physical', 70, 5055, true, 3.5, 1, true, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0),
('healing_light', null, 'Healing Light', 'Warm light: you and your party heal 22% of max HP.', 5, 4, 105, 'subclass', 'lightbringer', 'support', 15, 197, false, 0, 1, false, false, 0.22, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, true, null, 0, 0),
('word_of_shielding', null, 'Word of Shielding', 'A single holy word: you and your party get a shield of 25% of max HP.', 8, 4, 108, 'subclass', 'lightbringer', 'support', 20, 418, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.25, 1, 'arcane', null, true, null, 0, 0),
('renewing_prayer', null, 'Renewing Prayer', 'You and your party heal 12% of max HP and recover 10% of mana.', 12, 5, 112, 'subclass', 'lightbringer', 'support', 25, 799, false, 0, 1, false, false, 0.12, 0.1, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, true, null, 0, 0),
('aura_of_devotion', null, 'Aura of Devotion', 'You and your party heal 10% and get +15% to every resistance for 4 turns.', 18, 7, 118, 'subclass', 'lightbringer', 'support', 40, 1529, true, 0, 1, false, false, 0.1, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, true, 'ward', 0.15, 4),
('radiant_burst', null, 'Radiant Burst', 'A burst of light that burns the foe and heals you and your party 15%.', 24, 6, 124, 'subclass', 'lightbringer', 'magic', 40, 2423, false, 1.4, 1, false, false, 0.15, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, true, null, 0, 0),
('guardian_spirit', null, 'Guardian Spirit', 'A spirit stands over you all: you and your party get a shield of 45% of max HP.', 28, 7, 128, 'subclass', 'lightbringer', 'support', 45, 3101, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.45, 1, 'arcane', null, true, null, 0, 0),
('prayer_of_healing', null, 'Prayer of Healing', 'The great prayer: you and your party heal 40% of max HP.', 32, 8, 132, 'subclass', 'lightbringer', 'support', 55, 3840, true, 0, 1, false, false, 0.4, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, true, null, 0, 0),
('divine_hymn', null, 'Divine Hymn', 'A hymn the valley has not heard in a hundred years: you and your party heal 35%, get a 35% shield and hit 20% harder for 4 turns.', 38, 9, 138, 'subclass', 'lightbringer', 'support', 70, 5055, true, 0, 1, false, false, 0.35, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.35, 2, 'arcane', null, true, 'atk', 0.2, 4),
('brand_of_heresy', null, 'Brand of Heresy', 'Brand the foe with holy fire. It burns for 3 turns.', 5, 4, 105, 'subclass', 'inquisitor', 'magic', 15, 197, false, 1.2, 1, false, false, 0, 0, 0, 0, 0, 0, 0.3, 3, false, 0, 0, 1, 'fire', null, false, null, 0, 0),
('purge', null, 'Purge', 'Burn the corruption out: heavy damage, and the foe hits 20% softer for 2 turns.', 8, 4, 108, 'subclass', 'inquisitor', 'magic', 20, 418, false, 1.8, 1, false, false, 0, 0, 0.2, 2, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0),
('condemn', null, 'Condemn', 'Pronounce the sentence: the foe misses its next attack.', 12, 5, 112, 'subclass', 'inquisitor', 'magic', 25, 799, false, 1.6, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0),
('pyre', null, 'Pyre', 'Raise a pyre under the foe: it burns hard for 4 turns.', 18, 7, 118, 'subclass', 'inquisitor', 'magic', 40, 1529, true, 1, 1, false, false, 0, 0, 0, 0, 0, 0, 0.8, 4, false, 0, 0, 2, 'fire', null, false, null, 0, 0),
('verdict', null, 'Verdict', 'Guilty: five times your power on a foe under 30% HP.', 24, 6, 124, 'subclass', 'inquisitor', 'magic', 40, 2423, false, 2, 1, false, false, 0, 0, 0, 0, 0.3, 5, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0),
('hammer_of_light', null, 'Hammer of Light', 'Three hammers of light fall on the foe.', 28, 7, 128, 'subclass', 'inquisitor', 'magic', 45, 3101, false, 0.9, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0),
('zealous_fire', null, 'Zealous Fire', 'Holy fire, and the zeal behind it: +15% critical hit chance for 3 turns.', 32, 8, 132, 'subclass', 'inquisitor', 'magic', 55, 3840, true, 1.6, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'fire', null, false, 'crit', 0.15, 3),
('final_judgment', null, 'Final Judgment', 'The last word: enormous damage, nine times your power on a foe under 35% HP.', 38, 9, 138, 'subclass', 'inquisitor', 'magic', 70, 5055, true, 4.5, 1, false, false, 0, 0, 0, 0, 0.35, 9, 0, 0, false, 0, 0, 2, 'arcane', null, false, null, 0, 0),
('shadow_word', null, 'Shadow Word', 'A word that rots: shadow damage for 3 turns.', 5, 4, 105, 'subclass', 'shadowpriest', 'magic', 15, 197, false, 1.1, 1, false, false, 0, 0, 0, 0, 0, 0, 0.35, 3, false, 0, 0, 1, 'shadow', null, false, null, 0, 0),
('mind_flay', null, 'Mind Flay', 'Three lashes at the mind. You drain 30% of the damage as HP.', 8, 4, 108, 'subclass', 'shadowpriest', 'magic', 20, 418, false, 0.6, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.3, 0, 1, 'shadow', null, false, null, 0, 0),
('dread_whisper', null, 'Dread Whisper', 'Whisper its fears to it: the foe hits 35% softer for 3 turns.', 12, 5, 112, 'subclass', 'shadowpriest', 'magic', 25, 799, false, 0.8, 1, false, false, 0, 0, 0.35, 3, 0, 0, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0),
('void_bolt', null, 'Void Bolt', 'A bolt of pure nothing.', 18, 7, 118, 'subclass', 'shadowpriest', 'magic', 40, 1529, true, 2.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0),
('devouring_plague', null, 'Devouring Plague', 'A hungry plague: heavy shadow damage for 4 turns, and you drain a fifth of the first hit.', 24, 6, 124, 'subclass', 'shadowpriest', 'magic', 40, 2423, false, 1, 1, false, false, 0, 0, 0, 0, 0, 0, 1, 4, false, 0.2, 0, 1, 'shadow', null, false, null, 0, 0),
('dispersion', null, 'Dispersion', 'Become shadow: a 40% shield, heal 15% and recover 20% mana. Costs no mana.', 28, 7, 128, 'subclass', 'shadowpriest', 'support', 0, 3101, false, 0, 1, false, false, 0.15, 0.2, 0, 0, 0, 0, 0, 0, false, 0, 0.4, 1, 'shadow', null, false, null, 0, 0),
('void_eruption', null, 'Void Eruption', 'The void bursts out of you: five hits, a quarter drained as HP.', 32, 8, 132, 'subclass', 'shadowpriest', 'magic', 55, 3840, true, 0.8, 5, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.25, 0, 2, 'shadow', null, false, null, 0, 0),
('embrace_of_the_void', null, 'Embrace of the Void', 'Let the void swallow it: enormous damage, half drained as HP, and it keeps eating for 3 turns.', 38, 9, 138, 'subclass', 'shadowpriest', 'magic', 70, 5055, true, 3.5, 1, false, false, 0, 0, 0, 0, 0, 0, 1, 3, false, 0.5, 0, 2, 'shadow', null, false, null, 0, 0),
('glimpse', null, 'Glimpse', 'Show your party where to strike: you and your party get +10% critical hit chance for 3 turns.', 5, 4, 105, 'subclass', 'oracle', 'support', 15, 197, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, true, 'crit', 0.1, 3),
('foretold_blow', null, 'Foretold Blow', 'You saw this bolt land yesterday: always a critical hit.', 8, 4, 108, 'subclass', 'oracle', 'magic', 20, 418, false, 1.5, 1, true, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'lightning', null, false, null, 0, 0),
('twist_of_fate', null, 'Twist of Fate', 'Bend its luck: the foe misses its next attack and hits 20% softer for 2 turns.', 12, 5, 112, 'subclass', 'oracle', 'magic', 25, 799, false, 1, 1, false, true, 0, 0, 0.2, 2, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0),
('prophecy', null, 'Prophecy', 'A prophecy of victory: you and your party hit 20% harder for 3 turns and recover 20% mana.', 18, 7, 118, 'subclass', 'oracle', 'support', 40, 1529, true, 0, 1, false, false, 0, 0.2, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, true, 'atk', 0.2, 3),
('starlit_omen', null, 'Starlit Omen', 'Four falling stars, as foretold.', 24, 6, 124, 'subclass', 'oracle', 'magic', 40, 2423, false, 0.7, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, null, 0, 0),
('unseen_hand', null, 'Unseen Hand', 'You turn the blow before it comes: you and your party get a 30% shield, and the foe hits 30% softer for 3 turns.', 28, 7, 128, 'subclass', 'oracle', 'support', 45, 3101, false, 0, 1, false, false, 0, 0, 0.3, 3, 0, 0, 0, 0, false, 0, 0.3, 1, 'arcane', null, true, null, 0, 0),
('thousand_futures', null, 'Thousand Futures', 'In every future you win: you and your party heal 10% and get +20% critical hit chance for 4 turns.', 32, 8, 132, 'subclass', 'oracle', 'support', 55, 3840, true, 0, 1, false, false, 0.1, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, true, 'crit', 0.2, 4),
('doom_foreseen', null, 'Doom Foreseen', 'Two bolts of foreseen doom, both critical hits. The foe misses its next attack.', 38, 9, 138, 'subclass', 'oracle', 'magic', 70, 5055, true, 2.5, 2, true, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'lightning', null, false, null, 0, 0),
('crusader_strike', null, 'Crusader Strike', 'A blessed blow. You drain 15% of the damage as HP.', 5, 4, 105, 'subclass', 'zealot', 'physical', 15, 197, false, 1.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.15, 0, 1, 'physical', null, false, null, 0, 0),
('consecrated_blow', null, 'Consecrated Blow', 'A blow wreathed in light that raises a shield of 15% of your max HP.', 8, 4, 108, 'subclass', 'zealot', 'physical', 20, 418, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.15, 1, 'arcane', null, false, null, 0, 0),
('righteous_fury', null, 'Righteous Fury', 'Holy anger: you hit 25% harder for 3 turns and heal 10%.', 12, 5, 112, 'subclass', 'zealot', 'support', 25, 799, false, 0, 1, false, false, 0.1, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'arcane', null, false, 'atk', 0.25, 3),
('divine_storm', null, 'Divine Storm', 'Four sweeping holy blows that heal you and your party 10%.', 18, 7, 118, 'subclass', 'zealot', 'physical', 40, 1529, true, 0.7, 4, false, false, 0.1, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, true, null, 0, 0),
('hammer_of_faith', null, 'Hammer of Faith', 'A crushing blow of faith: the foe misses its next attack.', 24, 6, 124, 'subclass', 'zealot', 'physical', 40, 2423, false, 2.2, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0),
('avenging_wrath', null, 'Avenging Wrath', 'Wings of light: +20% critical hit chance for 4 turns and a 25% shield.', 28, 7, 128, 'subclass', 'zealot', 'support', 45, 3101, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.25, 1, 'arcane', null, false, 'crit', 0.2, 4),
('templars_verdict', null, 'Templar''s Verdict', 'Three blows of judgment. You drain 30% of the damage as HP.', 32, 8, 132, 'subclass', 'zealot', 'physical', 55, 3840, true, 1, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.3, 0, 2, 'arcane', null, false, null, 0, 0),
('wrath_of_the_saint', null, 'Wrath of the Saint', 'The saint strikes through you: enormous damage, and you and your party heal 20%.', 38, 9, 138, 'subclass', 'zealot', 'physical', 70, 5055, true, 4, 1, false, false, 0.2, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'arcane', null, true, null, 0, 0),
('healing_mist', null, 'Healing Mist', 'A cool mist of chi: you and your party heal 20% of max HP.', 5, 4, 105, 'subclass', 'lotus_sage', 'support', 15, 197, false, 0, 1, false, false, 0.2, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, true, null, 0, 0),
('chi_ward', null, 'Chi Ward', 'You and your party get a 20% shield and +8% to every resistance for 3 turns.', 8, 4, 108, 'subclass', 'lotus_sage', 'support', 20, 418, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.2, 1, 'physical', null, true, 'ward', 0.08, 3),
('lotus_breath', null, 'Lotus Breath', 'Breathe as one: you and your party heal 12% and recover 15% mana.', 12, 5, 112, 'subclass', 'lotus_sage', 'support', 25, 799, false, 0, 1, false, false, 0.12, 0.15, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, true, null, 0, 0),
('mantra_of_strength', null, 'Mantra of Strength', 'A chant of power: you and your party hit 25% harder for 4 turns.', 18, 7, 118, 'subclass', 'lotus_sage', 'support', 40, 1529, true, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, true, 'atk', 0.25, 4),
('soothing_palm', null, 'Soothing Palm', 'A palm that strikes the foe and sends healing chi to you and your party (20%).', 24, 6, 124, 'subclass', 'lotus_sage', 'physical', 40, 2423, false, 1.2, 1, false, false, 0.2, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, true, null, 0, 0),
('mantra_of_focus', null, 'Mantra of Focus', 'You and your party get +15% critical hit chance for 4 turns and recover 15% mana.', 28, 7, 128, 'subclass', 'lotus_sage', 'support', 45, 3101, false, 0, 1, false, false, 0, 0.15, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, true, 'crit', 0.15, 4),
('revival_bloom', null, 'Revival Bloom', 'A lotus opens over the party: you all heal 35% and get a 20% shield.', 32, 8, 132, 'subclass', 'lotus_sage', 'support', 55, 3840, true, 0, 1, false, false, 0.35, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.2, 2, 'physical', null, true, null, 0, 0),
('thousand_petals', null, 'Thousand Petals', 'A storm of petals: you and your party heal 30% and hit 30% harder for 4 turns.', 38, 9, 138, 'subclass', 'lotus_sage', 'support', 70, 5055, true, 0, 1, false, false, 0.3, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, true, 'atk', 0.3, 4),
('jab_and_cross', null, 'Jab and Cross', 'Two fast punches.', 5, 2, 105, 'subclass', 'iron_fist', 'physical', 8, 197, false, 0.8, 2, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0),
('knee_strike', null, 'Knee Strike', 'A knee to the gut: the foe misses its next attack.', 8, 4, 108, 'subclass', 'iron_fist', 'physical', 20, 418, false, 1.5, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0),
('rising_dragon', null, 'Rising Dragon', 'An uppercut that leaves the ground: always a critical hit.', 12, 5, 112, 'subclass', 'iron_fist', 'physical', 25, 799, false, 2, 1, true, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0),
('iron_palm', null, 'Iron Palm', 'A palm like a falling anvil. The foe hits 20% softer for 2 turns.', 18, 7, 118, 'subclass', 'iron_fist', 'physical', 40, 1529, true, 2.4, 1, false, false, 0, 0, 0.2, 2, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0),
('seven_fists', null, 'Seven Fists', 'Seven blows in a heartbeat.', 24, 6, 124, 'subclass', 'iron_fist', 'physical', 40, 2423, false, 0.55, 7, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0),
('bone_breaker', null, 'Bone Breaker', 'Break something important: it misses its next attack and hits 35% softer for 3 turns.', 28, 7, 128, 'subclass', 'iron_fist', 'physical', 45, 3101, false, 1.8, 1, false, true, 0, 0, 0.35, 3, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0),
('dragons_roar', null, 'Dragon''s Roar', 'A shout and a blow: you hit 30% harder for 3 turns.', 32, 8, 132, 'subclass', 'iron_fist', 'physical', 55, 3840, true, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, 'atk', 0.3, 3),
('fist_of_heaven', null, 'Fist of Heaven', 'Ten blows, each one a lesson.', 38, 9, 138, 'subclass', 'iron_fist', 'physical', 70, 5055, true, 0.6, 10, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0),
('staff_sweep', null, 'Staff Sweep', 'Sweep the legs: the foe misses its next attack.', 5, 4, 105, 'subclass', 'staffmaster', 'physical', 15, 197, false, 1.2, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0),
('twin_ends', null, 'Twin Ends', 'Both ends of the staff, one after the other.', 8, 4, 108, 'subclass', 'staffmaster', 'physical', 20, 418, false, 0.9, 2, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0),
('spinning_guard', null, 'Spinning Guard', 'Spin the staff into a wall: a 30% shield, and you defend this turn.', 12, 5, 112, 'subclass', 'staffmaster', 'support', 25, 799, false, 0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.3, 1, 'physical', null, false, null, 0, 0),
('vaulting_strike', null, 'Vaulting Strike', 'Vault on the staff and come down on the foe.', 18, 7, 118, 'subclass', 'staffmaster', 'physical', 40, 1529, true, 2.4, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0),
('whirling_staff', null, 'Whirling Staff', 'Five spinning blows and a 15% shield.', 24, 6, 124, 'subclass', 'staffmaster', 'physical', 40, 2423, false, 0.6, 5, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.15, 1, 'physical', null, false, null, 0, 0),
('shatter_stance', null, 'Shatter Stance', 'Crack the foe''s guard: it hits 30% softer for 3 turns.', 28, 7, 128, 'subclass', 'staffmaster', 'physical', 45, 3101, false, 1.6, 1, false, false, 0, 0, 0.3, 3, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0),
('thunder_staff', null, 'Thunder Staff', 'Three blows that crack like thunder. The foe misses its next attack.', 32, 8, 132, 'subclass', 'staffmaster', 'physical', 55, 3840, true, 1, 3, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'lightning', null, false, null, 0, 0),
('mountain_splitter', null, 'Mountain Splitter', 'A blow to split a mountain: seven times your power on a foe under 30% HP.', 38, 9, 138, 'subclass', 'staffmaster', 'physical', 70, 5055, true, 4.2, 1, false, false, 0, 0, 0, 0, 0.3, 7, 0, 0, false, 0, 0, 2, 'physical', null, false, null, 0, 0),
('nerve_strike', null, 'Nerve Strike', 'Strike a nerve: the pain keeps burning for 3 turns.', 5, 4, 105, 'subclass', 'shadow_palm', 'physical', 15, 197, false, 1, 1, false, false, 0, 0, 0, 0, 0, 0, 0.3, 3, false, 0, 0, 1, 'poison', null, false, null, 0, 0),
('paralysing_touch', null, 'Paralysing Touch', 'A touch at the right spot: the foe misses its next attack.', 8, 4, 108, 'subclass', 'shadow_palm', 'physical', 20, 418, false, 1, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'physical', null, false, null, 0, 0),
('vein_cut', null, 'Vein Cut', 'Two fingers into the veins: poison for 3 turns.', 12, 5, 112, 'subclass', 'shadow_palm', 'physical', 25, 799, false, 0.8, 2, false, false, 0, 0, 0, 0, 0, 0, 0.4, 3, false, 0, 0, 1, 'poison', null, false, null, 0, 0),
('silent_palm', null, 'Silent Palm', 'A palm nobody sees coming: always a critical hit.', 18, 7, 118, 'subclass', 'shadow_palm', 'physical', 40, 1529, true, 2.2, 1, true, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0),
('touch_of_ending', null, 'Touch of Ending', 'Five times your power on a foe under 30% HP.', 24, 6, 124, 'subclass', 'shadow_palm', 'physical', 40, 2423, false, 1.5, 1, false, false, 0, 0, 0, 0, 0.3, 5, 0, 0, false, 0, 0, 1, 'shadow', null, false, null, 0, 0),
('hundred_needles', null, 'Hundred Needles', 'Six needle-sharp strikes, then poison for 3 turns.', 28, 7, 128, 'subclass', 'shadow_palm', 'physical', 45, 3101, false, 0.5, 6, false, false, 0, 0, 0, 0, 0, 0, 0.5, 3, false, 0, 0, 1, 'poison', null, false, null, 0, 0),
('five_point_palm', null, 'Five-Point Palm', 'Five points, one breath: the foe misses its next attack and its blood turns for 5 turns.', 32, 8, 132, 'subclass', 'shadow_palm', 'physical', 55, 3840, true, 1.2, 1, false, true, 0, 0, 0, 0, 0, 0, 1.5, 5, false, 0, 0, 2, 'shadow', null, false, null, 0, 0),
('quivering_palm', null, 'Quivering Palm', 'It already happened: enormous damage, nine times your power on a foe under 35% HP.', 38, 9, 138, 'subclass', 'shadow_palm', 'physical', 70, 5055, true, 4, 1, false, false, 0, 0, 0, 0, 0.35, 9, 0, 0, false, 0, 0, 2, 'shadow', null, false, null, 0, 0),
('ember_kick', null, 'Ember Kick', 'A kick that leaves a burn for 3 turns.', 5, 4, 105, 'subclass', 'ember_ascetic', 'physical', 15, 197, false, 1.3, 1, false, false, 0, 0, 0, 0, 0, 0, 0.2, 3, false, 0, 0, 1, 'fire', null, false, null, 0, 0),
('burning_soul', null, 'Burning Soul', 'Light the fire inside: you hit 20% harder for 3 turns and heal 10%.', 8, 4, 108, 'subclass', 'ember_ascetic', 'support', 20, 418, false, 0, 1, false, false, 0.1, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 1, 'fire', null, false, 'atk', 0.2, 3),
('phoenix_palm', null, 'Phoenix Palm', 'A palm of fire. You drain 30% of the damage as HP.', 12, 5, 112, 'subclass', 'ember_ascetic', 'physical', 25, 799, false, 1.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.3, 0, 1, 'fire', null, false, null, 0, 0),
('firewalk', null, 'Firewalk', 'Four burning steps through the foe.', 18, 7, 118, 'subclass', 'ember_ascetic', 'physical', 40, 1529, true, 0.7, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'fire', null, false, null, 0, 0),
('inner_furnace', null, 'Inner Furnace', 'Stoke the furnace: heal 25% of your max HP and raise a 25% shield.', 24, 6, 124, 'subclass', 'ember_ascetic', 'support', 40, 2423, false, 0, 1, false, false, 0.25, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.25, 1, 'fire', null, false, null, 0, 0),
('cinder_storm', null, 'Cinder Storm', 'Five blows trailing cinders, then a burn for 3 turns.', 28, 7, 128, 'subclass', 'ember_ascetic', 'physical', 45, 3101, false, 0.6, 5, false, false, 0, 0, 0, 0, 0, 0, 0.4, 3, false, 0, 0, 1, 'fire', null, false, null, 0, 0),
('sun_strike', null, 'Sun Strike', 'The sun in your fist: always a critical hit.', 32, 8, 132, 'subclass', 'ember_ascetic', 'physical', 55, 3840, true, 2.8, 1, true, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 2, 'fire', null, false, null, 0, 0),
('phoenix_rising', null, 'Phoenix Rising', 'Rise from your own ashes: enormous damage, half drained as HP, and heal 20%.', 38, 9, 138, 'subclass', 'ember_ascetic', 'physical', 70, 5055, true, 3, 1, false, false, 0.2, 0, 0, 0, 0, 0, 0, 0, false, 0.5, 0, 2, 'fire', null, false, null, 0, 0)
on conflict (id) do nothing;

-- passive trees
insert into public.perks (id, class, subclass_id, branch, tier, sort, kind, name, flavor, effect, per_rank, max_rank, x, y, links, req_subclass, req_level, rule) values
('pr_root', 'priest', null, null, 1, 0, 'root', 'Vow of Light', 'Every priest begins by kneeling. Most of them get up again.', 'heal_power', 0.05, 1, 0, 0, '{}', null, 1, null),
('pr_gentle_hands', 'priest', 'lightbringer', null, 1, 1, 'minor', 'Gentle Hands', null, 'heal_power', 0.04, 3, 0, -1.3, '{pr_root}', null, 1, null),
('pr_faithful', 'priest', 'lightbringer', null, 1, 2, 'minor', 'Faithful', null, 'hp_pct', 0.035, 3, 0, -2.3, '{pr_gentle_hands}', null, 1, null),
('pr_calm_mind', 'priest', 'lightbringer', null, 2, 3, 'minor', 'Calm Mind', null, 'spell_pct', 0.03, 3, -0.62, -3.3, '{pr_faithful}', null, 1, null),
('pr_benediction', 'priest', 'lightbringer', null, 2, 4, 'minor', 'Benediction', null, 'heal_power', 0.05, 3, 0.62, -3.3, '{pr_faithful}', null, 1, null),
('pr_light_ward', 'priest', 'lightbringer', null, 3, 5, 'notable', 'Light Ward', null, 'res_all', 0.04, 2, -1, -4.3, '{pr_calm_mind}', null, 1, null),
('pr_mercy', 'priest', 'lightbringer', null, 3, 6, 'notable', 'Mercy', null, 'heal_power', 0.08, 2, 1, -4.3, '{pr_benediction}', null, 1, null),
('pr_saints_grace', 'priest', 'lightbringer', null, 4, 7, 'keystone', 'Saint''s Grace', 'Your hands remember every wound they closed.', 'heal_power', 0.25, 1, 0, -5.3, '{pr_light_ward,pr_mercy}', 'lightbringer', 20, null),
('pr_halo', 'priest', 'lightbringer', null, 4, 8, 'minor', 'Halo', null, 'def_pct', 0.03, 2, -1.85, -5.3, '{pr_light_ward}', null, 1, null),
('pr_devotion', 'priest', 'lightbringer', null, 4, 9, 'minor', 'Devotion', null, 'hp_pct', 0.03, 2, 1.85, -5.3, '{pr_mercy}', null, 1, null),
('pr_avatar_of_light', 'priest', 'lightbringer', null, 5, 10, 'keystone', 'Avatar of Light', 'Where you stand, nobody falls.', 'heal_power', 0.4, 1, 0, -6.45, '{pr_saints_grace}', 'lightbringer', 35, null),
('pr_zeal', 'priest', 'inquisitor', null, 1, 11, 'minor', 'Zeal', null, 'spell_pct', 0.035, 3, 1.24, -0.4, '{pr_root}', null, 1, null),
('pr_brand', 'priest', 'inquisitor', null, 1, 12, 'minor', 'Brand', null, 'crit', 0.012, 3, 2.19, -0.71, '{pr_zeal}', null, 1, null),
('pr_pyre_lore', 'priest', 'inquisitor', null, 2, 13, 'minor', 'Pyre Lore', null, 'skill_pct', 0.035, 3, 2.95, -1.61, '{pr_brand}', null, 1, null),
('pr_witch_hunter', 'priest', 'inquisitor', null, 2, 14, 'minor', 'Witch Hunter', null, 'boss_pct', 0.05, 3, 3.33, -0.43, '{pr_brand}', null, 1, null),
('pr_searing_truth', 'priest', 'inquisitor', null, 3, 15, 'notable', 'Searing Truth', null, 'crit_dmg', 0.12, 2, 3.78, -2.28, '{pr_pyre_lore}', null, 1, null),
('pr_inquisition', 'priest', 'inquisitor', null, 3, 16, 'notable', 'Inquisition', null, 'spell_pct', 0.06, 2, 4.4, -0.38, '{pr_witch_hunter}', null, 1, null),
('pr_hammer_of_heretics', 'priest', 'inquisitor', null, 4, 17, 'keystone', 'Hammer of Heretics', 'Confess, or burn. Usually both.', 'crit_dmg', 0.4, 1, 5.04, -1.64, '{pr_searing_truth,pr_inquisition}', 'inquisitor', 20, null),
('pr_iron_faith', 'priest', 'inquisitor', null, 4, 18, 'minor', 'Iron Faith', null, 'def_pct', 0.03, 2, 4.47, -3.4, '{pr_searing_truth}', null, 1, null),
('pr_fervor', 'priest', 'inquisitor', null, 4, 19, 'minor', 'Fervor', null, 'first_strike', 0.15, 2, 5.61, 0.12, '{pr_inquisition}', null, 1, null),
('pr_avatar_of_judgment', 'priest', 'inquisitor', null, 5, 20, 'keystone', 'Avatar of Judgment', 'The verdict was written before you were born.', 'spell_pct', 0.28, 1, 6.13, -1.99, '{pr_hammer_of_heretics}', 'inquisitor', 35, null),
('pr_whispers', 'priest', 'shadowpriest', null, 1, 21, 'minor', 'Whispers', null, 'spell_pct', 0.035, 3, 0.76, 1.05, '{pr_root}', null, 1, null),
('pr_shadow_feed', 'priest', 'shadowpriest', null, 1, 22, 'minor', 'Shadow Feed', null, 'lifesteal', 0.02, 3, 1.35, 1.86, '{pr_whispers}', null, 1, null),
('pr_dread', 'priest', 'shadowpriest', null, 2, 23, 'minor', 'Dread', null, 'weaken', 0.03, 3, 2.44, 2.31, '{pr_shadow_feed}', null, 1, null),
('pr_dark_pact', 'priest', 'shadowpriest', null, 2, 24, 'minor', 'Dark Pact', null, 'hp_pct', 0.035, 3, 1.44, 3.03, '{pr_shadow_feed}', null, 1, null),
('pr_void_touched', 'priest', 'shadowpriest', null, 3, 25, 'notable', 'Void Touched', null, 'spell_pct', 0.06, 2, 3.34, 2.89, '{pr_dread}', null, 1, null),
('pr_leech', 'priest', 'shadowpriest', null, 3, 26, 'notable', 'Leech', null, 'lifesteal', 0.03, 2, 1.72, 4.07, '{pr_dark_pact}', null, 1, null),
('pr_voidform', 'priest', 'shadowpriest', null, 4, 27, 'keystone', 'Voidform', 'Some prayers are answered from below.', 'spell_pct', 0.15, 1, 3.12, 4.29, '{pr_void_touched,pr_leech}', 'shadowpriest', 20, null),
('pr_veil', 'priest', 'shadowpriest', null, 4, 28, 'minor', 'Veil', null, 'res_all', 0.03, 2, 4.61, 3.2, '{pr_void_touched}', null, 1, null),
('pr_madness', 'priest', 'shadowpriest', null, 4, 29, 'minor', 'Madness', null, 'crit', 0.012, 2, 1.62, 5.38, '{pr_leech}', null, 1, null),
('pr_herald_of_the_void', 'priest', 'shadowpriest', null, 5, 30, 'keystone', 'Herald of the Void', 'The void speaks, and it uses your voice.', 'lifesteal', 0.12, 1, 3.79, 5.22, '{pr_voidform}', 'shadowpriest', 35, null),
('pr_foresight', 'priest', 'oracle', null, 1, 31, 'minor', 'Foresight', null, 'dodge', 0.01, 3, -0.76, 1.05, '{pr_root}', null, 1, null),
('pr_insight', 'priest', 'oracle', null, 1, 32, 'minor', 'Insight', null, 'crit', 0.012, 3, -1.35, 1.86, '{pr_foresight}', null, 1, null),
('pr_omen', 'priest', 'oracle', null, 2, 33, 'minor', 'Omen', null, 'weaken', 0.03, 3, -1.44, 3.03, '{pr_insight}', null, 1, null),
('pr_clairvoyance', 'priest', 'oracle', null, 2, 34, 'minor', 'Clairvoyance', null, 'first_strike', 0.18, 3, -2.44, 2.31, '{pr_insight}', null, 1, null),
('pr_fates_edge', 'priest', 'oracle', null, 3, 35, 'notable', 'Fate''s Edge', null, 'crit_dmg', 0.12, 2, -1.72, 4.07, '{pr_omen}', null, 1, null),
('pr_starlore', 'priest', 'oracle', null, 3, 36, 'notable', 'Starlore', null, 'spell_pct', 0.05, 2, -3.34, 2.89, '{pr_clairvoyance}', null, 1, null),
('pr_seer_of_ages', 'priest', 'oracle', null, 4, 37, 'keystone', 'Seer of Ages', 'You have read this fight to the end. You win.', 'crit', 0.06, 1, -3.12, 4.29, '{pr_fates_edge,pr_starlore}', 'oracle', 20, null),
('pr_third_eye', 'priest', 'oracle', null, 4, 38, 'minor', 'Third Eye', null, 'dodge', 0.012, 2, -1.62, 5.38, '{pr_fates_edge}', null, 1, null),
('pr_prescience', 'priest', 'oracle', null, 4, 39, 'minor', 'Prescience', null, 'xp_pct', 0.05, 2, -4.61, 3.2, '{pr_starlore}', null, 1, null),
('pr_weaver_of_fate', 'priest', 'oracle', null, 5, 40, 'keystone', 'Weaver of Fate', 'Threads of fate run through your fingers.', 'crit', 0.1, 1, -3.79, 5.22, '{pr_seer_of_ages}', 'oracle', 35, null),
('pr_holy_strength', 'priest', 'zealot', null, 1, 41, 'minor', 'Holy Strength', null, 'atk_pct', 0.03, 3, -1.24, -0.4, '{pr_root}', null, 1, null),
('pr_plate_of_faith', 'priest', 'zealot', null, 1, 42, 'minor', 'Plate of Faith', null, 'def_pct', 0.035, 3, -2.19, -0.71, '{pr_holy_strength}', null, 1, null),
('pr_fervent_blows', 'priest', 'zealot', null, 2, 43, 'minor', 'Fervent Blows', null, 'double_strike', 0.035, 3, -3.33, -0.43, '{pr_plate_of_faith}', null, 1, null),
('pr_crusade', 'priest', 'zealot', null, 2, 44, 'minor', 'Crusade', null, 'lifesteal', 0.02, 3, -2.95, -1.61, '{pr_plate_of_faith}', null, 1, null),
('pr_righteous', 'priest', 'zealot', null, 3, 45, 'notable', 'Righteous', null, 'atk_pct', 0.05, 2, -4.4, -0.38, '{pr_fervent_blows}', null, 1, null),
('pr_bastion_of_faith', 'priest', 'zealot', null, 3, 46, 'notable', 'Bastion of Faith', null, 'hp_pct', 0.05, 2, -3.78, -2.28, '{pr_crusade}', null, 1, null),
('pr_sword_of_the_saint', 'priest', 'zealot', null, 4, 47, 'keystone', 'Sword of the Saint', 'Faith with an edge on it.', 'atk_pct', 0.12, 1, -5.04, -1.64, '{pr_righteous,pr_bastion_of_faith}', 'zealot', 20, null),
('pr_penitence', 'priest', 'zealot', null, 4, 48, 'minor', 'Penitence', null, 'res_all', 0.03, 2, -5.61, 0.12, '{pr_righteous}', null, 1, null),
('pr_holy_wrath', 'priest', 'zealot', null, 4, 49, 'minor', 'Holy Wrath', null, 'skill_pct', 0.04, 2, -4.47, -3.4, '{pr_bastion_of_faith}', null, 1, null),
('pr_living_saint', 'priest', 'zealot', null, 5, 50, 'keystone', 'Living Saint', 'They will build a chapel where you fell. You will not fall.', 'atk_pct', 0.2, 1, -6.13, -1.99, '{pr_sword_of_the_saint}', 'zealot', 35, null),
('pr_prayer', 'priest', null, 'Faith', 1, 51, 'minor', 'Prayer', null, 'heal_power', 0.03, 3, 0.76, -1.05, '{pr_root}', null, 1, null),
('pr_piety', 'priest', null, 'Faith', 2, 52, 'minor', 'Piety', null, 'hp_pct', 0.03, 3, 1.41, -1.94, '{pr_prayer,pr_faithful,pr_brand}', null, 1, null),
('pr_psalm', 'priest', null, 'Faith', 3, 53, 'minor', 'Psalm', null, 'res_all', 0.02, 3, 1.56, -3, '{pr_piety}', null, 1, null),
('pr_litany', 'priest', null, 'Faith', 3, 54, 'minor', 'Litany', null, 'heal_power', 0.04, 3, 2.37, -2.42, '{pr_piety}', null, 1, null),
('pr_sacred_vow', 'priest', null, 'Faith', 4, 55, 'notable', 'Sacred Vow', null, 'hp_pct', 0.05, 2, 2.53, -3.48, '{pr_psalm,pr_litany}', null, 1, null),
('pr_miracle', 'priest', null, 'Faith', 5, 56, 'notable', 'Miracle', null, 'heal_power', 0.06, 2, 3.09, -4.25, '{pr_sacred_vow}', null, 25, null),
('pr_glow', 'priest', null, 'Radiance', 1, 57, 'minor', 'Glow', null, 'spell_pct', 0.03, 3, 1.24, 0.4, '{pr_root}', null, 1, null),
('pr_sunlit', 'priest', null, 'Radiance', 2, 58, 'minor', 'Sunlit', null, 'crit', 0.01, 3, 2.28, 0.74, '{pr_glow,pr_brand,pr_shadow_feed}', null, 1, null),
('pr_burning_faith', 'priest', null, 'Radiance', 3, 59, 'minor', 'Burning Faith', null, 'crit_dmg', 0.08, 3, 3.34, 0.56, '{pr_sunlit}', null, 1, null),
('pr_swift_prayer', 'priest', null, 'Radiance', 3, 60, 'minor', 'Swift Prayer', null, 'double_strike', 0.03, 3, 3.03, 1.51, '{pr_sunlit}', null, 1, null),
('pr_brilliance', 'priest', null, 'Radiance', 4, 61, 'notable', 'Brilliance', null, 'spell_pct', 0.05, 2, 4.09, 1.33, '{pr_burning_faith,pr_swift_prayer}', null, 1, null),
('pr_dawnbreak', 'priest', null, 'Radiance', 5, 62, 'notable', 'Dawnbreak', null, 'skill_pct', 0.05, 2, 4.99, 1.62, '{pr_brilliance}', null, 25, null),
('pr_scavenger', 'priest', null, 'Spoils', 1, 63, 'minor', 'Scavenger', null, 'gold_pct', 0.05, 3, 0, 1.3, '{pr_root}', null, 1, null),
('pr_scholar', 'priest', null, 'Spoils', 2, 64, 'minor', 'Scholar', null, 'xp_pct', 0.04, 3, 0, 2.4, '{pr_scavenger,pr_shadow_feed,pr_insight}', null, 1, null),
('pr_trophy_hunter', 'priest', null, 'Spoils', 3, 65, 'minor', 'Trophy Hunter', null, 'loot_pct', 0.06, 3, 0.5, 3.35, '{pr_scholar}', null, 1, null),
('pr_wayfinder', 'priest', null, 'Spoils', 3, 66, 'minor', 'Wayfinder', null, 'hunt_speed', 0.03, 3, -0.5, 3.35, '{pr_scholar}', null, 1, null),
('pr_treasure_hound', 'priest', null, 'Spoils', 4, 67, 'notable', 'Treasure Hound', null, 'loot_pct', 0.08, 2, 0, 4.3, '{pr_trophy_hunter,pr_wayfinder}', null, 1, null),
('pr_bounty_lore', 'priest', null, 'Spoils', 5, 68, 'notable', 'Bounty Lore', null, 'boss_pct', 0.06, 2, 0, 5.25, '{pr_treasure_hound}', null, 25, null),
('pr_watchful', 'priest', null, 'Vigil', 1, 69, 'minor', 'Watchful', null, 'dodge', 0.008, 3, -1.24, 0.4, '{pr_root}', null, 1, null),
('pr_steadfast', 'priest', null, 'Vigil', 2, 70, 'minor', 'Steadfast', null, 'def_pct', 0.03, 3, -2.28, 0.74, '{pr_watchful,pr_insight,pr_plate_of_faith}', null, 1, null),
('pr_ward_of_hours', 'priest', null, 'Vigil', 3, 71, 'minor', 'Ward of Hours', null, 'res_all', 0.02, 3, -3.03, 1.51, '{pr_steadfast}', null, 1, null),
('pr_unsleeping', 'priest', null, 'Vigil', 3, 72, 'minor', 'Unsleeping', null, 'hp_pct', 0.03, 3, -3.34, 0.56, '{pr_steadfast}', null, 1, null),
('pr_long_vigil', 'priest', null, 'Vigil', 4, 73, 'notable', 'Long Vigil', null, 'def_pct', 0.05, 2, -4.09, 1.33, '{pr_ward_of_hours,pr_unsleeping}', null, 1, null),
('pr_last_light', 'priest', null, 'Vigil', 5, 74, 'notable', 'Last Light', null, 'first_strike', 0.2, 2, -4.99, 1.62, '{pr_long_vigil}', null, 25, null),
('pr_alms', 'priest', null, 'Mercy', 1, 75, 'minor', 'Alms', null, 'gold_pct', 0.05, 3, -0.76, -1.05, '{pr_root}', null, 1, null),
('pr_pilgrim', 'priest', null, 'Mercy', 2, 76, 'minor', 'Pilgrim', null, 'hunt_speed', 0.03, 3, -1.41, -1.94, '{pr_alms,pr_plate_of_faith,pr_faithful}', null, 1, null),
('pr_kindness', 'priest', null, 'Mercy', 3, 77, 'minor', 'Kindness', null, 'heal_power', 0.03, 3, -2.37, -2.42, '{pr_pilgrim}', null, 1, null),
('pr_shepherd', 'priest', null, 'Mercy', 3, 78, 'minor', 'Shepherd', null, 'lifesteal', 0.01, 3, -1.56, -3, '{pr_pilgrim}', null, 1, null),
('pr_patron_saint', 'priest', null, 'Mercy', 4, 79, 'notable', 'Patron Saint', null, 'loot_pct', 0.07, 2, -2.53, -3.48, '{pr_kindness,pr_shepherd}', null, 1, null),
('pr_absolution', 'priest', null, 'Mercy', 5, 80, 'notable', 'Absolution', null, 'heal_power', 0.05, 2, -3.09, -4.25, '{pr_patron_saint}', null, 25, null),
('mo_root', 'monk', null, null, 1, 0, 'root', 'First Breath', 'In, and out. Everything else comes later.', 'dodge', 0.01, 1, 0, 0, '{}', null, 1, null),
('mo_still_water', 'monk', 'lotus_sage', null, 1, 1, 'minor', 'Still Water', null, 'heal_power', 0.04, 3, 0, -1.3, '{mo_root}', null, 1, null),
('mo_lotus_skin', 'monk', 'lotus_sage', null, 1, 2, 'minor', 'Lotus Skin', null, 'hp_pct', 0.035, 3, 0, -2.3, '{mo_still_water}', null, 1, null),
('mo_open_palm', 'monk', 'lotus_sage', null, 2, 3, 'minor', 'Open Palm', null, 'res_all', 0.025, 3, -0.62, -3.3, '{mo_lotus_skin}', null, 1, null),
('mo_kind_hands', 'monk', 'lotus_sage', null, 2, 4, 'minor', 'Kind Hands', null, 'heal_power', 0.05, 3, 0.62, -3.3, '{mo_lotus_skin}', null, 1, null),
('mo_harmony', 'monk', 'lotus_sage', null, 3, 5, 'notable', 'Harmony', null, 'def_pct', 0.05, 2, -1, -4.3, '{mo_open_palm}', null, 1, null),
('mo_serenity', 'monk', 'lotus_sage', null, 3, 6, 'notable', 'Serenity', null, 'heal_power', 0.08, 2, 1, -4.3, '{mo_kind_hands}', null, 1, null),
('mo_enlightened', 'monk', 'lotus_sage', null, 4, 7, 'keystone', 'Enlightened', 'The breath of one becomes the breath of all.', 'heal_power', 0.25, 1, 0, -5.3, '{mo_harmony,mo_serenity}', 'lotus_sage', 20, null),
('mo_breath_control', 'monk', 'lotus_sage', null, 4, 8, 'minor', 'Breath Control', null, 'dodge', 0.01, 2, -1.85, -5.3, '{mo_harmony}', null, 1, null),
('mo_clear_mind', 'monk', 'lotus_sage', null, 4, 9, 'minor', 'Clear Mind', null, 'skill_pct', 0.03, 2, 1.85, -5.3, '{mo_serenity}', null, 1, null),
('mo_bodhi_lotus', 'monk', 'lotus_sage', null, 5, 10, 'keystone', 'Bodhi Lotus', 'A lotus blooms wherever you walk.', 'heal_power', 0.4, 1, 0, -6.45, '{mo_enlightened}', 'lotus_sage', 35, null),
('mo_calloused_knuckles', 'monk', 'iron_fist', null, 1, 11, 'minor', 'Calloused Knuckles', null, 'unarmed', 0.05, 3, 1.24, -0.4, '{mo_root}', null, 1, null),
('mo_quick_hands', 'monk', 'iron_fist', null, 1, 12, 'minor', 'Quick Hands', null, 'double_strike', 0.035, 3, 2.19, -0.71, '{mo_calloused_knuckles}', null, 1, null),
('mo_iron_forearms', 'monk', 'iron_fist', null, 2, 13, 'minor', 'Iron Forearms', null, 'def_pct', 0.035, 3, 2.95, -1.61, '{mo_quick_hands}', null, 1, null),
('mo_combo', 'monk', 'iron_fist', null, 2, 14, 'minor', 'Combo', null, 'crit', 0.012, 3, 3.33, -0.43, '{mo_quick_hands}', null, 1, null),
('mo_bare_fury', 'monk', 'iron_fist', null, 3, 15, 'notable', 'Bare Fury', null, 'unarmed', 0.08, 2, 3.78, -2.28, '{mo_iron_forearms}', null, 1, null),
('mo_stone_fist', 'monk', 'iron_fist', null, 3, 16, 'notable', 'Stone Fist', null, 'crit_dmg', 0.12, 2, 4.4, -0.38, '{mo_combo}', null, 1, null),
('mo_fist_of_iron', 'monk', 'iron_fist', null, 4, 17, 'keystone', 'Fist of Iron', 'Why carry a sword when you are one?', 'unarmed', 0.25, 1, 5.04, -1.64, '{mo_bare_fury,mo_stone_fist}', 'iron_fist', 20, null),
('mo_footwork', 'monk', 'iron_fist', null, 4, 18, 'minor', 'Footwork', null, 'dodge', 0.01, 2, 4.47, -3.4, '{mo_bare_fury}', null, 1, null),
('mo_ki_focus', 'monk', 'iron_fist', null, 4, 19, 'minor', 'Ki Focus', null, 'skill_pct', 0.04, 2, 5.61, 0.12, '{mo_stone_fist}', null, 1, null),
('mo_hand_of_heaven', 'monk', 'iron_fist', null, 5, 20, 'keystone', 'Hand of Heaven', 'Your fists have broken gates.', 'unarmed', 0.4, 1, 6.13, -1.99, '{mo_fist_of_iron}', 'iron_fist', 35, null),
('mo_long_grip', 'monk', 'staffmaster', null, 1, 21, 'minor', 'Long Grip', null, 'staff', 0.05, 3, 0.76, 1.05, '{mo_root}', null, 1, null),
('mo_sweep', 'monk', 'staffmaster', null, 1, 22, 'minor', 'Sweep', null, 'first_strike', 0.15, 3, 1.35, 1.86, '{mo_long_grip}', null, 1, null),
('mo_spinning_block', 'monk', 'staffmaster', null, 2, 23, 'minor', 'Spinning Block', null, 'def_pct', 0.04, 3, 2.44, 2.31, '{mo_sweep}', null, 1, null),
('mo_pivot', 'monk', 'staffmaster', null, 2, 24, 'minor', 'Pivot', null, 'dodge', 0.01, 3, 1.44, 3.03, '{mo_sweep}', null, 1, null),
('mo_staff_forms', 'monk', 'staffmaster', null, 3, 25, 'notable', 'Staff Forms', null, 'staff', 0.08, 2, 3.34, 2.89, '{mo_spinning_block}', null, 1, null),
('mo_rooted_stance', 'monk', 'staffmaster', null, 3, 26, 'notable', 'Rooted Stance', null, 'hp_pct', 0.05, 2, 1.72, 4.07, '{mo_pivot}', null, 1, null),
('mo_master_of_the_staff', 'monk', 'staffmaster', null, 4, 27, 'keystone', 'Master of the Staff', 'A stick, in the right hands, is the best weapon there is.', 'staff', 0.25, 1, 3.12, 4.29, '{mo_staff_forms,mo_rooted_stance}', 'staffmaster', 20, null),
('mo_reach', 'monk', 'staffmaster', null, 4, 28, 'minor', 'Reach', null, 'crit', 0.012, 2, 4.61, 3.2, '{mo_staff_forms}', null, 1, null),
('mo_momentum', 'monk', 'staffmaster', null, 4, 29, 'minor', 'Momentum', null, 'double_strike', 0.035, 2, 1.62, 5.38, '{mo_rooted_stance}', null, 1, null),
('mo_endless_staff', 'monk', 'staffmaster', null, 5, 30, 'keystone', 'Endless Staff', 'The staff never stops moving. Neither do you.', 'staff', 0.4, 1, 3.79, 5.22, '{mo_master_of_the_staff}', 'staffmaster', 35, null),
('mo_pressure_points', 'monk', 'shadow_palm', null, 1, 31, 'minor', 'Pressure Points', null, 'crit', 0.012, 3, -0.76, 1.05, '{mo_root}', null, 1, null),
('mo_numbing', 'monk', 'shadow_palm', null, 1, 32, 'minor', 'Numbing', null, 'weaken', 0.03, 3, -1.35, 1.86, '{mo_pressure_points}', null, 1, null),
('mo_silent_step', 'monk', 'shadow_palm', null, 2, 33, 'minor', 'Silent Step', null, 'dodge', 0.01, 3, -1.44, 3.03, '{mo_numbing}', null, 1, null),
('mo_hidden_hand', 'monk', 'shadow_palm', null, 2, 34, 'minor', 'Hidden Hand', null, 'first_strike', 0.18, 3, -2.44, 2.31, '{mo_numbing}', null, 1, null),
('mo_vital_strike', 'monk', 'shadow_palm', null, 3, 35, 'notable', 'Vital Strike', null, 'crit_dmg', 0.12, 2, -1.72, 4.07, '{mo_silent_step}', null, 1, null),
('mo_lingering_touch', 'monk', 'shadow_palm', null, 3, 36, 'notable', 'Lingering Touch', null, 'skill_pct', 0.05, 2, -3.34, 2.89, '{mo_hidden_hand}', null, 1, null),
('mo_death_lore', 'monk', 'shadow_palm', null, 4, 37, 'keystone', 'Death Lore', 'You know every place where life hides.', 'crit_dmg', 0.4, 1, -3.12, 4.29, '{mo_vital_strike,mo_lingering_touch}', 'shadow_palm', 20, null),
('mo_shadow_breath', 'monk', 'shadow_palm', null, 4, 38, 'minor', 'Shadow Breath', null, 'res_all', 0.03, 2, -1.62, 5.38, '{mo_vital_strike}', null, 1, null),
('mo_patience', 'monk', 'shadow_palm', null, 4, 39, 'minor', 'Patience', null, 'boss_pct', 0.04, 2, -4.61, 3.2, '{mo_lingering_touch}', null, 1, null),
('mo_master_of_endings', 'monk', 'shadow_palm', null, 5, 40, 'keystone', 'Master of Endings', 'One touch. Then you walk away.', 'skill_pct', 0.25, 1, -3.79, 5.22, '{mo_death_lore}', 'shadow_palm', 35, null),
('mo_inner_fire', 'monk', 'ember_ascetic', null, 1, 41, 'minor', 'Inner Fire', null, 'atk_pct', 0.03, 3, -1.24, -0.4, '{mo_root}', null, 1, null),
('mo_ember_blood', 'monk', 'ember_ascetic', null, 1, 42, 'minor', 'Ember Blood', null, 'lifesteal', 0.02, 3, -2.19, -0.71, '{mo_inner_fire}', null, 1, null),
('mo_ash_skin', 'monk', 'ember_ascetic', null, 2, 43, 'minor', 'Ash Skin', null, 'res_all', 0.03, 3, -3.33, -0.43, '{mo_ember_blood}', null, 1, null),
('mo_fasting', 'monk', 'ember_ascetic', null, 2, 44, 'minor', 'Fasting', null, 'hp_pct', 0.035, 3, -2.95, -1.61, '{mo_ember_blood}', null, 1, null),
('mo_kindled_soul', 'monk', 'ember_ascetic', null, 3, 45, 'notable', 'Kindled Soul', null, 'skill_pct', 0.05, 2, -4.4, -0.38, '{mo_ash_skin}', null, 1, null),
('mo_burning_will', 'monk', 'ember_ascetic', null, 3, 46, 'notable', 'Burning Will', null, 'lifesteal', 0.03, 2, -3.78, -2.28, '{mo_fasting}', null, 1, null),
('mo_heart_of_the_sun', 'monk', 'ember_ascetic', null, 4, 47, 'keystone', 'Heart of the Sun', 'The fire inside you has never gone out.', 'atk_pct', 0.12, 1, -5.04, -1.64, '{mo_kindled_soul,mo_burning_will}', 'ember_ascetic', 20, null),
('mo_firewalker', 'monk', 'ember_ascetic', null, 4, 48, 'minor', 'Firewalker', null, 'dodge', 0.01, 2, -5.61, 0.12, '{mo_kindled_soul}', null, 1, null),
('mo_pyre_discipline', 'monk', 'ember_ascetic', null, 4, 49, 'minor', 'Pyre Discipline', null, 'crit', 0.012, 2, -4.47, -3.4, '{mo_burning_will}', null, 1, null),
('mo_phoenix_soul', 'monk', 'ember_ascetic', null, 5, 50, 'keystone', 'Phoenix Soul', 'Burn down, rise up, again and again.', 'lifesteal', 0.12, 1, -6.13, -1.99, '{mo_heart_of_the_sun}', 'ember_ascetic', 35, null),
('mo_toughened', 'monk', null, 'Body', 1, 51, 'minor', 'Toughened', null, 'hp_pct', 0.03, 3, 0.76, -1.05, '{mo_root}', null, 1, null),
('mo_iron_shins', 'monk', null, 'Body', 2, 52, 'minor', 'Iron Shins', null, 'def_pct', 0.03, 3, 1.41, -1.94, '{mo_toughened,mo_lotus_skin,mo_quick_hands}', null, 1, null),
('mo_light_step', 'monk', null, 'Body', 3, 53, 'minor', 'Light Step', null, 'dodge', 0.008, 3, 1.56, -3, '{mo_iron_shins}', null, 1, null),
('mo_second_wind', 'monk', null, 'Body', 3, 54, 'minor', 'Second Wind', null, 'lifesteal', 0.01, 3, 2.37, -2.42, '{mo_iron_shins}', null, 1, null),
('mo_diamond_body', 'monk', null, 'Body', 4, 55, 'notable', 'Diamond Body', null, 'res_all', 0.04, 2, 2.53, -3.48, '{mo_light_step,mo_second_wind}', null, 1, null),
('mo_unbroken', 'monk', null, 'Body', 5, 56, 'notable', 'Unbroken', null, 'hp_pct', 0.05, 2, 3.09, -4.25, '{mo_diamond_body}', null, 25, null),
('mo_focus', 'monk', null, 'Mind', 1, 57, 'minor', 'Focus', null, 'crit', 0.01, 3, 1.24, 0.4, '{mo_root}', null, 1, null),
('mo_meditation', 'monk', null, 'Mind', 2, 58, 'minor', 'Meditation', null, 'skill_pct', 0.03, 3, 2.28, 0.74, '{mo_focus,mo_quick_hands,mo_sweep}', null, 1, null),
('mo_clarity', 'monk', null, 'Mind', 3, 59, 'minor', 'Clarity', null, 'crit_dmg', 0.08, 3, 3.34, 0.56, '{mo_meditation}', null, 1, null),
('mo_quickening', 'monk', null, 'Mind', 3, 60, 'minor', 'Quickening', null, 'double_strike', 0.03, 3, 3.03, 1.51, '{mo_meditation}', null, 1, null),
('mo_empty_mind', 'monk', null, 'Mind', 4, 61, 'notable', 'Empty Mind', null, 'first_strike', 0.2, 2, 4.09, 1.33, '{mo_clarity,mo_quickening}', null, 1, null),
('mo_awakened', 'monk', null, 'Mind', 5, 62, 'notable', 'Awakened', null, 'skill_pct', 0.05, 2, 4.99, 1.62, '{mo_empty_mind}', null, 25, null),
('mo_scavenger', 'monk', null, 'Spoils', 1, 63, 'minor', 'Scavenger', null, 'gold_pct', 0.05, 3, 0, 1.3, '{mo_root}', null, 1, null),
('mo_scholar', 'monk', null, 'Spoils', 2, 64, 'minor', 'Scholar', null, 'xp_pct', 0.04, 3, 0, 2.4, '{mo_scavenger,mo_sweep,mo_numbing}', null, 1, null),
('mo_trophy_hunter', 'monk', null, 'Spoils', 3, 65, 'minor', 'Trophy Hunter', null, 'loot_pct', 0.06, 3, 0.5, 3.35, '{mo_scholar}', null, 1, null),
('mo_wayfinder', 'monk', null, 'Spoils', 3, 66, 'minor', 'Wayfinder', null, 'hunt_speed', 0.03, 3, -0.5, 3.35, '{mo_scholar}', null, 1, null),
('mo_treasure_hound', 'monk', null, 'Spoils', 4, 67, 'notable', 'Treasure Hound', null, 'loot_pct', 0.08, 2, 0, 4.3, '{mo_trophy_hunter,mo_wayfinder}', null, 1, null),
('mo_bounty_lore', 'monk', null, 'Spoils', 5, 68, 'notable', 'Bounty Lore', null, 'boss_pct', 0.06, 2, 0, 5.25, '{mo_treasure_hound}', null, 25, null),
('mo_chi_flow', 'monk', null, 'Spirit', 1, 69, 'minor', 'Chi Flow', null, 'heal_power', 0.03, 3, -1.24, 0.4, '{mo_root}', null, 1, null),
('mo_gentle_way', 'monk', null, 'Spirit', 2, 70, 'minor', 'Gentle Way', null, 'hp_pct', 0.03, 3, -2.28, 0.74, '{mo_chi_flow,mo_numbing,mo_ember_blood}', null, 1, null),
('mo_balance', 'monk', null, 'Spirit', 3, 71, 'minor', 'Balance', null, 'res_all', 0.02, 3, -3.03, 1.51, '{mo_gentle_way}', null, 1, null),
('mo_kindred', 'monk', null, 'Spirit', 3, 72, 'minor', 'Kindred', null, 'heal_power', 0.04, 3, -3.34, 0.56, '{mo_gentle_way}', null, 1, null),
('mo_spirit_shield', 'monk', null, 'Spirit', 4, 73, 'notable', 'Spirit Shield', null, 'def_pct', 0.05, 2, -4.09, 1.33, '{mo_balance,mo_kindred}', null, 1, null),
('mo_oneness', 'monk', null, 'Spirit', 5, 74, 'notable', 'Oneness', null, 'heal_power', 0.06, 2, -4.99, 1.62, '{mo_spirit_shield}', null, 25, null),
('mo_wanderers_feet', 'monk', null, 'Pilgrim', 1, 75, 'minor', 'Wanderer''s Feet', null, 'hunt_speed', 0.03, 3, -0.76, -1.05, '{mo_root}', null, 1, null),
('mo_alms_bowl', 'monk', null, 'Pilgrim', 2, 76, 'minor', 'Alms Bowl', null, 'gold_pct', 0.05, 3, -1.41, -1.94, '{mo_wanderers_feet,mo_ember_blood,mo_lotus_skin}', null, 1, null),
('mo_monastery_lore', 'monk', null, 'Pilgrim', 3, 77, 'minor', 'Monastery Lore', null, 'xp_pct', 0.04, 3, -2.37, -2.42, '{mo_alms_bowl}', null, 1, null),
('mo_humble_fortune', 'monk', null, 'Pilgrim', 3, 78, 'minor', 'Humble Fortune', null, 'loot_pct', 0.06, 3, -1.56, -3, '{mo_alms_bowl}', null, 1, null),
('mo_long_road', 'monk', null, 'Pilgrim', 4, 79, 'notable', 'Long Road', null, 'hunt_speed', 0.04, 2, -2.53, -3.48, '{mo_monastery_lore,mo_humble_fortune}', null, 1, null),
('mo_temple_treasures', 'monk', null, 'Pilgrim', 5, 80, 'notable', 'Temple Treasures', null, 'loot_pct', 0.08, 2, -3.09, -4.25, '{mo_long_road}', null, 25, null)
on conflict (id) do nothing;

-- masteries
insert into public.masteries (id, class, subclass, name, flavor, effects, sort) values
('m_high_priest', 'priest', null, 'High Priest', 'The chapel bell rings when you walk past.', '{"spell_pct":0.25,"heal_power":0.2}', 0),
('m_martyrs_vow', 'priest', null, 'Martyr''s Vow', 'You will suffer so that others need not.', '{"hp_pct":0.25,"res_all":0.08,"atk_pct":-0.05}', 1),
('m_choir_of_angels', 'priest', null, 'Choir of Angels', 'Some say they can hear singing when you pray.', '{"heal_power":0.35,"def_pct":0.1}', 2),
('m_relic_keeper', 'priest', null, 'Relic Keeper', 'Every fight leaves something worth keeping.', '{"xp_pct":0.2,"loot_pct":0.2,"gold_pct":0.2}', 3),
('m_beacon_of_light', 'priest', 'lightbringer', 'Beacon of Light', null, '{"heal_power":0.5,"hp_pct":0.1}', 4),
('m_aegis_of_faith', 'priest', 'lightbringer', 'Aegis of Faith', null, '{"def_pct":0.25,"res_all":0.1}', 5),
('m_witchfinder', 'priest', 'inquisitor', 'Witchfinder', null, '{"spell_pct":0.3,"boss_pct":0.15}', 6),
('m_pyre_lord', 'priest', 'inquisitor', 'Pyre Lord', null, '{"crit":0.08,"crit_dmg":0.4}', 7),
('m_voidheart', 'priest', 'shadowpriest', 'Voidheart', null, '{"lifesteal":0.12,"spell_pct":0.15}', 8),
('m_mindbreaker', 'priest', 'shadowpriest', 'Mindbreaker', null, '{"weaken":0.2,"spell_pct":0.1}', 9),
('m_all_seeing_eye', 'priest', 'oracle', 'All-Seeing Eye', null, '{"crit":0.1,"first_strike":0.5}', 10),
('m_fateweaver', 'priest', 'oracle', 'Fateweaver', null, '{"dodge":0.08,"weaken":0.12}', 11),
('m_holy_avenger', 'priest', 'zealot', 'Holy Avenger', null, '{"atk_pct":0.25,"lifesteal":0.06}', 12),
('m_crusaders_oath', 'priest', 'zealot', 'Crusader''s Oath', null, '{"def_pct":0.2,"hp_pct":0.15,"double_strike":0.08}', 13),
('m_grandmaster', 'monk', null, 'Grandmaster', 'Old masters bow to you now.', '{"atk_pct":0.2,"dodge":0.05}', 0),
('m_diamond_soul', 'monk', null, 'Diamond Soul', 'Nothing reaches the centre of you.', '{"res_all":0.12,"hp_pct":0.15}', 1),
('m_way_of_the_tiger', 'monk', null, 'Way of the Tiger', 'All claws, no guard.', '{"crit":0.08,"crit_dmg":0.35,"def_pct":-0.1}', 2),
('m_begging_bowl', 'monk', null, 'Begging Bowl', 'The road fills it, every day.', '{"gold_pct":0.25,"loot_pct":0.25,"xp_pct":0.1}', 3),
('m_thousand_armed_mercy', 'monk', 'lotus_sage', 'Thousand-Armed Mercy', null, '{"heal_power":0.5,"res_all":0.06}', 4),
('m_lotus_throne', 'monk', 'lotus_sage', 'Lotus Throne', null, '{"hp_pct":0.2,"def_pct":0.2}', 5),
('m_fists_of_fury', 'monk', 'iron_fist', 'Fists of Fury', null, '{"unarmed":0.5,"double_strike":0.1}', 6),
('m_steel_skin', 'monk', 'iron_fist', 'Steel Skin', null, '{"def_pct":0.25,"unarmed":0.2}', 7),
('m_living_staff', 'monk', 'staffmaster', 'Living Staff', null, '{"staff":0.5,"dodge":0.05}', 8),
('m_whirlwind_stance', 'monk', 'staffmaster', 'Whirlwind Stance', null, '{"staff":0.2,"double_strike":0.15}', 9),
('m_hand_of_ending', 'monk', 'shadow_palm', 'Hand of Ending', null, '{"skill_pct":0.3,"crit":0.05}', 10),
('m_silent_master', 'monk', 'shadow_palm', 'Silent Master', null, '{"dodge":0.1,"first_strike":0.6}', 11),
('m_phoenix_vow', 'monk', 'ember_ascetic', 'Phoenix Vow', null, '{"lifesteal":0.15,"atk_pct":0.15,"hp_pct":-0.1}', 12),
('m_sun_within', 'monk', 'ember_ascetic', 'Sun Within', null, '{"skill_pct":0.25,"res_all":0.08}', 13)
on conflict (id) do nothing;

select public.system_chat('Two new orders have come to Hearthmoor: the Priest and the Monk. Find their trainers in the class hall.');
