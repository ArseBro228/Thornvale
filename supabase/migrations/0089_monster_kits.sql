-- v0.13.5: monster attack patterns, boss traits and two-phase bosses (Arsen, 2026-12-10).
-- "Enemies need more diverse attack patterns, especially bosses ... a two-phase combat system ...
--  bosses have no damage reflection, no lifesteal, and no powerful mechanics to counter strong
--  player builds." All numbers are starting values to tune. Safe to run again.
--
-- * monsters.traits (passives), monsters.moves + move_every (special attacks in a fixed rotation,
--   so the dangerous ones can be announced a turn ahead) and monsters.phase2 (the second bar).
-- * battles.m_state = the monster's state in this fight (phase, traits, moves, what it plans this
--   turn, adaptive resistance, barrier, rage). In a party fight it lives on party_fights.m_state
--   and is pulled into / pushed from each hero's row like the monster's HP.
-- * battles.h_state = what the monster has done to this hero (bleed, poison, torn armor,
--   enfeebled, silenced, dazed).
-- * Traits: unbreakable (no hit takes more than 12% of the bar), retribution (big hits are partly
--   reflected), adaptive (grows resistant to a repeated damage type), devour (heals from the
--   damage it deals), regrowth (1% per turn unless it suffers damage over time), thorns (reflects
--   physical hits), tenacity (stunned at most once every 4 turns, weakening halved), evasive
--   (15% to slip a hit), enrage (hits harder every turn late in the fight).
-- * Moves: heavy (the old crushing blow), flurry, bleed, burn, poison, sunder, drain, mend, enfeeble,
--   barrier, mana_burn, silence, daze, counter.
-- * Phase two: when the first bar is empty the boss rises with a bigger second bar, hits harder,
--   acts with a special more often and gains traits. It spends the turn it rises on gathering
--   itself. A two-phase win pays 50% more XP and gold. Two-phase fights last up to 60 turns.

-- ---------------------------------------------------------------------------
-- Schema
-- ---------------------------------------------------------------------------
alter table public.monsters add column if not exists traits text[] not null default '{}';
alter table public.monsters add column if not exists moves text[] not null default '{}';
alter table public.monsters add column if not exists move_every int not null default 0;
alter table public.monsters add column if not exists phase2 jsonb;
alter table public.battles add column if not exists m_state jsonb not null default '{}'::jsonb;
alter table public.battles add column if not exists h_state jsonb not null default '{}'::jsonb;
alter table public.party_fights add column if not exists m_state jsonb not null default '{}'::jsonb;

create table if not exists public.monster_traits (
  id text primary key, name text not null, blurb text not null, sort int not null default 0);
create table if not exists public.monster_moves (
  id text primary key, name text not null, blurb text not null, warned boolean not null default false,
  sort int not null default 0);
alter table public.monster_traits enable row level security;
alter table public.monster_moves enable row level security;
drop policy if exists "content is public" on public.monster_traits;
create policy "content is public" on public.monster_traits for select using (true);
drop policy if exists "content is public" on public.monster_moves;
create policy "content is public" on public.monster_moves for select using (true);
grant select on public.monster_traits, public.monster_moves to anon, authenticated;

insert into public.monster_traits (id, name, blurb, sort) values
  ('unbreakable', 'Unbreakable', 'No single hit removes more than 12% of its health bar. The rest is wasted.', 1),
  ('retribution', 'Retribution', 'A hit for more than 10% of its bar is partly thrown back at you (15% of it, at most 15% of your HP). Many smaller hits slip under it.', 2),
  ('adaptive', 'Adaptive hide', 'Each hit of the same damage type in a row adds 8% resistance to it, up to 40%. Switch damage type to clear it.', 3),
  ('devour', 'Devour', 'Heals for 40% of the damage it deals to you. Dodge, Defend and shields starve it.', 4),
  ('regrowth', 'Regrowth', 'Regrows 1% of its bar every turn unless it suffers damage over time.', 5),
  ('thorns', 'Thorned hide', 'Throws back 8% of every physical hit made within its reach (at most 6% of your HP a hit). Strike from range to avoid it.', 6),
  ('tenacity', 'Tenacity', 'Can be stunned only once every 4 turns, and weakening works half as well.', 7),
  ('evasive', 'Evasive', '15% chance to slip any hit that is not a sure critical.', 8),
  ('enrage', 'Enrage', 'Late in the fight it hits 10% harder every turn. Do not stall.', 9)
on conflict (id) do update set name = excluded.name, blurb = excluded.blurb, sort = excluded.sort;

insert into public.monster_moves (id, name, blurb, warned, sort) values
  ('heavy', 'Crushing blow', 'Announced as the turn begins. Hits for double damage: Defend that turn.', true, 1),
  ('flurry', 'Flurry', 'Three quick hits at half strength each. Each can be dodged.', false, 2),
  ('bleed', 'Rending strike', 'A normal hit that leaves you bleeding for 3 turns.', false, 3),
  ('burn', 'Searing strike', 'A normal hit that sets you alight for 3 turns. Resistance to its damage type helps.', false, 3),
  ('poison', 'Venom', 'A weaker hit that poisons you for 4 turns. Poison resistance helps.', false, 4),
  ('sunder', 'Sunder', 'A normal hit that tears your armor: 30% less physical resistance for 3 turns.', false, 5),
  ('drain', 'Draining bite', 'A normal hit that heals it for all the damage dealt.', false, 6),
  ('mend', 'Lick wounds', 'Skips its attack and recovers 8% of its bar.', false, 7),
  ('enfeeble', 'Chilling roar', 'No damage, but you deal 25% less for 2 turns.', false, 8),
  ('barrier', 'Barrier', 'Skips its attack and raises a barrier worth 10% of its bar that soaks your hits.', false, 9),
  ('mana_burn', 'Mana burn', 'Announced as the turn begins. Burns 20% of your mana unless you Defend.', true, 10),
  ('silence', 'Sealing shriek', 'Announced as the turn begins. Seals your skills for a turn unless you Defend.', true, 11),
  ('daze', 'Stunning blow', 'Announced as the turn begins. A hard hit that costs you your next attack unless you Defend.', true, 12),
  ('counter', 'Counter stance', 'Announced as your turn begins. Every blow you land that turn from within its reach is answered at 150%. Defend, wait, use your belt, or strike from out of reach.', true, 13)
on conflict (id) do update set name = excluded.name, blurb = excluded.blurb, warned = excluded.warned, sort = excluded.sort;

-- ---------------------------------------------------------------------------
-- Small helpers
-- ---------------------------------------------------------------------------
create or replace function public.ms_has(ms jsonb, t text) returns boolean language sql immutable as $$
  select coalesce(ms -> 'traits' ? t, false)
$$;

-- The monster's state for a fresh fight ({} = an old-style monster with no kit).
create or replace function public.m_state_new(m public.monsters) returns jsonb language sql stable as $$
  select case when m.id is null or (cardinality(m.traits) = 0 and cardinality(m.moves) = 0 and m.phase2 is null)
    then '{}'::jsonb
    else jsonb_strip_nulls(jsonb_build_object(
      'phase', 1, 'phases', case when m.phase2 is not null then 2 else 1 end,
      'traits', to_jsonb(m.traits), 'moves', to_jsonb(m.moves), 'every', m.move_every, 'p2', m.phase2)) end
$$;

