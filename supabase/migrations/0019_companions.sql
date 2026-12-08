-- v0.3.2: companions and summons you can see.
--
-- Before this, a "companion" was only a perk number: a line in the log ("Your companion strikes
-- for 12") and nothing else, and only if you had learned a companion node. Rangers read about a
-- wolf at their side and then fought alone. Now companions are real fighters in every fight
-- (manual, auto, offline auto and party):
--
-- 1. Every Ranger has a wolf from level 1 (Young Wolf). Beastmasters get a stronger Grey Wolf
--    (Alpha Wolf with the Alpha keystone). Rootcaller Arcanists (or any Arcanist who learns
--    Thornlash) get a Thornling, a creature of living vines (Elder Thornling with Heart of the Grove).
-- 2. A companion has its own HP (a share of yours), attacks after you every turn, and the monster
--    goes for it about 30% of the time (never with a crushing blow, so Defend still matters).
--    A companion that falls sits out the rest of the fight and is back for the next one.
--    Companion perk nodes (Wolf Companion, Alpha, Thornlash, Heart of the Grove) still add their
--    % of your attack on top of the companion's own bite.
-- 3. Summons: Wild Growth now raises Thorny Vines, a temporary summon that lashes the monster every
--    turn for 4 turns (same damage as the old lingering vines). Summons cannot be targeted.
--    Beastmaster skills (Maul, Pack Hunt, Alpha's Call) are now done by your wolf while it stands.
--
-- Data: battles.pets (jsonb array) holds each fighter's companions and summons; it is filled on
-- insert from the hero snapshot, saved with the battle and sent to the client. All numbers are
-- first guesses.

-- ---------------------------------------------------------------------------
-- Schema
-- ---------------------------------------------------------------------------

alter table public.battles add column if not exists pets jsonb not null default '[]'::jsonb;

-- A skill with a summon name raises a temporary summon (power = dot_pct, turns = dot_turns)
-- instead of a lingering effect.
alter table public.skills add column if not exists summon text;
update public.skills set summon = 'Thorny Vines',
  description = 'Recover 35% of your max HP and summon Thorny Vines that lash it for 50% magic damage every turn for 4 turns.'
 where id = 'wild_growth';

create or replace function public.pet_target_chance() returns numeric language sql immutable as $$ select 0.30 $$;

-- ---------------------------------------------------------------------------
-- Who fights at your side, from the battle's hero snapshot
-- ---------------------------------------------------------------------------

create or replace function public.hero_pets(h jsonb) returns jsonb
language plpgsql immutable as $$
declare
  cls text := h ->> 'class';
  sub text := h ->> 'subclass';
  pet numeric := least(5, greatest(0, coalesce((h ->> 'pet')::numeric, 0)));
  mhp numeric := greatest(1, coalesce((h ->> 'max_hp')::numeric, 1));
  df numeric := greatest(0, coalesce((h ->> 'def')::numeric, 0));
  pid text; nm text; icon text; verb text; pw numeric; hpf numeric; hp int;
begin
  if cls = 'ranger' then
    pid := 'wolf'; icon := '🐺'; verb := 'bites';
    if sub = 'beastmaster' then
      nm := case when pet >= 0.3 then 'Alpha Wolf' else 'Grey Wolf' end; pw := 0.25; hpf := 0.50;
    else
      nm := 'Young Wolf'; pw := 0.12; hpf := 0.35;
    end if;
  elsif cls = 'arcanist' and (sub = 'rootcaller' or pet > 0) then
    pid := 'thornling'; icon := '🌿'; verb := 'lashes';
    if sub = 'rootcaller' then
      nm := case when pet >= 0.3 then 'Elder Thornling' else 'Thornling' end; pw := 0.20; hpf := 0.45;
    else
      nm := 'Thornling'; pw := 0.05; hpf := 0.30;
    end if;
  elsif pet > 0 then
    pid := 'companion'; icon := '🐾'; verb := 'strikes'; nm := 'Companion'; pw := 0; hpf := 0.30;
  else
    return '[]'::jsonb;
  end if;
  hp := greatest(1, least(1000000000, round(mhp * hpf)))::int;
  return jsonb_build_array(jsonb_build_object(
    'id', pid, 'name', nm, 'icon', icon, 'verb', verb, 'kind', 'companion',
    'hp', hp, 'max_hp', hp, 'power', round(pw + pet, 3),
    'def', least(100000, round(df * 0.5))::int, 'dtype', 'physical'));
end $$;

create or replace function public.battle_pets_on_insert() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.pets is null or new.pets = '[]'::jsonb then
    new.pets := public.hero_pets(new.hero);
  end if;
  return new;
end $$;

drop trigger if exists battle_pets_on_insert on public.battles;
create trigger battle_pets_on_insert before insert on public.battles
  for each row execute function public.battle_pets_on_insert();

-- First living companion of a battle (its index in b.pets), or null.
create or replace function public.pet_alive(b public.battles, p_id text default null) returns int
language sql immutable as $$
  select (e.i - 1)::int from jsonb_array_elements(coalesce(b.pets, '[]'::jsonb)) with ordinality e(p, i)
   where e.p ? 'hp' and jsonb_typeof(e.p -> 'hp') = 'number' and (e.p ->> 'hp')::numeric > 0
     and (p_id is null or e.p ->> 'id' = p_id)
   order by e.i limit 1
$$;

-- ---------------------------------------------------------------------------
-- Companions and summons act (after the hero, before the monster)
-- ---------------------------------------------------------------------------

create or replace function public.battle_pets_act(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare p jsonb; kept jsonb := '[]'::jsonb; gone text[] := '{}'; nm text; dmg int; r numeric; dt text; n int;
begin
  n := jsonb_array_length(coalesce(b.pets, '[]'::jsonb));
  for i in 0 .. n - 1 loop
    p := b.pets -> i;
    if b.status = 'active' and coalesce((p ->> 'power')::numeric, 0) > 0
       and (jsonb_typeof(p -> 'hp') is distinct from 'number' or (p ->> 'hp')::numeric > 0) then
      dt := coalesce(p ->> 'dtype', 'physical');
      r := public.m_res(b, dt);
      dmg := greatest(1, round(least(1e9, public.hn(b, 'atk') * (p ->> 'power')::numeric
                                          * (0.85 + random() * 0.3) * (1 - r))))::int;
      b.dmg_dealt := least(2000000000, b.dmg_dealt::bigint + least(dmg, b.monster_hp))::int;
      b.monster_hp := greatest(0, b.monster_hp - dmg);
      b.log := b.log || public.log_entry(b.turn, 'pet', format('Your %s %s it for %s%s%s.',
        p ->> 'name', coalesce(p ->> 'verb', 'strikes'), dmg, public.dmg_word(dt), public.res_note(r)));
      if b.monster_hp <= 0 then
        b.status := 'won';
        b.log := b.log || public.log_entry(b.turn, 'info', format('%s falls.', public.mthe(b)));
      end if;
    end if;
    if p ? 'turns' then
      p := jsonb_set(p, '{turns}', to_jsonb((p ->> 'turns')::int - 1));
      if (p ->> 'turns')::int <= 0 then
        gone := gone || (p ->> 'name');
        continue;
      end if;
    end if;
    kept := kept || jsonb_build_array(p);
  end loop;
  b.pets := kept;
  if b.status = 'active' then
    foreach nm in array gone loop
      b.log := b.log || public.log_entry(b.turn, 'pet', format('Your %s fade away.', nm));
    end loop;
  end if;
  return b;
end $$;

-- ---------------------------------------------------------------------------
-- Combat engine (same as 0017 except where marked)
-- ---------------------------------------------------------------------------

-- Now also saves pets.
create or replace function public.battle_save(b public.battles) returns void
language sql security definer set search_path = public as $$
  update public.battles set
    status = b.status, turn = b.turn, hero_hp = b.hero_hp, monster_hp = b.monster_hp,
    monster_max_hp = b.monster_max_hp,
    swings_left = b.swings_left, swings_total = b.swings_total, speed_meter = b.speed_meter,
    skill_cd = b.skill_cd, skill_cds = b.skill_cds, bandages = b.bandages, guarding = b.guarding,
    stunned = b.stunned, m_weak_turns = b.m_weak_turns, m_weak_pct = b.m_weak_pct,
    mana = b.mana, shield = b.shield, dot_dmg = b.dot_dmg, dot_turns = b.dot_turns, dot_type = b.dot_type,
    log = b.log, hits = b.hits, crits = b.crits, dmg_dealt = b.dmg_dealt, dmg_taken = b.dmg_taken,
    best_hit = b.best_hit, xp = b.xp, gold = b.gold, loot_item = b.loot_item, ended_at = b.ended_at,
    pets = coalesce(b.pets, '[]'::jsonb)
  where id = b.id
$$;

-- Changes: Beastmaster skills are done by your wolf while it stands; skills with a summon raise it.
create or replace function public.battle_use_skill(b public.battles, sk public.skills) returns public.battles
language plpgsql security definer set search_path = public as $$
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
end $$;

-- Change: companions and summons act from b.pets (was a single perk number).
create or replace function public.battle_monster_turn(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare dmg int; r numeric;
begin
  if b.status <> 'active' then return b; end if;
  if b.dot_turns > 0 then
    r := public.m_res(b, b.dot_type);
    dmg := least(greatest(1, round(b.dot_dmg * (1 - r)))::int, b.monster_hp);
    b.dmg_dealt := least(2000000000, b.dmg_dealt::bigint + dmg)::int;
    b.monster_hp := b.monster_hp - dmg;
    b.dot_turns := b.dot_turns - 1;
    b.log := b.log || public.log_entry(b.turn, 'pet', format('It suffers %s%s from your lingering spell%s.',
                                       dmg, public.dmg_word(b.dot_type), public.res_note(r)));
    if b.monster_hp <= 0 then
      b.status := 'won';
      b.log := b.log || public.log_entry(b.turn, 'info', format('%s falls.', public.mthe(b)));
      return b;
    end if;
  end if;
  b := public.battle_pets_act(b);
  if b.status <> 'active' then return b; end if;
  b := public.battle_monster_strike(b);
  if b.status <> 'active' then return b; end if;
  return public.battle_begin_turn(b);
end $$;

-- Change: about 30% of ordinary blows go to a living companion instead (never a crushing blow).
create or replace function public.battle_monster_strike(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare raw numeric; taken int; refl int; heavy boolean; absorbed int := 0; r numeric; dt text;
        tgt int; p jsonb; php int;
begin
  heavy := b.monster_heavy is not null and b.turn > 0 and b.turn % b.monster_heavy = 0;
  dt := coalesce(b.m_dmg_type, 'physical');
  if not b.stunned and not heavy then
    tgt := public.pet_alive(b);
    if tgt is not null and random() >= public.pet_target_chance() then tgt := null; end if;
  end if;
  if b.stunned then
    b.stunned := false;
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s is stunned and cannot strike.', public.mthe(b)));
  elsif tgt is not null then
    p := b.pets -> tgt;
    raw := b.monster_atk * (0.85 + random() * 0.3);
    if b.m_weak_turns > 0 then raw := raw * (1 - b.m_weak_pct); end if;
    if dt = 'physical' then
      taken := greatest(1, round(least(1e9, raw - coalesce((p ->> 'def')::numeric, 0) / 2.0)))::int;
    else
      taken := greatest(1, round(least(1e9, raw - coalesce((p ->> 'def')::numeric, 0) / 4.0)))::int;
    end if;
    php := greatest(0, (p ->> 'hp')::numeric - taken)::int;
    b.pets := jsonb_set(b.pets, array[tgt::text, 'hp'], to_jsonb(php));
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s turns on your %s and hits it for %s%s.',
      public.mthe(b), p ->> 'name', taken, public.dmg_word(dt)));
    if php <= 0 then
      b.log := b.log || public.log_entry(b.turn, 'pet', format('Your %s falls. It will be back for the next fight.', p ->> 'name'));
    end if;
  elsif random() < public.hn(b, 'dodge') then
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s attacks. You dodge.', public.mthe(b)));
  else
    raw := b.monster_atk * (0.85 + random() * 0.3) * case when heavy then 2 else 1 end;
    if b.m_weak_turns > 0 then raw := raw * (1 - b.m_weak_pct); end if;
    r := public.h_res(b, dt);
    if dt = 'physical' then
      taken := greatest(1, round((raw - public.hn(b, 'def') / 2.0) * (1 - r)))::int;
    else
      taken := greatest(1, round(raw * (1 - r) - public.hn(b, 'def') / 4.0))::int;
    end if;
    if b.guarding then taken := greatest(1, round(taken * 0.5))::int; end if;
    if b.shield > 0 then
      absorbed := least(b.shield, taken);
      b.shield := b.shield - absorbed;
      taken := taken - absorbed;
    end if;
    b.hero_hp := greatest(0, b.hero_hp - taken);
    b.dmg_taken := least(2000000000, b.dmg_taken::bigint + taken)::int;
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s %s you for %s%s%s%s%s.',
      public.mthe(b), case when heavy then 'crushes' else 'hits' end, taken, public.dmg_word(dt),
      case when b.guarding then ' (defended, half)' else '' end,
      case when absorbed > 0 then format(', your shield absorbs %s', absorbed) else '' end,
      case when dt <> 'physical' and r >= 0.3 then ', you resist much of it' else '' end));
    if b.hero_hp <= 0 then
      b.status := 'lost';
      b.log := b.log || public.log_entry(b.turn, 'info', 'You fall.');
      return b;
    end if;
    refl := round(least(1e9, case when b.hero ->> 'subclass' = 'thornguard' then raw else taken end
                   * public.hn(b, 'thorns') * (1 - public.m_res(b, 'physical'))))::int;
    if refl > 0 then
      b.dmg_dealt := least(2000000000, b.dmg_dealt::bigint + least(refl, b.monster_hp))::int;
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

-- ---------------------------------------------------------------------------
-- Parties
-- ---------------------------------------------------------------------------

-- Change: "Your Grey Wolf ..." / "... your Grey Wolf" become "Mira's Grey Wolf".
create or replace function public.party_text(txt text, n text) returns text
language plpgsql immutable as $$
begin
  txt := replace(txt, 'You bind your wounds', n || ' binds their wounds');
  txt := replace(txt, 'You use a', n || ' uses a');
  txt := replace(txt, 'You slip away', n || ' slips away');
  txt := replace(txt, 'You try to run', n || ' tries to run');
  txt := replace(txt, 'cuts you off', 'cuts ' || n || ' off');
  txt := replace(txt, 'You dodge', n || ' dodges');
  txt := replace(txt, 'You fall', n || ' falls');
  txt := replace(txt, 'You strike', n || ' strikes');
  txt := replace(txt, 'You hit again', n || ' hits again');
  txt := replace(txt, 'You defend', n || ' defends');
  txt := replace(txt, 'you defend', n || ' defends');
  txt := replace(txt, 'You wait', n || ' waits');
  txt := replace(txt, 'You drain', n || ' drains');
  txt := replace(txt, 'you drain', n || ' drains');
  txt := replace(txt, 'You recover', n || ' recovers');
  txt := replace(txt, 'you recover', n || ' recovers');
  txt := replace(txt, 'Your companion', n || '''s companion');
  txt := replace(txt, 'Your thorns', n || '''s thorns');
  txt := replace(txt, 'your shield', n || '''s shield');
  txt := replace(txt, 'your lingering', n || '''s lingering');
  txt := replace(txt, 'around you', 'around ' || n);
  txt := replace(txt, 'you resist', n || ' resists');
  txt := replace(txt, ' you for ', ' ' || n || ' for ');
  txt := replace(txt, 'Your ', n || '''s ');
  txt := replace(txt, ' your ', ' ' || n || '''s ');
  return txt;
end $$;

-- Change: every hero's companions and summons act (was one perk number per hero).
create or replace function public.party_monster_turn(g public.party_fights) returns public.party_fights
language plpgsql security definer set search_path = public as $$
declare b public.battles; dmg int; r numeric; n0 int; lg jsonb; weak int;
begin
  if g.status <> 'active' then return g; end if;
  if g.dot_turns > 0 then
    r := least(0.9, greatest(-1, coalesce((g.m_res ->> g.dot_type)::numeric, 0)));
    dmg := least(greatest(1, round(g.dot_dmg * (1 - r)))::int, g.monster_hp);
    g.monster_hp := g.monster_hp - dmg;
    g.dot_turns := g.dot_turns - 1;
    g.log := g.log || public.log_entry(g.turn, 'pet', format('It suffers %s%s from a lingering spell%s.',
                                       dmg, public.dmg_word(g.dot_type), public.res_note(r)));
    if g.monster_hp <= 0 then
      g.log := g.log || public.log_entry(g.turn, 'info', format('%s falls.', g.monster_name));
      return public.party_finish(g, 'won');
    end if;
  end if;

  for b in select * from public.battles where group_id = g.id and status = 'active'
                                          and jsonb_array_length(pets) > 0 order by id for update loop
    b := public.party_pull(b, g);
    n0 := jsonb_array_length(b.log);
    b := public.battle_pets_act(b);
    g := public.party_copy_log(g, b, n0);
    g.monster_hp := b.monster_hp;
    perform public.battle_save(b);
    if g.monster_hp <= 0 then
      return public.party_finish(g, 'won');
    end if;
  end loop;

  weak := g.m_weak_turns;
  for i in 1 .. g.strikes loop
    select * into b from public.battles where group_id = g.id and status = 'active'
     order by -ln(greatest(1e-9, random())) / (1 + case when guarding then 2 else 0 end
                                               + case when hero ->> 'class' = 'warden' then 1 else 0 end)
     limit 1 for update;
    exit when b.id is null;
    b := public.party_pull(b, g);
    b.m_weak_turns := weak;
    n0 := jsonb_array_length(b.log);
    b := public.battle_monster_strike(b);
    g := public.party_copy_log(g, b, n0);
    g.monster_hp := b.monster_hp;
    g.stunned := b.stunned;
    perform public.battle_save(b);
    if b.status = 'won' then
      return public.party_finish(g, 'won');
    elsif b.status = 'lost' then
      perform public.battle_conclude(b);
    end if;
  end loop;
  g.m_weak_turns := greatest(0, weak - 1);

  if not exists (select 1 from public.battles where group_id = g.id and status = 'active') then
    g.log := g.log || public.log_entry(g.turn, 'info', 'The whole party has fallen.');
    return public.party_finish(g, 'lost');
  end if;

  g.turn := g.turn + 1;
  if g.turn > 40 then return public.party_finish(g, 'fled'); end if;
  for b in select * from public.battles where group_id = g.id and status = 'active' order by id for update loop
    b := public.party_pull(b, g);
    lg := b.log;
    b.turn := g.turn - 1;
    b := public.battle_begin_turn(b);
    b.log := lg;
    perform public.battle_save(b);
  end loop;
  if g.monster_heavy is not null and g.turn % g.monster_heavy = 0 then
    g.log := g.log || public.log_entry(g.turn, 'monster',
      format('%s gathers itself for a crushing blow. Defend!',
             case when g.kind = 'boss' or g.monster_name like 'The %' then g.monster_name else 'The ' || g.monster_name end));
  end if;
  g.turn_ends_at := now() + public.party_turn_time();
  return g;
end $$;

-- Change: each hero card also carries that hero's companions and summons.
create or replace function public.party_fight_json(gid bigint, cid uuid) returns json
language sql stable security definer set search_path = public as $$
  select json_build_object(
    'id', g.id, 'monster_id', g.monster_id, 'monster_name', g.monster_name, 'monster_level', g.monster_level,
    'kind', g.kind, 'monster_hp', g.monster_hp, 'monster_max_hp', g.monster_max_hp, 'monster_heavy', g.monster_heavy,
    'm_dmg_type', g.m_dmg_type, 'm_res', g.m_res, 'strikes', g.strikes, 'stunned', g.stunned,
    'm_weak_turns', g.m_weak_turns, 'dot_dmg', g.dot_dmg, 'dot_turns', g.dot_turns, 'dot_type', g.dot_type,
    'turn', g.turn, 'status', g.status, 'turn_ends_at', g.turn_ends_at, 'log', g.log, 'ended_at', g.ended_at,
    'heroes', coalesce((select json_agg(json_build_object(
        'character_id', b.character_id, 'name', b.hero ->> 'name', 'class', b.hero ->> 'class',
        'subclass', b.hero ->> 'subclass', 'level', (b.hero ->> 'level')::int,
        'hp', b.hero_hp, 'max_hp', b.hero_max_hp, 'mana', b.mana, 'max_mana', b.max_mana, 'shield', b.shield,
        'status', b.status, 'guarding', b.guarding, 'swings_left', b.swings_left, 'swings_total', b.swings_total,
        'done', b.status = 'active' and b.swings_left <= 0, 'pets', b.pets) order by b.id)
      from public.battles b where b.group_id = g.id), '[]'::json),
    'mine', (select row_to_json(b) from public.battles b where b.group_id = g.id and b.character_id = cid))
  from public.party_fights g where g.id = gid
$$;

-- ---------------------------------------------------------------------------
-- Permissions (internal helpers only)
-- ---------------------------------------------------------------------------

revoke execute on function
  public.pet_target_chance(), public.hero_pets(jsonb), public.battle_pets_on_insert(),
  public.pet_alive(public.battles, text), public.battle_pets_act(public.battles),
  public.battle_save(public.battles), public.battle_use_skill(public.battles, public.skills),
  public.battle_monster_turn(public.battles), public.battle_monster_strike(public.battles),
  public.party_monster_turn(public.party_fights), public.party_fight_json(bigint, uuid)
  from public, anon, authenticated;