-- Which special the monster uses on this turn (null = a plain attack). Fixed rotation.
create or replace function public.m_plan(ms jsonb, p_turn int) returns jsonb language plpgsql immutable as $$
declare ev int := coalesce((ms ->> 'every')::int, 0); n int := jsonb_array_length(coalesce(ms -> 'moves', '[]'::jsonb));
        mv text; since int;
begin
  if ms is null or ms = '{}'::jsonb then return coalesce(ms, '{}'::jsonb); end if;
  ms := ms - 'next' - 'counter';
  if ev > 0 and n > 0 and p_turn > 0 and p_turn % ev = 0 then
    mv := ms -> 'moves' ->> (((p_turn / ev) - 1) % n);
    ms := ms || jsonb_build_object('next', mv);
    if mv = 'counter' then ms := ms || jsonb_build_object('counter', true); end if;
  end if;
  if public.ms_has(ms, 'enrage') then
    -- From turn 25, or 12 turns into the second phase.
    since := case when ms ? 'p2_turn' then (ms ->> 'p2_turn')::int + 12 else 25 end;
    if p_turn >= since then
      ms := ms || jsonb_build_object('rage', least(2.0, round(0.1 * (p_turn - since + 1), 2)));
    end if;
  end if;
  return ms;
end $$;

-- The line that announces a warned special (null = no warning).
create or replace function public.m_warning(mv text, nm text) returns text language sql immutable as $$
  select case mv
    when 'heavy' then format('%s gathers itself for a crushing blow. Defend!', nm)
    when 'counter' then format('%s drops into a counter stance: every blow you land this turn will be answered. Defend, wait or use your belt.', nm)
    when 'daze' then format('%s winds up a stunning blow. Defend, or lose your next attack!', nm)
    when 'silence' then format('%s draws breath for a sealing shriek. Defend to keep your skills!', nm)
    when 'mana_burn' then format('%s reaches for your mana. Defend to hold on to it!', nm)
    else null end
$$;

-- The second phase of a monster's state.
create or replace function public.m_phase2(ms jsonb, p_turn int) returns jsonb language sql immutable as $$
  select (ms - 'p2' - 'adapt' - 'barrier' - 'next' - 'counter' - 'rage') || jsonb_build_object(
    'phase', 2,
    'traits', (select coalesce(jsonb_agg(distinct t), '[]'::jsonb)
                 from (select jsonb_array_elements_text(coalesce(ms -> 'traits', '[]'::jsonb)) t
                       union select jsonb_array_elements_text(coalesce(ms -> 'p2' -> 'traits', '[]'::jsonb))) s),
    'moves', coalesce(ms -> 'p2' -> 'moves', ms -> 'moves', '[]'::jsonb),
    'every', coalesce((ms -> 'p2' ->> 'every')::int, (ms ->> 'every')::int, 0),
    'atk', coalesce((ms -> 'p2' ->> 'atk')::numeric, 1),
    'rising', true, 'p2_turn', p_turn, 'text', coalesce(ms -> 'p2' ->> 'text', ''))
$$;

create or replace function public.m_heavy_now(b public.battles) returns boolean language sql immutable as $$
  select (b.monster_heavy is not null and b.turn > 0 and b.turn % b.monster_heavy = 0)
      or coalesce(b.m_state ->> 'next', '') in ('heavy', 'daze')
$$;

-- An active affliction on the hero: its number (turns or strength), 0 when absent.
create or replace function public.hs_n(b public.battles, k text) returns numeric language sql immutable as $$
  select coalesce((b.h_state ->> k)::numeric, 0)
$$;

-- ---------------------------------------------------------------------------
-- New fights start with the monster's kit
-- ---------------------------------------------------------------------------
create or replace function public.battle_mkit_on_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare m public.monsters;
begin
  select * into m from public.monsters where id = new.monster_id;
  new.m_state := public.m_state_new(m);
  new.h_state := '{}'::jsonb;
  -- The crushing blow is now one of the moves; the old every-Nth-turn rule would double it.
  if new.m_state <> '{}'::jsonb and cardinality(m.moves) > 0 then new.monster_heavy := null; end if;
  return new;
end $$;
drop trigger if exists battle_mkit_on_insert on public.battles;
create trigger battle_mkit_on_insert before insert on public.battles
  for each row execute function public.battle_mkit_on_insert();

create or replace function public.party_mkit_on_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare m public.monsters;
begin
  if new.m_state is null or new.m_state = '{}'::jsonb then
    select * into m from public.monsters where id = new.monster_id;
    new.m_state := public.m_plan(public.m_state_new(m), new.turn);
    if new.m_state <> '{}'::jsonb and cardinality(m.moves) > 0 then new.monster_heavy := null; end if;
  end if;
  return new;
end $$;
drop trigger if exists party_mkit_on_insert on public.party_fights;
create trigger party_mkit_on_insert before insert on public.party_fights
  for each row execute function public.party_mkit_on_insert();

-- ---------------------------------------------------------------------------
-- The monster goes down: the end, or the second phase
-- ---------------------------------------------------------------------------
create or replace function public.battle_m_down(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare p2 jsonb := b.m_state -> 'p2';
begin
  if coalesce((b.m_state ->> 'phase')::int, 1) = 1 and p2 is not null and jsonb_typeof(p2) = 'object' then
    b.monster_max_hp := least(2000000000, round(b.monster_max_hp::numeric * coalesce((p2 ->> 'hp')::numeric, 1.3)))::int;
    b.monster_hp := b.monster_max_hp;
    b.m_state := public.m_phase2(b.m_state, b.turn);
    b.stunned := false; b.m_weak_turns := 0; b.m_weak_pct := 0; b.dot_turns := 0; b.dot_dmg := 0;
    b.status := 'active';
    b.log := b.log || public.log_entry(b.turn, 'info', format('%s falls... and rises again. %s',
      public.mthe(b), coalesce(p2 ->> 'text', 'Its second strength wakes: it is faster, crueler, and every wound you gave it has closed.')));
  else
    b.status := 'won';
    b.log := b.log || public.log_entry(b.turn, 'info', format('%s falls.', public.mthe(b)));
  end if;
  return b;
end $$;

-- Raw damage from the monster lands on the hero: resistance, Defend, shield. Sets
-- h_state.last = what got through. p_kill false leaves the hero at 1 HP.
create or replace function public.battle_hurt(b public.battles, raw numeric, dt text, p_kill boolean default true)
returns public.battles language plpgsql security definer set search_path = public as $$
declare r numeric; taken int; absorbed int := 0; blk boolean := false;
begin
  dt := coalesce(dt, 'physical');
  r := public.h_res(b, dt);
  if dt = 'physical' then
    if public.hs_n(b, 'sunder') > 0 and r > 0 then r := r * 0.7; end if;
    taken := greatest(1, round(least(1e9, raw * (1 - r))))::int;
    -- Block (a shield in hand, v0.13.6): a physical blow lands at half strength.
    if public.hn(b, 'block') > 0 and random() < least(0.5, public.hn(b, 'block')) then
      taken := greatest(1, round(taken * 0.5))::int; blk := true;
    end if;
  else
    taken := greatest(1, round(least(1e9, raw * (1 - r) - public.hn(b, 'def') / 4.0)))::int;
  end if;
  if b.guarding then taken := greatest(1, round(taken * 0.5))::int; end if;
  if b.shield > 0 then
    absorbed := least(b.shield, taken);
    b.shield := b.shield - absorbed;
    taken := taken - absorbed;
  end if;
  if not p_kill then taken := greatest(0, least(taken, b.hero_hp - 1)); end if;
  b.hero_hp := greatest(0, b.hero_hp - taken);
  b.dmg_taken := least(2000000000, b.dmg_taken::bigint + taken)::int;
  b.h_state := coalesce(b.h_state, '{}'::jsonb) || jsonb_build_object('last', taken, 'soak', absorbed, 'lastr', r, 'blk', blk);
  return b;
end $$;

-- ---------------------------------------------------------------------------
-- A hero's hit on the monster
-- ---------------------------------------------------------------------------
create or replace function public.battle_hit(b public.battles, mult numeric, force_crit boolean, label text, dtype text default 'physical')
returns public.battles language plpgsql security definer set search_path = public as $$
declare dmg int; crit boolean; heal int; txt text; r numeric; ms jsonb := coalesce(b.m_state, '{}'::jsonb);
        cap int; n int; note text := ''; soak int := 0; back int; raw numeric; phase0 int;
begin
  dtype := coalesce(dtype, 'physical');
  -- Evasive monsters slip 15% of hits; the hero's accuracy (v0.13.6) takes from that.
  if public.ms_has(ms, 'evasive') and not force_crit and random() < 0.15 - public.hn(b, 'acc') then
    b.log := b.log || public.log_entry(b.turn, 'hero', format('%s, but %s slips aside.', label,
      case when public.mthe(b) like 'The %' then 'the ' || substr(public.mthe(b), 5) else public.mthe(b) end));
    return b;
  end if;
  r := public.m_res(b, dtype);
  if r > 0 and dtype = 'physical' then
    r := r * (1 - least(0.9, coalesce((b.hero -> 'gear' ->> 'pierce')::numeric, 0) + public.hn(b, 'pen')));
  elsif r > 0 then
    r := r * (1 - least(0.9, public.hn(b, 'spen')));
  end if;
  if public.ms_has(ms, 'adaptive') and ms -> 'adapt' ->> 't' = dtype then
    n := coalesce((ms -> 'adapt' ->> 'n')::int, 0);
    r := least(0.9, r + least(0.40, 0.08 * n));
    if n > 0 then note := format(' (it has adapted: +%s%% resistance)', least(40, 8 * n)); end if;
  end if;
  dmg := greatest(1, round(least(1e9, public.hn(b, 'atk') * mult * (0.85 + random() * 0.3) * (1 - r)
                                    * (1 - least(0.9, public.hs_n(b, 'enfeeble_p'))))))::int;
  if b.hits = 0 and public.hn(b, 'first_strike') > 0 then
    dmg := round(least(1e9, dmg * (1 + public.hn(b, 'first_strike'))))::int;
  end if;
  crit := force_crit or random() < public.hn(b, 'crit');
  if crit then
    dmg := round(least(1e9, dmg * (2 + public.hn(b, 'crit_dmg'))))::int;
    b.crits := b.crits + 1;
  end if;
  if public.ms_has(ms, 'unbreakable') then
    cap := greatest(1, ceil(b.monster_max_hp * 0.12))::int;
    if dmg > cap then dmg := cap; note := note || ' (unbreakable: the rest is wasted)'; end if;
  end if;
  if coalesce((ms ->> 'barrier')::numeric, 0) > 0 then
    soak := least((ms ->> 'barrier')::numeric, dmg)::int;
    dmg := dmg - soak;
    ms := case when (ms ->> 'barrier')::numeric - soak <= 0 then ms - 'barrier'
               else ms || jsonb_build_object('barrier', (ms ->> 'barrier')::numeric - soak) end;
    note := note || format(' (its barrier soaks %s%s)', soak, case when ms ? 'barrier' then '' else ' and breaks' end);
  end if;
  if public.ms_has(ms, 'adaptive') then
    ms := ms || jsonb_build_object('adapt', jsonb_build_object('t', dtype,
            'n', case when ms -> 'adapt' ->> 't' = dtype then least(5, coalesce((ms -> 'adapt' ->> 'n')::int, 0) + 1) else 1 end));
  end if;
  b.m_state := ms;
  b.hits := b.hits + 1;
  b.best_hit := greatest(b.best_hit, dmg);
  b.dmg_dealt := least(2000000000, b.dmg_dealt::bigint + least(dmg, b.monster_hp))::int;
  b.monster_hp := greatest(0, b.monster_hp - dmg);
  txt := format('%s for %s%s%s%s%s.', label, dmg, public.dmg_word(dtype),
                case when crit then ' (critical!)' else '' end, public.res_note(r), note);
  heal := least(b.hero_max_hp - b.hero_hp, floor(dmg * public.hn(b, 'lifesteal'))::int);
  if heal > 0 then
    b.hero_hp := b.hero_hp + heal;
    txt := txt || format(' You drain %s HP.', heal);
  end if;
  b.log := b.log || public.log_entry(b.turn, 'hero', txt);
  phase0 := coalesce((ms ->> 'phase')::int, 1);
  if b.monster_hp <= 0 then
    b := public.battle_m_down(b);
  end if;
  -- What the monster gives back. Not on the blow that ends a phase.
  if b.status = 'active' and dmg > 0 and coalesce((b.m_state ->> 'phase')::int, 1) = phase0 then
    back := 0;
    if public.ms_has(ms, 'retribution') and dmg > b.monster_max_hp * 0.10 then
      back := least(round(dmg * 0.15 * (1 - greatest(0, public.h_res(b, dtype)))), ceil(b.hero_max_hp * 0.15))::int;
      if back > 0 then
        back := greatest(0, least(back, b.hero_hp - 1));
        b.hero_hp := b.hero_hp - back;
        b.dmg_taken := least(2000000000, b.dmg_taken::bigint + back)::int;
        b.log := b.log || public.log_entry(b.turn, 'monster', format('Retribution: %s of your own blow is thrown back at you.', back));
      end if;
    end if;
    if public.ms_has(ms, 'thorns') and dtype = 'physical' and (b.group_id is not null or b.distance <= greatest(1, b.m_reach)) then
      back := least(round(dmg * 0.08 * (1 - greatest(0, public.h_res(b, 'physical')))), ceil(b.hero_max_hp * 0.06))::int;
      back := greatest(0, least(back, b.hero_hp - 1));
      if back > 0 then
        b.hero_hp := b.hero_hp - back;
        b.dmg_taken := least(2000000000, b.dmg_taken::bigint + back)::int;
        b.log := b.log || public.log_entry(b.turn, 'monster', format('Its thorned hide tears you for %s.', back));
      end if;
    end if;
    -- A counter needs the monster in reach of you: from range you are safe.
    if coalesce((ms ->> 'counter')::boolean, false) and (b.group_id is not null or b.distance <= b.m_reach) then
      raw := b.monster_atk * coalesce((ms ->> 'atk')::numeric, 1) * (1 + coalesce((ms ->> 'rage')::numeric, 0)) * 1.5 * (0.85 + random() * 0.3);
      b := public.battle_hurt(b, raw, b.m_dmg_type, true);
      b.log := b.log || public.log_entry(b.turn, 'monster', format('%s answers your blow for %s%s.',
        public.mthe(b), (b.h_state ->> 'last')::int, public.dmg_word(b.m_dmg_type)));
      if b.hero_hp <= 0 then
        b.status := 'lost';
        b.log := b.log || public.log_entry(b.turn, 'info', 'You fall.');
      end if;
    end if;
  end if;
  return b;
end $$;

-- ---------------------------------------------------------------------------
-- The start of a turn: afflictions tick, the monster picks its move
-- ---------------------------------------------------------------------------
create or replace function public.battle_h_tick(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare hs jsonb := coalesce(b.h_state, '{}'::jsonb); k text; d int; t int; alone boolean := b.group_id is null;
begin
  hs := hs - 'last' - 'soak' - 'lastr' - 'blk';
  if hs = '{}'::jsonb then b.h_state := hs; return b; end if;
  foreach k in array array['bleed', 'burn', 'poison'] loop
    if hs ? k then
      d := greatest(1, coalesce((hs -> k ->> 'd')::int, 1)); t := coalesce((hs -> k ->> 't')::int, 0);
      -- In a party fight an affliction never finishes a hero off (the group engine has no hook for it).
      d := least(d, greatest(0, b.hero_hp - case when alone then 0 else 1 end));
      b.hero_hp := b.hero_hp - d;
      b.dmg_taken := least(2000000000, b.dmg_taken::bigint + d)::int;
      b.log := b.log || public.log_entry(b.turn, 'monster', format(case k when 'bleed' then 'You bleed for %s.' when 'burn' then 'You burn for %s.' else 'Poison eats at you for %s.' end, d));
      if t <= 1 then hs := hs - k; else hs := jsonb_set(hs, array[k, 't'], to_jsonb(t - 1)); end if;
      if b.hero_hp <= 0 then
        b.status := 'lost';
        b.log := b.log || public.log_entry(b.turn, 'info', 'You fall.');
        b.h_state := hs;
        return b;
      end if;
    end if;
  end loop;
  foreach k in array array['sunder', 'enfeeble', 'silence', 'daze'] loop
    if hs ? k then
      t := (hs ->> k)::int - 1;
      if t <= 0 then
        hs := hs - k;
        if k = 'enfeeble' then hs := hs - 'enfeeble_p'; end if;
        if k in ('sunder', 'enfeeble') then
          b.log := b.log || public.log_entry(b.turn, 'info', case k when 'sunder' then 'Your armor holds again.' else 'Your strength returns.' end);
        end if;
      else
        hs := jsonb_set(hs, array[k], to_jsonb(t));
      end if;
    end if;
  end loop;
  b.h_state := hs;
  return b;
end $$;

create or replace function public.battle_begin_turn(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare lim int := case when coalesce((b.m_state ->> 'phases')::int, 1) > 1 then 60 else 40 end; w text; rage0 numeric;
begin
  b.turn := b.turn + 1;
  if b.turn > lim then
    b.status := 'fled';
    b.log := b.log || public.log_entry(b.turn, 'info', format('%s loses interest and slinks away.', public.mthe(b)));
    return b;
  end if;
  b.guarding := false;
  b.skill_cd := greatest(0, b.skill_cd - 1);
  b.skill_cds := coalesce((select jsonb_object_agg(key, greatest(0, value::int - 1))
                             from jsonb_each_text(b.skill_cds)), '{}'::jsonb);
  if b.turn > 1 then
    -- Mana and health trickle back each turn (Spirit and Vitality raise the rates, v0.13.6).
    b.mana := least(b.max_mana, b.mana + greatest(1, round(b.max_mana * coalesce((b.hero ->> 'mregen')::numeric, 0.05)))::int);
    if public.hn(b, 'regen') > 0 and b.hero_hp < b.hero_max_hp then
      b.hero_hp := least(b.hero_max_hp, b.hero_hp + greatest(1, round(b.hero_max_hp * least(0.05, public.hn(b, 'regen'))))::int);
    end if;
  end if;
  b.speed_meter := b.speed_meter + public.hn(b, 'speed');
  b.swings_left := greatest(1, floor(b.speed_meter)::int);
  b.speed_meter := greatest(0, b.speed_meter - b.swings_left);
  b.swings_total := b.swings_left;
  b := public.battle_h_tick(b);
  if b.status <> 'active' then return b; end if;
  if b.monster_heavy is not null and b.turn % b.monster_heavy = 0 then
    b.log := b.log || public.log_entry(b.turn, 'monster',
      format('%s gathers itself for a crushing blow. Defend!', public.mthe(b)));
  end if;
  -- In a party fight the shared state is planned once by the group engine.
  if b.group_id is null and b.m_state <> '{}'::jsonb then
    rage0 := coalesce((b.m_state ->> 'rage')::numeric, 0);
    b.m_state := public.m_plan(b.m_state, b.turn);
    if not coalesce((b.m_state ->> 'rising')::boolean, false) then
      w := public.m_warning(b.m_state ->> 'next', public.mthe(b));
      if w is not null then b.log := b.log || public.log_entry(b.turn, 'monster', w); end if;
    end if;
    if rage0 = 0 and coalesce((b.m_state ->> 'rage')::numeric, 0) > 0 then
      b.log := b.log || public.log_entry(b.turn, 'monster', format('%s flies into a rage. It hits harder every turn now!', public.mthe(b)));
    end if;
  end if;
  return b;
end $$;

-- ---------------------------------------------------------------------------
-- The monster's action
-- ---------------------------------------------------------------------------
create or replace function public.battle_monster_strike(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare raw numeric; taken int; refl int; heavy boolean; r numeric; dt text; tgt int; p jsonb; php int;
        ms jsonb := coalesce(b.m_state, '{}'::jsonb); mv text; mult numeric := 1; nhit int := 1; atk numeric;
        heal int; verb text := 'hits'; total int := 0; nm text := public.mthe(b); soak int; tough boolean;
        d int; n int; g0 boolean := b.guarding; burn int; ten numeric := least(0.6, public.hn(b, 'tenacity'));
begin
  mv := ms ->> 'next';
  tough := public.ms_has(ms, 'tenacity');
  heavy := (b.monster_heavy is not null and b.turn > 0 and b.turn % b.monster_heavy = 0) or mv = 'heavy';
  dt := coalesce(b.m_dmg_type, 'physical');
  atk := b.monster_atk * coalesce((ms ->> 'atk')::numeric, 1) * (1 + coalesce((ms ->> 'rage')::numeric, 0));
  if b.m_weak_turns > 0 then atk := atk * (1 - b.m_weak_pct * case when tough then 0.5 else 1 end); end if;

  if b.stunned and tough and b.turn < coalesce((ms ->> 'stun_ok')::int, 0) then
    b.stunned := false;
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s shrugs off the stun.', nm));
  end if;

  if b.stunned then
    b.stunned := false;
    if tough then ms := ms || jsonb_build_object('stun_ok', b.turn + 4); end if;
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s is stunned and cannot strike.', nm));
  elsif coalesce((ms ->> 'rising')::boolean, false) then
    ms := ms - 'rising';
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s gathers its strength.', nm));
  elsif mv = 'mend' and b.monster_hp < b.monster_max_hp then
    heal := least(b.monster_max_hp - b.monster_hp, greatest(1, round(b.monster_max_hp * 0.08)))::int;
    b.monster_hp := b.monster_hp + heal;
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s licks its wounds and recovers %s HP.', nm, heal));
  elsif mv = 'barrier' then
    ms := ms || jsonb_build_object('barrier', greatest(1, round(b.monster_max_hp * 0.10)));
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s raises a barrier that will soak %s damage.', nm, ms ->> 'barrier'));
  elsif mv = 'enfeeble' then
    b.h_state := coalesce(b.h_state, '{}'::jsonb) || jsonb_build_object('enfeeble', 3, 'enfeeble_p', round(case when g0 then 0.12 else 0.25 end * (1 - ten), 2));
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s lets out a chilling roar: you deal %s%% less damage for 2 turns.', nm, round(case when g0 then 12 else 25 end * (1 - ten))));
  else
    if heavy then mult := 2; verb := 'crushes';
    elsif mv = 'flurry' then nhit := 3; mult := 0.5; verb := 'rakes';
    elsif mv = 'poison' then mult := 0.7; verb := 'bites';
    elsif mv = 'silence' then mult := 0.6; verb := 'shrieks at';
    elsif mv = 'mana_burn' then mult := 0.8; verb := 'sears';
    elsif mv = 'daze' then mult := 1.2; verb := 'slams';
    elsif mv = 'drain' then verb := 'drains';
    elsif mv = 'bleed' then verb := 'rends';
    elsif mv = 'burn' then verb := 'sears';
    elsif mv = 'sunder' then verb := 'sunders';
    end if;
    if mv is null and not heavy then
      tgt := public.pet_alive(b);
      if tgt is not null and random() >= public.pet_target_chance() then tgt := null; end if;
    end if;
    if tgt is not null then
      p := b.pets -> tgt;
      raw := atk * (0.85 + random() * 0.3);
      if dt = 'physical' then
        taken := greatest(1, round(least(1e9, raw - coalesce((p ->> 'def')::numeric, 0) / 2.0)))::int;
      else
        taken := greatest(1, round(least(1e9, raw - coalesce((p ->> 'def')::numeric, 0) / 4.0)))::int;
      end if;
      php := greatest(0, (p ->> 'hp')::numeric - taken)::int;
      b.pets := jsonb_set(b.pets, array[tgt::text, 'hp'], to_jsonb(php));
      b.log := b.log || public.log_entry(b.turn, 'monster', format('%s turns on %s and hits it for %s%s.',
        nm, public.pet_label(p, false), taken, public.dmg_word(dt)));
      if php <= 0 then
        b.log := b.log || public.log_entry(b.turn, 'pet', format('%s falls. %s', public.pet_label(p), case when coalesce((p ->> 'hired')::boolean, false)
        then 'They will be back on their feet for the next fight.' else 'It will be back for the next fight.' end));
      end if;
    else
      for i in 1 .. nhit loop
        if random() < public.hn(b, 'dodge') then
          b.log := b.log || public.log_entry(b.turn, 'monster', format('%s attacks. You dodge.', nm));
          continue;
        end if;
        raw := atk * (0.85 + random() * 0.3) * mult;
        b := public.battle_hurt(b, raw, dt, true);
        taken := (b.h_state ->> 'last')::int; soak := (b.h_state ->> 'soak')::int; r := (b.h_state ->> 'lastr')::numeric;
        total := total + taken;
        b.log := b.log || public.log_entry(b.turn, 'monster', format('%s %s you for %s%s%s%s%s%s.',
          nm, verb, taken, public.dmg_word(dt),
          case when b.guarding then ' (defended, half)' else '' end,
          case when coalesce((b.h_state ->> 'blk')::boolean, false) then ' (blocked, half)' else '' end,
          case when soak > 0 then format(', your shield absorbs %s', soak) else '' end,
          case when dt <> 'physical' and r >= 0.3 then ', you resist much of it' else '' end));
        if b.hero_hp <= 0 then
          b.status := 'lost';
          b.log := b.log || public.log_entry(b.turn, 'info', 'You fall.');
          b.m_state := ms - 'next' - 'counter';
          return b;
        end if;
        -- Crown of Thorns: reflect from the full blow, before armor and resistance. Without it,
        -- thorns reflect only what got through.
        refl := round(least(1e9, case when public.has_crown_of_thorns(b.character_id) then raw else taken end
                       * least(0.30, public.hn(b, 'thorns')) * (1 - public.m_res(b, 'physical'))))::int;
        if refl > 0 then
          if public.ms_has(ms, 'unbreakable') then refl := least(refl, greatest(1, ceil(b.monster_max_hp * 0.12))::int); end if;
          b.dmg_dealt := least(2000000000, b.dmg_dealt::bigint + least(refl, b.monster_hp))::int;
          b.monster_hp := greatest(0, b.monster_hp - refl);
          b.log := b.log || public.log_entry(b.turn, 'pet', format('Your thorns tear it for %s.', refl));
          if b.monster_hp <= 0 then
            b.m_state := ms;
            b := public.battle_m_down(b);
            ms := b.m_state;
            exit;
          end if;
        end if;
      end loop;

      -- What the blow leaves behind, if any of it got through.
      if b.status = 'active' and total > 0 and coalesce((ms ->> 'rising')::boolean, false) is not true then
        if mv = 'bleed' then
          d := greatest(1, round(atk * 0.25 * (1 - ten)))::int;
          b.h_state := b.h_state || jsonb_build_object('bleed', jsonb_build_object('d', d, 't', 3));
          b.log := b.log || public.log_entry(b.turn, 'monster', format('You are bleeding: %s a turn for 3 turns.', d));
        elsif mv = 'burn' then
          d := greatest(1, round(atk * 0.30 * (1 - ten) * (1 - greatest(0, public.h_res(b, dt)))))::int;
          b.h_state := b.h_state || jsonb_build_object('burn', jsonb_build_object('d', d, 't', 3));
          b.log := b.log || public.log_entry(b.turn, 'monster', format('You are set alight: %s a turn for 3 turns.', d));
        elsif mv = 'poison' then
          n := least(3, coalesce((b.h_state -> 'poison' ->> 'n')::int, 0) + 1);
          d := greatest(1, round(atk * 0.18 * n * (1 - ten) * (1 - greatest(0, public.h_res(b, 'poison')))))::int;
          b.h_state := b.h_state || jsonb_build_object('poison', jsonb_build_object('d', d, 't', 4, 'n', n));
          b.log := b.log || public.log_entry(b.turn, 'monster', format('You are poisoned%s: %s a turn for 4 turns.',
            case when n > 1 then format(' (x%s)', n) else '' end, d));
        elsif mv = 'sunder' then
          b.h_state := b.h_state || jsonb_build_object('sunder', 4);
          b.log := b.log || public.log_entry(b.turn, 'monster', 'Your armor is torn open: 30% less physical resistance for 3 turns.');
        elsif mv = 'drain' then
          heal := least(b.monster_max_hp - b.monster_hp, total);
          if heal > 0 then
            b.monster_hp := b.monster_hp + heal;
            b.log := b.log || public.log_entry(b.turn, 'monster', format('%s drinks %s HP from the wound.', nm, heal));
          end if;
        elsif mv in ('silence', 'daze') and not g0 and random() < ten then
          b.log := b.log || public.log_entry(b.turn, 'info', 'Your resolve holds: you shake it off.');
        elsif mv = 'silence' and not g0 then
          b.h_state := b.h_state || jsonb_build_object('silence', 2);
          b.log := b.log || public.log_entry(b.turn, 'monster', 'Your skills are sealed for your next turn.');
        elsif mv = 'mana_burn' and not g0 and b.max_mana > 0 then
          burn := least(b.mana, round(b.max_mana * 0.20)::int);
          b.mana := b.mana - burn;
          b.log := b.log || public.log_entry(b.turn, 'monster', format('It burns away %s of your mana.', burn));
        elsif mv = 'daze' and not g0 then
          b.h_state := b.h_state || jsonb_build_object('daze', 2);
          b.log := b.log || public.log_entry(b.turn, 'monster', 'You are dazed: no attack or skill on your next turn.');
        end if;
        if mv in ('silence', 'mana_burn', 'daze') and g0 then
          b.log := b.log || public.log_entry(b.turn, 'info', 'Braced behind your guard, you keep your wits.');
        end if;
        if public.ms_has(ms, 'devour') and mv is distinct from 'drain' then
          heal := least(b.monster_max_hp - b.monster_hp, round(total * 0.40)::int);
          if heal > 0 then
            b.monster_hp := b.monster_hp + heal;
            b.log := b.log || public.log_entry(b.turn, 'monster', format('%s devours %s HP from your wound.', nm, heal));
          end if;
        end if;
      end if;
    end if;
  end if;
  if b.m_weak_turns > 0 then b.m_weak_turns := b.m_weak_turns - 1; end if;
  if b.status = 'active' or b.status = 'won' then b.m_state := ms - 'next' - 'counter'; end if;
  return b;
end $$;

-- Regrowth, then the old turn (lingering spell, companions, advance or strike, next turn).
create or replace function public.battle_monster_turn(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare dmg int; r numeric; heal int;
begin
  if b.status <> 'active' then return b; end if;
  if public.ms_has(b.m_state, 'regrowth') and b.dot_turns <= 0 and b.monster_hp < b.monster_max_hp
     and coalesce((b.m_state ->> 'rising')::boolean, false) is not true then
    heal := least(b.monster_max_hp - b.monster_hp, greatest(1, round(b.monster_max_hp * 0.01)))::int;
    b.monster_hp := b.monster_hp + heal;
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s regrows %s HP.', public.mthe(b), heal));
  end if;
  if b.dot_turns > 0 then
    r := public.m_res(b, b.dot_type);
    dmg := least(greatest(1, round(b.dot_dmg * (1 - r)))::int, b.monster_hp);
    if public.ms_has(b.m_state, 'unbreakable') then dmg := least(dmg, greatest(1, ceil(b.monster_max_hp * 0.12))::int); end if;
    b.dmg_dealt := least(2000000000, b.dmg_dealt::bigint + dmg)::int;
    b.monster_hp := b.monster_hp - dmg;
    b.dot_turns := b.dot_turns - 1;
    b.log := b.log || public.log_entry(b.turn, 'pet', format('It suffers %s%s from your lingering spell%s.',
                                       dmg, public.dmg_word(b.dot_type), public.res_note(r)));
    if b.monster_hp <= 0 then
      b := public.battle_m_down(b);
      if b.status <> 'active' then return b; end if;
    end if;
  end if;
  b := public.battle_pets_act(b);
  if b.status <> 'active' then return b; end if;
  if b.group_id is null and b.distance > b.m_reach then
    b := public.battle_monster_advance(b);
    b.m_state := b.m_state - 'next' - 'counter';
  else
    b := public.battle_monster_strike(b);
  end if;
  if b.status <> 'active' then return b; end if;
  return public.battle_begin_turn(b);
end $$;

-- ---------------------------------------------------------------------------
-- Patches to older functions (text replacement, each applied once)
-- ---------------------------------------------------------------------------
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;  -- already patched
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- Companions finishing a phase.
select pg_temp.patch('public.battle_pets_act(public.battles)'::regprocedure,
$a$      if b.monster_hp <= 0 then
        b.status := 'won';
        b.log := b.log || public.log_entry(b.turn, 'info', format('%s falls.', public.mthe(b)));
      end if;$a$,
$b$      if b.monster_hp <= 0 then
        b := public.battle_m_down(b);
      end if;$b$);

-- Bombs passed their label and damage type the wrong way round.
select pg_temp.patch('public.battle_use(public.battles, text)'::regprocedure,
$a$b := public.battle_hit(b, k.bomb_mult, false, coalesce(k.bomb_type, 'fire'), format('Your %s bursts', k.name));$a$,
$b$b := public.battle_hit(b, k.bomb_mult, false, format('Your %s bursts', k.name), coalesce(k.bomb_type, 'fire'));$b$);

-- Auto skill choice: Defend-style skills on any announced hard blow.
select pg_temp.patch('public.pick_skill(public.battles)'::regprocedure,
$a$     and (not s.guard or (b.monster_heavy is not null and b.turn % b.monster_heavy = 0)
                       or b.hero_hp < b.hero_max_hp * 0.35)$a$,
$b$     and (not s.guard or public.m_heavy_now(b)
                       or b.hero_hp < b.hero_max_hp * 0.35)$b$);
select pg_temp.patch('public.pick_skill(public.battles)'::regprocedure,
$a$          when s.guard and b.monster_heavy is not null and b.turn % b.monster_heavy = 0 then 95$a$,
$b$          when s.guard and public.m_heavy_now(b) then 95$b$);

-- A two-phase win pays half again as much XP and gold.
select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
$a$  mult numeric := public.reward_mult(b.kind); inv_id bigint;$a$,
$b$  mult numeric := public.reward_mult(b.kind) * case when coalesce((b.m_state ->> 'phase')::int, 1) >= 2 then 1.5 else 1 end; inv_id bigint;$b$);

-- ---------------------------------------------------------------------------
-- Actions: sealed skills and a dazed hero
-- ---------------------------------------------------------------------------
create or replace function public.battle_act(b public.battles, act text) returns public.battles
language plpgsql security definer set search_path = public as $$
begin
  if b.status = 'active' and jsonb_array_length(coalesce(b.hero -> 'buffs', '[]'::jsonb)) > 0 then
    b := public.battle_expire_buffs(b);
  end if;
  if b.status = 'active' and public.hs_n(b, 'daze') > 0 and (act = 'attack' or act like 'skill%') then
    if b.mode = 'auto' then act := 'guard';
    else raise exception 'You are dazed: Defend, wait or use your belt this turn'; end if;
  end if;
  if b.status = 'active' and public.hs_n(b, 'silence') > 0 and act like 'skill%' then
    if b.mode = 'auto' then act := 'attack';
    else raise exception 'Your skills are sealed this turn'; end if;
  end if;
  if act = 'bandage' then
    if b.bandages < 1 then raise exception 'Nothing left on your belt for this fight'; end if;
    return public.battle_use(b, coalesce(b.hero ->> 'belt_id', 'bandage'));
  elsif act = 'potion' then
    if b.potions < 1 or b.hero ->> 'potion_id' is null then raise exception 'No mana potions left on your belt for this fight'; end if;
    return public.battle_use(b, b.hero ->> 'potion_id');
  elsif act like 'use:%' then
    return public.battle_use(b, substr(act, 5));
  end if;
  return public.battle_act_core(b, act);
end $$;

-- ---------------------------------------------------------------------------
-- Saving
-- ---------------------------------------------------------------------------
create or replace function public.battle_save(b public.battles) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.battle_save_core(b);
  update public.battles set potions = b.potions where id = b.id and potions is distinct from b.potions;
  update public.battles set hero = b.hero where id = b.id and hero is distinct from b.hero;
  update public.battles set m_state = coalesce(b.m_state, '{}'::jsonb), h_state = coalesce(b.h_state, '{}'::jsonb)
   where id = b.id and (m_state is distinct from b.m_state or h_state is distinct from b.h_state);
end $$;

-- ---------------------------------------------------------------------------
-- Party fights share the monster's state
-- ---------------------------------------------------------------------------
create or replace function public.party_pull(b public.battles, g public.party_fights) returns public.battles
language plpgsql immutable as $$
begin
  b.monster_hp := g.monster_hp; b.monster_max_hp := g.monster_max_hp; b.stunned := g.stunned;
  b.m_weak_turns := g.m_weak_turns; b.m_weak_pct := g.m_weak_pct;
  b.dot_dmg := g.dot_dmg; b.dot_turns := g.dot_turns; b.dot_type := g.dot_type;
  b.m_state := coalesce(g.m_state, '{}'::jsonb);
  return b;
end $$;

create or replace function public.party_push(g public.party_fights, b public.battles) returns public.party_fights
language plpgsql immutable as $$
begin
  g.monster_hp := b.monster_hp; g.monster_max_hp := b.monster_max_hp; g.stunned := b.stunned;
  g.m_weak_turns := b.m_weak_turns; g.m_weak_pct := b.m_weak_pct;
  g.dot_dmg := b.dot_dmg; g.dot_turns := b.dot_turns; g.dot_type := b.dot_type;
  g.m_state := coalesce(b.m_state, '{}'::jsonb);
  return g;
end $$;

create or replace function public.party_fight_save(g public.party_fights) returns void
language sql security definer set search_path = public as $$
  update public.party_fights set
    monster_hp = g.monster_hp, monster_max_hp = g.monster_max_hp, stunned = g.stunned,
    m_weak_turns = g.m_weak_turns, m_weak_pct = g.m_weak_pct,
    dot_dmg = g.dot_dmg, dot_turns = g.dot_turns, dot_type = g.dot_type, turn = g.turn, status = g.status,
    turn_ends_at = g.turn_ends_at, log = g.log, ended_at = g.ended_at, m_state = coalesce(g.m_state, '{}'::jsonb)
  where id = g.id
$$;

-- The shared monster goes down at group level (lingering spell).
create or replace function public.party_m_down(g public.party_fights) returns public.party_fights
language plpgsql security definer set search_path = public as $$
declare p2 jsonb := g.m_state -> 'p2'; nm text := case when g.kind = 'boss' or g.monster_name like 'The %' then g.monster_name else 'The ' || g.monster_name end;
begin
  if g.monster_hp > 0 then return g; end if;
  if coalesce((g.m_state ->> 'phase')::int, 1) = 1 and p2 is not null and jsonb_typeof(p2) = 'object' then
    g.monster_max_hp := least(2000000000, round(g.monster_max_hp::numeric * coalesce((p2 ->> 'hp')::numeric, 1.3)))::int;
    g.monster_hp := g.monster_max_hp;
    g.m_state := public.m_phase2(g.m_state, g.turn);
    g.stunned := false; g.m_weak_turns := 0; g.m_weak_pct := 0; g.dot_turns := 0; g.dot_dmg := 0;
    g.log := g.log || public.log_entry(g.turn, 'info', format('%s falls... and rises again. %s', nm,
      coalesce(p2 ->> 'text', 'Its second strength wakes: it is faster, crueler, and every wound you gave it has closed.')));
  else
    g.log := g.log || public.log_entry(g.turn, 'info', format('%s falls.', nm));
  end if;
  return g;
end $$;

create or replace function public.party_monster_turn(g public.party_fights) returns public.party_fights
language plpgsql security definer set search_path = public as $$
declare b public.battles; dmg int; r numeric; n0 int; lg jsonb; weak int; heal int; w text; rage0 numeric;
        nm text := case when g.kind = 'boss' or g.monster_name like 'The %' then g.monster_name else 'The ' || g.monster_name end;
        lim int := case when coalesce((g.m_state ->> 'phases')::int, 1) > 1 then 60 else 40 end;
begin
  if g.status <> 'active' then return g; end if;
  if public.ms_has(g.m_state, 'regrowth') and g.dot_turns <= 0 and g.monster_hp < g.monster_max_hp
     and coalesce((g.m_state ->> 'rising')::boolean, false) is not true then
    heal := least(g.monster_max_hp - g.monster_hp, greatest(1, round(g.monster_max_hp * 0.01)))::int;
    g.monster_hp := g.monster_hp + heal;
    g.log := g.log || public.log_entry(g.turn, 'monster', format('%s regrows %s HP.', nm, heal));
  end if;
  if g.dot_turns > 0 then
    r := least(0.9, greatest(-1, coalesce((g.m_res ->> g.dot_type)::numeric, 0)));
    dmg := least(greatest(1, round(g.dot_dmg * (1 - r)))::int, g.monster_hp);
    if public.ms_has(g.m_state, 'unbreakable') then dmg := least(dmg, greatest(1, ceil(g.monster_max_hp * 0.12))::int); end if;
    g.monster_hp := g.monster_hp - dmg;
    g.dot_turns := g.dot_turns - 1;
    g.log := g.log || public.log_entry(g.turn, 'pet', format('It suffers %s%s from a lingering spell%s.',
                                       dmg, public.dmg_word(g.dot_type), public.res_note(r)));
    if g.monster_hp <= 0 then
      g := public.party_m_down(g);
      if g.monster_hp <= 0 then return public.party_finish(g, 'won'); end if;
    end if;
  end if;

  for b in select * from public.battles where group_id = g.id and status = 'active'
                                          and jsonb_array_length(pets) > 0 order by id for update loop
    b := public.party_pull(b, g);
    n0 := jsonb_array_length(b.log);
    b := public.battle_pets_act(b);
    g := public.party_copy_log(g, b, n0);
    g := public.party_push(g, b);
    perform public.battle_save(b);
    if b.status = 'won' then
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
    g.monster_hp := b.monster_hp; g.monster_max_hp := b.monster_max_hp;
    g.stunned := b.stunned;
    g.m_state := coalesce(b.m_state, '{}'::jsonb);
    if coalesce((g.m_state ->> 'phase')::int, 1) = 2 and b.dot_turns = 0 then g.dot_turns := 0; g.dot_dmg := 0; weak := 0; end if;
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
  if g.turn > lim then return public.party_finish(g, 'fled'); end if;
  -- The monster picks this turn's move once, for the whole party.
  if g.m_state <> '{}'::jsonb then
    rage0 := coalesce((g.m_state ->> 'rage')::numeric, 0);
    g.m_state := public.m_plan(g.m_state, g.turn);
    if not coalesce((g.m_state ->> 'rising')::boolean, false) then
      w := public.m_warning(g.m_state ->> 'next', nm);
      if w is not null then g.log := g.log || public.log_entry(g.turn, 'monster', w); end if;
    end if;
    if rage0 = 0 and coalesce((g.m_state ->> 'rage')::numeric, 0) > 0 then
      g.log := g.log || public.log_entry(g.turn, 'monster', format('%s flies into a rage. It hits harder every turn now!', nm));
    end if;
  end if;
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
      format('%s gathers itself for a crushing blow. Defend!', nm));
  end if;
  g.turn_ends_at := now() + public.party_turn_time();
  return g;
end $$;

-- A hero who runs out of time acts on instinct: no sealed skills, and Defend when dazed.
select pg_temp.patch('public.party_timeout(public.party_fights)'::regprocedure,
$a$      sid := public.pick_skill(b);
      g := public.party_hero_act(g, b, coalesce('skill:' || sid, 'attack'));$a$,
$b$      sid := case when public.hs_n(b, 'silence') > 0 or public.hs_n(b, 'daze') > 0 then null else public.pick_skill(b) end;
      g := public.party_hero_act(g, b, case when public.hs_n(b, 'daze') > 0 then 'guard' else coalesce('skill:' || sid, 'attack') end);$b$);

-- Calling for help hands the monster over as it stands, kit included.
select pg_temp.patch('public.call_for_help()'::regprocedure,
$a$  update public.battles set group_id = g.id, distance = 0, log = g.log where id = b.id;$a$,
$b$  update public.party_fights set m_state = coalesce(b.m_state, '{}'::jsonb), monster_heavy = b.monster_heavy where id = g.id;
  update public.battles set group_id = g.id, distance = 0, log = g.log where id = b.id;$b$);

-- The party view shows the shared state.
select pg_temp.patch('public.party_fight_json(bigint, uuid)'::regprocedure,
$a$    'turn', g.turn, 'status', g.status,$a$,
$b$    'm_state', g.m_state, 'turn', g.turn, 'status', g.status,$b$);

revoke execute on function public.battle_m_down(public.battles) from public, anon, authenticated;
revoke execute on function public.battle_hurt(public.battles, numeric, text, boolean) from public, anon, authenticated;
revoke execute on function public.battle_h_tick(public.battles) from public, anon, authenticated;
revoke execute on function public.party_m_down(public.party_fights) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Kits for every monster (deterministic: the same monster always gets the same kit)
-- ---------------------------------------------------------------------------
-- * Normal monsters: one move from level 8, two from level 20, a rotation every 4th turn (every
--   3rd from level 30) and one light trait from level 30. Never a move that needs a warning, so
--   Auto-Battle stays fair.
-- * Aggressive monsters: a move from the start, two from level 10, every 3rd turn, a trait from 20.
-- * Bosses: crushing blow plus two themed moves every 3rd turn; Unbreakable from level 10, a
--   themed trait, a second from level 25. Phase two: a bigger bar, harder hits, a special every
--   2nd turn including one announced control move, Enrage and one more trait.
-- * Settlement guards keep their old crushing blow and get no kit.
create or replace function pg_temp.pick(pool text[], h bigint, k int) returns text language sql immutable as $$
  select pool[1 + ((h / (7 ^ k)::bigint) % cardinality(pool))::int]
$$;

do $$
declare m record; h bigint; pool text[]; tpool text[]; mv text[]; tr text[]; p2mv text[]; p2tr text[]; ctl text; extra text; x text;
begin
  for m in select * from public.monsters where kind in ('normal', 'aggressive', 'boss') loop
    h := abs(hashtext(m.id))::bigint;
    pool := case m.dmg_type
      when 'physical' then array['bleed', 'sunder', 'flurry']
      when 'fire' then array['burn', 'flurry', 'enfeeble']
      when 'frost' then array['enfeeble', 'sunder', 'barrier']
      when 'lightning' then array['flurry', 'barrier', 'burn']
      when 'poison' then array['poison', 'drain', 'mend']
      when 'shadow' then array['drain', 'enfeeble', 'bleed']
      else array['barrier', 'enfeeble', 'burn'] end;
    tpool := case m.dmg_type
      when 'physical' then array['thorns', 'tenacity']
      when 'fire' then array['retribution', 'thorns']
      when 'frost' then array['tenacity', 'adaptive']
      when 'lightning' then array['evasive', 'retribution']
      when 'poison' then array['regrowth', 'devour']
      when 'shadow' then array['devour', 'evasive']
      else array['adaptive', 'retribution'] end;
    mv := '{}'; tr := '{}';
    if m.kind = 'normal' then
      if m.level >= 8 then mv := array[pg_temp.pick(pool, h, 0)]; end if;
      if m.level >= 20 then
        x := pg_temp.pick(pool, h, 1);
        if x = mv[1] then x := pool[1 + (array_position(pool, x) % cardinality(pool))]; end if;
        mv := mv || x;
      end if;
      if m.level >= 30 then tr := array[pg_temp.pick(array['evasive', 'regrowth', 'devour', 'tenacity', 'thorns'], h, 2)]; end if;
      update public.monsters set moves = mv, traits = tr, phase2 = null,
             move_every = case when cardinality(mv) = 0 then 0 when m.level >= 30 then 3 else 4 end
       where id = m.id;
    elsif m.kind = 'aggressive' then
      mv := array[pg_temp.pick(pool, h, 0)];
      if m.level >= 10 then
        x := pg_temp.pick(pool, h, 1);
        if x = mv[1] then x := pool[1 + (array_position(pool, x) % cardinality(pool))]; end if;
        mv := mv || x;
      end if;
      if m.level >= 20 then tr := array[pg_temp.pick(tpool, h, 2)]; end if;
      update public.monsters set moves = mv, traits = tr, phase2 = null, move_every = 3 where id = m.id;
    else
      -- A boss.
      x := pg_temp.pick(pool, h, 0);
      extra := pool[1 + (array_position(pool, x) % cardinality(pool))];
      mv := array['heavy', x, extra];
      if m.level >= 10 then tr := array['unbreakable']; end if;
      tr := tr || pg_temp.pick(tpool, h, 1);
      if m.level >= 25 then tr := tr || tpool[1 + (array_position(tpool, pg_temp.pick(tpool, h, 1)) % cardinality(tpool))]; end if;
      ctl := pg_temp.pick(case m.dmg_type
        when 'physical' then array['daze', 'counter']
        when 'fire' then array['daze', 'mana_burn']
        when 'frost' then array['daze', 'silence']
        when 'lightning' then array['daze', 'counter']
        when 'poison' then array['silence', 'counter']
        when 'shadow' then array['silence', 'mana_burn']
        else array['mana_burn', 'silence'] end, h, 3);
      p2mv := array['heavy', x, ctl, extra];
      p2tr := array['enrage'];
      if m.level >= 20 then
        p2tr := p2tr || pg_temp.pick(array(select t from unnest(array['devour', 'retribution', 'regrowth', 'tenacity', 'adaptive', 'thorns']) t where not (t = any(tr))), h, 4);
      end if;
      update public.monsters set moves = mv, traits = tr, move_every = 3,
        phase2 = jsonb_build_object(
          'hp', case when m.level < 15 then 1.15 else 1.3 end,
          'atk', case when m.level < 15 then 1.2 else 1.35 end,
          'every', 2, 'moves', to_jsonb(p2mv), 'traits', to_jsonb(p2tr),
          'text', case m.dmg_type
            when 'physical' then 'It casts its guard aside and comes at you with everything it has left.'
            when 'fire' then 'Flame pours from its wounds. The air itself begins to burn.'
            when 'frost' then 'The cold deepens. Frost closes over every wound you gave it.'
            when 'lightning' then 'The storm inside it breaks loose.'
            when 'poison' then 'Its wounds knit shut with green rot, and its bite runs black.'
            when 'shadow' then 'Its shadow peels free and stands beside it.'
            else 'The runes on its hide flare. It has stopped holding back.' end)
       where id = m.id;
    end if;
  end loop;
end $$;
