-- 0106 (v0.15.8): monster packs, nine new traits, two new moves and 38 new monsters.
-- Re-runnable. Arsen's ask: more monsters with their own abilities and behaviour; monsters that
-- form groups and come to each other's aid, the way players do; all of it counted in Auto-Battle.
--
-- * Packs. A monster can belong to a pack family (monsters.pack). When you attack one, up to
--   pack_max others of its family from the same place may answer (pack_chance per fight, never
--   below level 4). They arrive over the first turns, strike from your flank at 35% strength while
--   they wait, and step up one after another when the one in front of you falls. Each helper comes
--   with 60% of its health and pays 60% of its XP and gold on top of the main reward. The turn
--   limit grows by 10 turns per helper. Auto-Battle and party fights run the same engine.
-- * Traits: pack_leader, frenzy, shell, phasing, martyr, splitter, caller, coward, hoarder.
-- * Moves: hex, steal.
-- Every number is a first guess.

alter table public.monsters add column if not exists pack text;
alter table public.monsters add column if not exists pack_max int not null default 0;
alter table public.monsters add column if not exists pack_chance numeric not null default 0;

create table if not exists public.migration_flags (id text primary key);
alter table public.migration_flags enable row level security;

insert into public.monster_traits (id, name, blurb, sort) values
  ('pack_leader', 'Pack leader', 'It always brings its pack, and while it stands the pack strikes from your flank at 60% strength instead of 35%. Kill the leader first: it is the one in front of you.', 10),
  ('frenzy',   'Frenzy',   'The more it bleeds the harder it hits: up to 50% more damage as its health runs out.', 11),
  ('shell',    'Shell',    'The first hit you land each turn does only 40% of its damage. Quick weapons and second swings get past it.', 12),
  ('phasing',  'Phasing',  'Every third turn it flickers out of the world and physical blows pass through it. Magic still lands. It is announced as the turn begins.', 13),
  ('martyr',   'Death burst', 'When it dies it bursts for 15% of your maximum health. The burst alone never kills you.', 14),
  ('splitter', 'Splitter', 'When it dies it splits into two lesser ones with 40% of its health and 60% of its strength each.', 15),
  ('caller',   'Caller',   'Below half health it calls one more monster from the same place into the fight, once.', 16),
  ('coward',   'Coward',   'Below a quarter of its health it may bolt (35% each turn) and take your reward with it. Stun it or finish it quickly. It does not run in a party fight.', 17),
  ('hoarder',  'Hoarder',  'Carries three times the gold, but slips away after turn 12. It does not run in a party fight.', 18)
on conflict (id) do update set name = excluded.name, blurb = excluded.blurb, sort = excluded.sort;

insert into public.monster_moves (id, name, blurb, warned, sort) values
  ('hex',   'Hex',      'A weaker hit that leaves you hexed: you take 20% more damage from everything for 3 turns.', false, 14),
  ('steal', 'Snatch',   'A weaker hit that takes gold from your purse unless you Defend. Win the fight and you get it back; lose or let it run and it is gone.', false, 15)
on conflict (id) do update set name = excluded.name, blurb = excluded.blurb, warned = excluded.warned, sort = excluded.sort;

-- ---------------------------------------------------------------------------
-- Pack building blocks (all on the monster state json, so solo and party fights share them)
-- ---------------------------------------------------------------------------
create or replace function public.pack_flank() returns numeric language sql immutable as $$ select 0.35::numeric $$;
create or replace function public.pack_flank_led() returns numeric language sql immutable as $$ select 0.60::numeric $$;
create or replace function public.pack_helper_hp() returns numeric language sql immutable as $$ select 0.60::numeric $$;
create or replace function public.pack_helper_pay() returns numeric language sql immutable as $$ select 0.60::numeric $$;
create or replace function public.pack_turns() returns int language sql immutable as $$ select 10 $$;

create or replace function public.m_an(p_name text) returns text language sql immutable as $$
  select case when p_name like 'The %' then p_name else 'The ' || p_name end
$$;

-- One helper as it waits in m_state.pack.
create or replace function public.m_member(m public.monsters, p_hp numeric, p_arrive int) returns jsonb
language sql stable as $$
  select jsonb_strip_nulls(jsonb_build_object(
    'id', m.id, 'name', m.name, 'level', m.level, 'hp', greatest(1, round(m.hp * p_hp))::int, 'atk', m.atk,
    'dtype', m.dmg_type, 'res', m.resist, 'kind', m.kind,
    'heavy', case when cardinality(m.moves) > 0 then null else m.heavy_every end,
    'traits', (select coalesce(jsonb_agg(t), '[]'::jsonb) from unnest(m.traits) t
                where t not in ('splitter', 'caller', 'coward', 'hoarder', 'pack_leader')),
    'moves', to_jsonb(m.moves), 'every', m.move_every, 'arrive', p_arrive))
$$;

-- What a helper adds to the reward: {xp, gold} before the hero's own bonuses.
create or replace function public.m_member_pay(p_level int, p_kind text, p_share numeric) returns jsonb
language sql immutable as $$
  select jsonb_build_object('xp', round((p_level * 12 + 6) * public.reward_mult(p_kind) * p_share, 1),
                            'gold', round((p_level * 4.5 + 2) * public.reward_mult(p_kind) * p_share, 1))
$$;

create or replace function public.m_add_member(ms jsonb, e jsonb, p_share numeric, p_front boolean default false) returns jsonb
language sql immutable as $$
  select ms || jsonb_build_object(
    'pack', case when p_front then jsonb_build_array(e) || coalesce(ms -> 'pack', '[]'::jsonb)
                 else coalesce(ms -> 'pack', '[]'::jsonb) || jsonb_build_array(e) end,
    'pack_n', coalesce((ms ->> 'pack_n')::int, 0) + 1,
    'pack_xp', coalesce((ms ->> 'pack_xp')::numeric, 0)
               + (public.m_member_pay((e ->> 'level')::int, coalesce(e ->> 'kind', 'normal'), p_share) ->> 'xp')::numeric,
    'pack_gold', coalesce((ms ->> 'pack_gold')::numeric, 0)
               + (public.m_member_pay((e ->> 'level')::int, coalesce(e ->> 'kind', 'normal'), p_share) ->> 'gold')::numeric)
$$;

-- Rolls the pack that answers when m is attacked and returns the starting state with it.
create or replace function public.m_with_pack(ms jsonb, m public.monsters) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare n int; h public.monsters; leader boolean := 'pack_leader' = any(m.traits);
begin
  ms := coalesce(ms, '{}'::jsonb);
  if m.id is null or m.pack is null or m.pack_max <= 0 or m.level < 4 or m.kind not in ('normal', 'aggressive')
     or m.phase2 is not null then return ms; end if;
  if not leader and random() >= m.pack_chance then return ms; end if;
  n := 1 + floor(random() * m.pack_max)::int;
  if leader then n := greatest(n, least(2, m.pack_max)); end if;
  if ms = '{}'::jsonb then
    ms := jsonb_build_object('phase', 1, 'phases', 1, 'traits', to_jsonb(m.traits), 'moves', to_jsonb(m.moves), 'every', m.move_every);
  end if;
  for i in 1 .. n loop
    select x.* into h from public.monsters x
     where x.zone_id = m.zone_id and x.pack = m.pack and x.kind in ('normal', 'aggressive') and x.level <= m.level + 1
       and x.phase2 is null and not (x.traits && array['pack_leader', 'hoarder'])
     order by random() limit 1;
    if h.id is null and leader then
      select x.* into h from public.monsters x
       where x.zone_id = m.zone_id and x.kind = 'normal' and x.level <= m.level and x.phase2 is null
         and not (x.traits && array['pack_leader', 'hoarder'])
       order by random() limit 1;
    end if;
    exit when h.id is null;
    ms := public.m_add_member(ms, public.m_member(h, public.pack_helper_hp(), 2 * i + floor(random() * 2)::int), public.pack_helper_pay());
  end loop;
  return ms;
end $$;

-- The helper at the head of the queue becomes the monster in front of you.
create or replace function public.m_pack_next(ms jsonb, p_name text, p_level int) returns jsonb
language sql immutable as $$
  select (ms - array['adapt', 'barrier', 'next', 'counter', 'rage', 'rising', 'stun_ok', 'shell_t', 'atk', 'p2', 'p2_turn', 'text'])
    || case when ms ? 'main' then '{}'::jsonb else jsonb_build_object('main', jsonb_build_object('name', p_name, 'level', p_level)) end
    || jsonb_build_object(
         'phase', 1,
         'traits', coalesce(ms -> 'pack' -> 0 -> 'traits', '[]'::jsonb),
         'moves', coalesce(ms -> 'pack' -> 0 -> 'moves', '[]'::jsonb),
         'every', coalesce((ms -> 'pack' -> 0 ->> 'every')::int, 0),
         'pack', (ms -> 'pack') - 0,
         'cur', (ms -> 'pack' -> 0) - array['traits', 'moves', 'every', 'arrive', 'in'])
$$;

-- A splitter leaves two lesser ones at the head of the queue.
create or replace function public.m_split(ms jsonb, p_monster text, p_name text, p_level int, p_max_hp int, p_dtype text, p_res jsonb)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare e jsonb; atk numeric := coalesce((ms -> 'cur' ->> 'atk')::numeric, (select m.atk from public.monsters m where m.id = p_monster), 1);
begin
  e := jsonb_build_object('name', 'Lesser ' || regexp_replace(p_name, '^The ', ''), 'level', p_level,
        'hp', greatest(1, round(p_max_hp * 0.40))::int, 'atk', round(atk * 0.60, 2), 'dtype', coalesce(p_dtype, 'physical'),
        'res', coalesce(p_res, '{}'::jsonb), 'kind', 'normal',
        'traits', (select coalesce(jsonb_agg(t), '[]'::jsonb) from jsonb_array_elements_text(coalesce(ms -> 'traits', '[]'::jsonb)) t
                    where t not in ('splitter', 'caller', 'coward', 'hoarder', 'pack_leader', 'martyr')),
        'moves', coalesce(ms -> 'moves', '[]'::jsonb), 'every', coalesce((ms ->> 'every')::int, 0), 'arrive', 0, 'in', true);
  ms := public.m_add_member(ms, e, 0.30, true);
  ms := public.m_add_member(ms, e, 0.30, true);
  return ms || jsonb_build_object('split', true);
end $$;

-- A caller brings one more monster of its place into the fight.
create or replace function public.m_call(ms jsonb, p_monster text, p_level int, p_turn int) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare h public.monsters;
begin
  select x.* into h from public.monsters x
   where x.zone_id = (select m.zone_id from public.monsters m where m.id = p_monster)
     and x.kind = 'normal' and x.level <= p_level + 1 and x.phase2 is null
     and not (x.traits && array['pack_leader', 'hoarder', 'caller'])
   order by random() limit 1;
  ms := ms || jsonb_build_object('called', true);
  if h.id is null then return ms; end if;
  return public.m_add_member(ms, public.m_member(h, public.pack_helper_hp(), p_turn + 1), public.pack_helper_pay())
         || jsonb_build_object('called_name', h.name);
end $$;

create or replace function public.m_pack_left(ms jsonb) returns int language sql immutable as $$
  select jsonb_array_length(coalesce(ms -> 'pack', '[]'::jsonb))
$$;

-- The monster columns of a fight follow the one in front of the hero.
create or replace function public.battle_apply_cur(b public.battles) returns public.battles
language plpgsql immutable as $$
declare cur jsonb := b.m_state -> 'cur';
begin
  if cur is null or jsonb_typeof(cur) <> 'object' then return b; end if;
  b.monster_name := cur ->> 'name';
  b.monster_level := (cur ->> 'level')::int;
  b.monster_atk := round((cur ->> 'atk')::numeric * (1 - coalesce((b.hero ->> 'weaken')::numeric, 0)), 2);
  b.m_dmg_type := coalesce(cur ->> 'dtype', 'physical');
  b.m_res := coalesce(cur -> 'res', '{}'::jsonb);
  b.monster_heavy := (cur ->> 'heavy')::int;
  return b;
end $$;

create or replace function public.battle_pack_next(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare nx jsonb := b.m_state -> 'pack' -> 0; old text := public.mthe(b);
begin
  b.m_state := public.m_pack_next(b.m_state, b.monster_name, b.monster_level);
  b.monster_max_hp := (nx ->> 'hp')::int; b.monster_hp := b.monster_max_hp;
  b.stunned := false; b.m_weak_turns := 0; b.m_weak_pct := 0; b.dot_turns := 0; b.dot_dmg := 0;
  b := public.battle_apply_cur(b);
  b.status := 'active';
  b.log := b.log || public.log_entry(b.turn, 'info', format('%s falls. %s (lv %s) %s.', old, public.m_an(nx ->> 'name'), nx ->> 'level',
    case when coalesce((nx ->> 'in')::boolean, false) then 'steps over the body and comes at you'
         else 'bursts out of cover to take its place' end));
  return b;
end $$;

-- The helpers that have arrived strike from the flank; the ones arriving this turn are announced.
create or replace function public.battle_pack_strike(b public.battles, p_idx int default null) returns public.battles
language plpgsql security definer set search_path = public as $$
declare pk jsonb := coalesce(b.m_state -> 'pack', '[]'::jsonb); n int := jsonb_array_length(coalesce(b.m_state -> 'pack', '[]'::jsonb));
        e jsonb; raw numeric; nm text;
        f numeric := case when public.ms_has(b.m_state, 'pack_leader') then public.pack_flank_led() else public.pack_flank() end;
begin
  if b.status <> 'active' or n = 0 then return b; end if;
  for i in 0 .. n - 1 loop
    continue when p_idx is not null and i <> p_idx;
    e := pk -> i;
    continue when coalesce((e ->> 'arrive')::int, 0) > b.turn;
    nm := public.m_an(e ->> 'name');
    if not coalesce((e ->> 'in')::boolean, false) then
      pk := jsonb_set(pk, array[i::text, 'in'], 'true'::jsonb);
      b.log := b.log || public.log_entry(b.turn, 'monster', format('%s (lv %s) answers the call and circles to the flank.', nm, e ->> 'level'));
      continue;
    end if;
    if random() < public.hn(b, 'dodge') then
      b.log := b.log || public.log_entry(b.turn, 'monster', format('%s lunges from the flank. You dodge.', nm));
      continue;
    end if;
    raw := (e ->> 'atk')::numeric * (1 - public.hn(b, 'weaken')) * (0.85 + random() * 0.3) * f;
    b := public.battle_hurt(b, raw, e ->> 'dtype', true);
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s flanks you for %s%s%s%s.', nm, (b.h_state ->> 'last')::int,
      public.dmg_word(coalesce(e ->> 'dtype', 'physical')),
      case when b.guarding then ' (defended, half)' else '' end,
      case when coalesce((b.h_state ->> 'soak')::int, 0) > 0 then format(', your shield absorbs %s', b.h_state ->> 'soak') else '' end));
    if b.hero_hp <= 0 then
      b.status := 'lost';
      b.log := b.log || public.log_entry(b.turn, 'info', 'You fall.');
      exit;
    end if;
  end loop;
  b.m_state := b.m_state || jsonb_build_object('pack', pk);
  return b;
end $$;

-- ---------------------------------------------------------------------------
-- Fight start: the pack is rolled with the monster's kit
-- ---------------------------------------------------------------------------
create or replace function public.battle_mkit_on_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare m public.monsters; n int;
begin
  select * into m from public.monsters where id = new.monster_id;
  new.m_state := public.m_state_new(m);
  new.h_state := '{}'::jsonb;
  -- The crushing blow is now one of the moves; the old every-Nth-turn rule would double it.
  if new.m_state <> '{}'::jsonb and cardinality(m.moves) > 0 then new.monster_heavy := null; end if;
  -- v0158 packs. A party fight rolls one pack for everyone (party_mkit_on_insert).
  if new.group_id is null then
    new.m_state := public.m_with_pack(new.m_state, m);
    n := public.m_pack_left(new.m_state);
    if n > 0 then
      new.log := coalesce(new.log, '[]'::jsonb) || public.log_entry(1, 'monster',
        format('It is not alone: %s more %s close by and will answer its call.', n, case when n = 1 then 'is' else 'are' end));
    end if;
  end if;
  return new;
end $$;

create or replace function public.party_mkit_on_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare m public.monsters; n int;
begin
  if new.m_state is null or new.m_state = '{}'::jsonb then
    select * into m from public.monsters where id = new.monster_id;
    new.m_state := public.m_state_new(m);
    if new.m_state <> '{}'::jsonb and cardinality(m.moves) > 0 then new.monster_heavy := null; end if;
    new.m_state := public.m_plan(public.m_with_pack(new.m_state, m), new.turn);
    n := public.m_pack_left(new.m_state);
    if n > 0 then
      new.log := coalesce(new.log, '[]'::jsonb) || public.log_entry(new.turn, 'monster',
        format('It is not alone: %s more %s close by and will answer its call.', n, case when n = 1 then 'is' else 'are' end));
    end if;
  end if;
  return new;
end $$;

-- ---------------------------------------------------------------------------
-- Monster down: second phase, death burst, split, next of the pack, or victory
-- ---------------------------------------------------------------------------
create or replace function public.battle_m_down(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare p2 jsonb := b.m_state -> 'p2'; burst int;
begin
  if coalesce((b.m_state ->> 'phase')::int, 1) = 1 and p2 is not null and jsonb_typeof(p2) = 'object' then
    b.monster_max_hp := least(2000000000, round(b.monster_max_hp::numeric * coalesce((p2 ->> 'hp')::numeric, 1.3)))::int;
    b.monster_hp := b.monster_max_hp;
    b.m_state := public.m_phase2(b.m_state, b.turn);
    b.stunned := false; b.m_weak_turns := 0; b.m_weak_pct := 0; b.dot_turns := 0; b.dot_dmg := 0;
    b.status := 'active';
    b.log := b.log || public.log_entry(b.turn, 'info', format('%s falls... and rises again. %s',
      public.mthe(b), coalesce(p2 ->> 'text', 'Its second strength wakes: it is faster, crueler, and every wound you gave it has closed.')));
    return b;
  end if;
  if public.ms_has(b.m_state, 'martyr') and b.hero_hp > 1 then
    burst := least(b.hero_hp - 1, greatest(1, round(b.hero_max_hp * 0.15)))::int;
    b.hero_hp := b.hero_hp - burst;
    b.dmg_taken := least(2000000000, b.dmg_taken::bigint + burst)::int;
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s bursts as it dies and tears %s HP from you.', public.mthe(b), burst));
  end if;
  if public.ms_has(b.m_state, 'splitter') and not coalesce((b.m_state ->> 'split')::boolean, false) then
    b.m_state := public.m_split(b.m_state, b.monster_id, b.monster_name, b.monster_level, b.monster_max_hp, b.m_dmg_type, b.m_res);
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s comes apart into two lesser ones!', public.mthe(b)));
  end if;
  if public.m_pack_left(b.m_state) > 0 then
    return public.battle_pack_next(b);
  end if;
  b.status := 'won';
  b.log := b.log || public.log_entry(b.turn, 'info', format('%s falls.', public.mthe(b)));
  return b;
end $$;

create or replace function public.party_m_down(g public.party_fights) returns public.party_fights
language plpgsql security definer set search_path = public as $$
declare p2 jsonb := g.m_state -> 'p2'; nx jsonb;
        nm text := case when g.kind = 'boss' or g.monster_name like 'The %' then g.monster_name else 'The ' || g.monster_name end;
begin
  if g.monster_hp > 0 then return g; end if;
  if coalesce((g.m_state ->> 'phase')::int, 1) = 1 and p2 is not null and jsonb_typeof(p2) = 'object' then
    g.monster_max_hp := least(2000000000, round(g.monster_max_hp::numeric * coalesce((p2 ->> 'hp')::numeric, 1.3)))::int;
    g.monster_hp := g.monster_max_hp;
    g.m_state := public.m_phase2(g.m_state, g.turn);
    g.stunned := false; g.m_weak_turns := 0; g.m_weak_pct := 0; g.dot_turns := 0; g.dot_dmg := 0;
    g.log := g.log || public.log_entry(g.turn, 'info', format('%s falls... and rises again. %s', nm,
      coalesce(p2 ->> 'text', 'Its second strength wakes: it is faster, crueler, and every wound you gave it has closed.')));
    return g;
  end if;
  if public.ms_has(g.m_state, 'splitter') and not coalesce((g.m_state ->> 'split')::boolean, false) then
    g.m_state := public.m_split(g.m_state, g.monster_id, g.monster_name, g.monster_level, g.monster_max_hp, g.m_dmg_type, g.m_res);
    g.log := g.log || public.log_entry(g.turn, 'monster', format('%s comes apart into two lesser ones!', nm));
  end if;
  if public.m_pack_left(g.m_state) > 0 then
    nx := g.m_state -> 'pack' -> 0;
    g.m_state := public.m_pack_next(g.m_state, g.monster_name, g.monster_level);
    g.monster_max_hp := (nx ->> 'hp')::int; g.monster_hp := g.monster_max_hp;
    g.stunned := false; g.m_weak_turns := 0; g.m_weak_pct := 0; g.dot_turns := 0; g.dot_dmg := 0;
    g.monster_name := nx ->> 'name'; g.monster_level := (nx ->> 'level')::int;
    g.m_dmg_type := coalesce(nx ->> 'dtype', 'physical'); g.m_res := coalesce(nx -> 'res', '{}'::jsonb);
    g.monster_heavy := (nx ->> 'heavy')::int;
    g.log := g.log || public.log_entry(g.turn, 'info', format('%s falls. %s (lv %s) takes its place.', nm, public.m_an(nx ->> 'name'), nx ->> 'level'));
    return g;
  end if;
  g.log := g.log || public.log_entry(g.turn, 'info', format('%s falls.', nm));
  return g;
end $$;

create or replace function public.party_pull(b public.battles, g public.party_fights) returns public.battles
language plpgsql immutable as $$
begin
  b.monster_hp := g.monster_hp; b.monster_max_hp := g.monster_max_hp; b.stunned := g.stunned;
  b.m_weak_turns := g.m_weak_turns; b.m_weak_pct := g.m_weak_pct;
  b.dot_dmg := g.dot_dmg; b.dot_turns := g.dot_turns; b.dot_type := g.dot_type;
  b.m_state := coalesce(g.m_state, '{}'::jsonb);
  return public.battle_apply_cur(b);
end $$;

create or replace function public.party_push(g public.party_fights, b public.battles) returns public.party_fights
language plpgsql immutable as $$
declare cur jsonb := b.m_state -> 'cur';
begin
  g.monster_hp := b.monster_hp; g.monster_max_hp := b.monster_max_hp; g.stunned := b.stunned;
  g.m_weak_turns := b.m_weak_turns; g.m_weak_pct := b.m_weak_pct;
  g.dot_dmg := b.dot_dmg; g.dot_turns := b.dot_turns; g.dot_type := b.dot_type;
  g.m_state := coalesce(b.m_state, '{}'::jsonb);
  if cur is not null and jsonb_typeof(cur) = 'object' then
    g.monster_name := cur ->> 'name'; g.monster_level := (cur ->> 'level')::int;
    g.m_dmg_type := coalesce(cur ->> 'dtype', 'physical'); g.m_res := coalesce(cur -> 'res', '{}'::jsonb);
    g.monster_heavy := (cur ->> 'heavy')::int;
  end if;
  return g;
end $$;

create or replace function public.battle_save(b public.battles) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.battle_save_core(b);
  update public.battles set potions = b.potions where id = b.id and potions is distinct from b.potions;
  update public.battles set hero = b.hero where id = b.id and hero is distinct from b.hero;
  -- The monster columns change only when the next of a pack steps up, and that always changes m_state.
  update public.battles set m_state = coalesce(b.m_state, '{}'::jsonb), h_state = coalesce(b.h_state, '{}'::jsonb),
         monster_name = b.monster_name, monster_level = b.monster_level, monster_atk = b.monster_atk,
         m_dmg_type = b.m_dmg_type, m_res = b.m_res, monster_heavy = b.monster_heavy
   where id = b.id and (m_state is distinct from b.m_state or h_state is distinct from b.h_state
                        or monster_name is distinct from b.monster_name);
end $$;

create or replace function public.party_fight_save(g public.party_fights) returns void
language sql security definer set search_path = public as $$
  update public.party_fights set
    monster_hp = g.monster_hp, monster_max_hp = g.monster_max_hp, stunned = g.stunned,
    m_weak_turns = g.m_weak_turns, m_weak_pct = g.m_weak_pct,
    dot_dmg = g.dot_dmg, dot_turns = g.dot_turns, dot_type = g.dot_type, turn = g.turn, status = g.status,
    turn_ends_at = g.turn_ends_at, log = g.log, ended_at = g.ended_at, m_state = coalesce(g.m_state, '{}'::jsonb),
    monster_name = g.monster_name, monster_level = g.monster_level, m_dmg_type = g.m_dmg_type, m_res = g.m_res,
    monster_heavy = g.monster_heavy
  where id = g.id
$$;

do $$
declare f text;
begin
  foreach f in array array['pack_flank()', 'pack_flank_led()', 'pack_helper_hp()', 'pack_helper_pay()', 'pack_turns()', 'm_an(text)',
    'm_member(public.monsters, numeric, int)', 'm_member_pay(int, text, numeric)', 'm_add_member(jsonb, jsonb, numeric, boolean)',
    'm_with_pack(jsonb, public.monsters)', 'm_pack_next(jsonb, text, int)', 'm_split(jsonb, text, text, int, int, text, jsonb)',
    'm_call(jsonb, text, int, int)', 'm_pack_left(jsonb)', 'battle_apply_cur(public.battles)', 'battle_pack_next(public.battles)',
    'battle_pack_strike(public.battles, int)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- Patches to the shared engine
-- ---------------------------------------------------------------------------
create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn); n int;
begin
  if position(b in src) > 0 then return; end if;          -- already patched
  n := (length(src) - length(replace(src, a, ''))) / length(a);
  if n <> 1 then raise exception 'patch: % contains the anchor % times: %', fn, n, a; end if;
  execute replace(src, a, b);
end $$;

-- Turn limit: 10 more per helper; a hoarder is gone after turn 12 (solo); phasing is announced.
select pg_temp.patch('public.battle_begin_turn(public.battles)'::regprocedure,
  'case when coalesce((b.m_state ->> ''phases'')::int, 1) > 1 then 60 else 40 end',
  'case when b.group_id is null and public.ms_has(b.m_state, ''hoarder'') then 12 /* v0158 */
                    when coalesce((b.m_state ->> ''phases'')::int, 1) > 1 then 60 else 40 end
                 + public.pack_turns() * coalesce((b.m_state ->> ''pack_n'')::int, 0)');
select pg_temp.patch('public.battle_begin_turn(public.battles)'::regprocedure,
  '-- In a party fight the shared state is planned once by the group engine.',
  'if public.ms_has(b.m_state, ''phasing'') and b.turn % 3 = 0 then
    b.log := b.log || public.log_entry(b.turn, ''monster'',
      format(''%s flickers half out of the world: physical blows will pass through it this turn.'', public.mthe(b)));
  end if;
  -- In a party fight the shared state is planned once by the group engine.');

select pg_temp.patch('public.party_monster_turn(public.party_fights)'::regprocedure,
  'then 60 else 40 end;',
  'then 60 else 40 end
                   + public.pack_turns() * coalesce((g.m_state ->> ''pack_n'')::int, 0) /* v0158 */;');
-- Party: the caller calls, and after the monster's strikes each arrived helper picks a hero.
select pg_temp.patch('public.party_monster_turn(public.party_fights)'::regprocedure,
  '  weak := g.m_weak_turns;',
  '  if public.ms_has(g.m_state, ''caller'') and not coalesce((g.m_state ->> ''called'')::boolean, false)
     and g.monster_hp * 2 < g.monster_max_hp then
    g.m_state := public.m_call(g.m_state, g.monster_id, g.monster_level, g.turn);
    g.log := g.log || public.log_entry(g.turn, ''monster'', format(''%s cries out for help.%s'', nm,
      case when g.m_state ? ''called_name'' then '' Something answers.'' else '' Nothing answers.'' end));
  end if;
  weak := g.m_weak_turns;');
select pg_temp.patch('public.party_monster_turn(public.party_fights)'::regprocedure,
  '  g.m_weak_turns := greatest(0, weak - 1);',
  '  for i in 0 .. public.m_pack_left(g.m_state) - 1 loop   -- v0158 flank
    select * into b from public.battles where group_id = g.id and status = ''active'' order by random() limit 1 for update;
    exit when b.id is null;
    b := public.party_pull(b, g);
    n0 := jsonb_array_length(b.log);
    b := public.battle_pack_strike(b, i);
    g := public.party_copy_log(g, b, n0);
    g.m_state := coalesce(b.m_state, ''{}''::jsonb);
    perform public.battle_save(b);
    if b.status = ''lost'' then perform public.battle_conclude(b); end if;
  end loop;
  g.m_weak_turns := greatest(0, weak - 1);');

-- Solo: the coward bolts, the caller calls, the pack flanks.
select pg_temp.patch('public.battle_monster_turn(public.battles)'::regprocedure,
  'if b.group_id is null and b.distance > b.m_reach then',
  'if b.group_id is null and public.ms_has(b.m_state, ''coward'') and not b.stunned and public.m_pack_left(b.m_state) = 0
     and b.monster_hp * 4 < b.monster_max_hp and random() < 0.35 then   -- v0158
    b.status := ''fled'';
    b.log := b.log || public.log_entry(b.turn, ''info'', format(''%s loses its nerve and bolts. It takes your reward with it.'', public.mthe(b)));
    return b;
  end if;
  if b.group_id is null and public.ms_has(b.m_state, ''caller'') and not coalesce((b.m_state ->> ''called'')::boolean, false)
     and b.monster_hp * 2 < b.monster_max_hp then
    b.m_state := public.m_call(b.m_state, b.monster_id, b.monster_level, b.turn);
    b.log := b.log || public.log_entry(b.turn, ''monster'', format(''%s cries out for help.%s'', public.mthe(b),
      case when b.m_state ? ''called_name'' then '' Something answers.'' else '' Nothing answers.'' end));
  end if;
  if b.group_id is null and b.distance > b.m_reach then');
select pg_temp.patch('public.battle_monster_turn(public.battles)'::regprocedure,
  'b := public.battle_monster_strike(b);',
  'b := public.battle_monster_strike(b);
    if b.status = ''active'' and b.group_id is null then b := public.battle_pack_strike(b); end if;');

-- Strike: frenzy, hex, steal.
select pg_temp.patch('public.battle_monster_strike(public.battles)'::regprocedure,
  'atk := b.monster_atk * coalesce((ms ->> ''atk'')::numeric, 1) * (1 + coalesce((ms ->> ''rage'')::numeric, 0));',
  'atk := b.monster_atk * coalesce((ms ->> ''atk'')::numeric, 1) * (1 + coalesce((ms ->> ''rage'')::numeric, 0))
         * (1 + case when public.ms_has(ms, ''frenzy'') then 0.5 * (1 - b.monster_hp::numeric / greatest(1, b.monster_max_hp)) else 0 end);');
select pg_temp.patch('public.battle_monster_strike(public.battles)'::regprocedure,
  'elsif mv = ''sunder'' then verb := ''sunders'';',
  'elsif mv = ''sunder'' then verb := ''sunders'';
    elsif mv = ''hex'' then mult := 0.8; verb := ''curses'';
    elsif mv = ''steal'' then mult := 0.7; verb := ''snatches at'';');
select pg_temp.patch('public.battle_monster_strike(public.battles)'::regprocedure,
  'elsif mv in (''silence'', ''daze'') and not g0 and random() < ten then',
  'elsif mv = ''hex'' then
          b.h_state := b.h_state || jsonb_build_object(''hex'', 4);
          b.log := b.log || public.log_entry(b.turn, ''monster'', ''You are hexed: you take 20% more damage for 3 turns.'');
        elsif mv = ''steal'' and g0 then
          b.log := b.log || public.log_entry(b.turn, ''info'', ''Behind your guard, your purse stays shut.'');
        elsif mv = ''steal'' then
          d := least(greatest(0, (select gold from public.characters where id = b.character_id) - coalesce((ms ->> ''stolen'')::bigint, 0)),
                     greatest(1, round(b.monster_level * 4 * (0.75 + random() * 0.5))))::int;
          if d > 0 then
            ms := ms || jsonb_build_object(''stolen'', coalesce((ms ->> ''stolen'')::bigint, 0) + d);
            b.log := b.log || public.log_entry(b.turn, ''monster'', format(''It snatches %s gold from your purse. Win the fight to get it back.'', d));
          end if;
        elsif mv in (''silence'', ''daze'') and not g0 and random() < ten then');

-- Hits on the monster: phasing and shell.
select pg_temp.patch('public.battle_hit(public.battles, numeric, boolean, text, text)'::regprocedure,
  '  r := public.m_res(b, dtype);',
  '  if public.ms_has(ms, ''phasing'') and dtype = ''physical'' and b.turn % 3 = 0 then   -- v0158
    b.log := b.log || public.log_entry(b.turn, ''hero'', format(''%s, but the blow passes through it.'', label));
    return b;
  end if;
  r := public.m_res(b, dtype);');
select pg_temp.patch('public.battle_hit(public.battles, numeric, boolean, text, text)'::regprocedure,
  'if public.ms_has(ms, ''unbreakable'') then',
  'if public.ms_has(ms, ''shell'') and coalesce((ms ->> ''shell_t'')::int, -1) <> b.turn then   -- v0158
    dmg := greatest(1, round(dmg * 0.4))::int;
    ms := ms || jsonb_build_object(''shell_t'', b.turn);
    note := note || '' (its shell takes the first blow of the turn)'';
  end if;
  if public.ms_has(ms, ''unbreakable'') then');

-- Hex on the hero.
select pg_temp.patch('public.battle_hurt(public.battles, numeric, text, boolean)'::regprocedure,
  'r := public.h_res(b, dt);',
  'if public.hs_n(b, ''hex'') > 0 then raw := raw * 1.2; end if;   -- v0158
  r := public.h_res(b, dt);');
select pg_temp.patch('public.battle_h_tick(public.battles)'::regprocedure,
  'array[''sunder'', ''enfeeble'', ''silence'', ''daze'']',
  'array[''sunder'', ''enfeeble'', ''silence'', ''daze'', ''hex'']');

-- Rewards: the fight is recorded under the monster you attacked; helpers pay on top; a hoarder
-- carries triple gold; stolen gold is lost unless you win.
select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
  '  select * into c from public.characters where id = b.character_id;',
  '  if b.m_state ? ''main'' then   -- v0158: the pack fight is the fight with the one you attacked
    b.monster_name := b.m_state -> ''main'' ->> ''name''; b.monster_level := (b.m_state -> ''main'' ->> ''level'')::int;
  end if;
  if b.status <> ''won'' and coalesce((b.m_state ->> ''stolen'')::bigint, 0) > 0 then
    update public.characters set gold = greatest(0, gold - (b.m_state ->> ''stolen'')::bigint) where id = b.character_id;
    perform public.write_log(b.character_id, ''loss'', format(''The thief got away with %s of your gold.'', b.m_state ->> ''stolen''));
  end if;
  select * into c from public.characters where id = b.character_id;');
select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
  'round((b.monster_level * 12 + 6) * mult * (1 + public.hn(b, ''xp_pct''))',
  'round(((b.monster_level * 12 + 6) * mult + coalesce((b.m_state ->> ''pack_xp'')::numeric, 0)) * (1 + public.hn(b, ''xp_pct''))');
select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
  'round((b.monster_level * 3 + floor(random() * (b.monster_level * 3 + 4))) * mult',
  'round(((b.monster_level * 3 + floor(random() * (b.monster_level * 3 + 4))) * mult
                     * case when exists (select 1 from public.monsters hm where hm.id = b.monster_id and ''hoarder'' = any(hm.traits)) then 3 else 1 end
                     + coalesce((b.m_state ->> ''pack_gold'')::numeric, 0))');

-- ---------------------------------------------------------------------------
-- Data (once): pack families and new traits for the monsters already in the world
-- ---------------------------------------------------------------------------
do $$
begin
  if exists (select 1 from public.migration_flags where id = 'v0158_packs') then return; end if;

  update public.monsters set pack = fam, pack_max = pm, pack_chance = pc
    from (select id mid,
            case when name ~* '(wolf|hound|jackal|hyena|dog|fox|warg|lynx|cat\M|panther|stalker)' then 'canine'
                 when name ~* '(rat|beetle|spider|bat\M|crab|ant\M|scarab|leech|mite|wasp|locust|worm|crawler|roach|tick|hornet|centipede|skitter)' then 'vermin'
                 when name ~* '(bandit|cutpurse|raider|brigand|poacher|smuggler|pirate|cultist|thug|marauder|reaver|deserter|outlaw|robber|corsair|acolyte|zealot|mercenar|nomad)' then 'outlaw'
                 when name ~* '(skeleton|zombie|ghoul|bones|revenant|risen|husk|wight|corpse|drowned|dead)' then 'undead'
                 when name ~* '(crow|gull|harpy|vulture|raven|hawk|imp\M|sprite|goblin|kobold|gnoll|pixie|gremlin|drake|whelp)' then 'flock' end fam
          from public.monsters where kind in ('normal', 'aggressive') and phase2 is null) f,
         lateral (select case f.fam when 'vermin' then 3 else 2 end pm,
                         case f.fam when 'canine' then 0.40 when 'outlaw' then 0.40 else 0.35 end pc) v
   where id = f.mid and f.fam is not null;

  -- One new trait for the plain monsters whose name asks for it (those without any trait yet).
  update public.monsters m set traits = array[t.trait]
    from (select id mid,
            case when name ~* '(slime|ooze|jelly|swarm|blob)' then 'splitter'
                 when name ~* '(shade|wisp|ghost|wraith|spirit|phantom|spect|haunt|apparition)' then 'phasing'
                 when name ~* '(beetle|crab|tortoise|turtle|snail|golem|shell|carapace|scarab|armadillo)' then 'shell'
                 when name ~* '(puff|spore|ember|cinder|bloat|spark)' then 'martyr'
                 when name ~* '(howler|scout|shaman|caller|herald|sentry|lookout|drummer)' then 'caller'
                 when name ~* '(alpha|chief|captain|matriarch|leader|sergeant|elder)' then 'pack_leader'
                 when name ~* '(cutpurse|thief|sprite|imp\M|goblin|poacher|scaveng|pilfer|sneak)' then 'coward'
                 when name ~* '(boar|bear|berserk|rage|shark|badger|wolverine|bull|ram\M)' then 'frenzy' end trait
          from public.monsters where kind in ('normal', 'aggressive') and cardinality(traits) = 0) t
   where m.id = t.mid and t.trait is not null;

  -- A leader without a family of its own gathers whoever lives beside it.
  update public.monsters set pack = coalesce(pack, 'band'), pack_max = greatest(pack_max, 2), pack_chance = 1
   where 'pack_leader' = any(traits) and kind in ('normal', 'aggressive');

  insert into public.migration_flags (id) values ('v0158_packs');
end $$;

-- ---------------------------------------------------------------------------
-- 38 new monsters: one for every hunting ground of the 17 great lands
-- Level and strength follow the ordinary monsters already living in that place.
-- ---------------------------------------------------------------------------
insert into public.monsters (id, zone_id, name, level, hp, atk, kind, flavor, dmg_type, resist, traits, moves, move_every, pack, pack_max, pack_chance)
select n.id, n.zone, n.name, lv.level,
       greatest(20, round(z.hp * lv.level / z.lvl * n.hpm))::int, greatest(4, round(z.atk * lv.level / z.lvl * n.atkm))::int,
       n.kind, n.flavor, n.dmg, n.res::jsonb, n.traits::text[], n.moves::text[], n.every, n.pack, n.pmax, n.pchance
from (values
  ('thieving_magpie',     'mossy_hollow',   'Thieving Magpie',      'normal', 0, 0.80, 0.80, 'physical', '{}', '{coward}', '{steal}', 3, null, 0, 0,
     'Everything that shines in the Hollow ends up in its nest. Your purse shines.'),
  ('hollow_howler',       'whisperwood',    'Hollow Howler',        'normal', 0, 0.95, 0.95, 'physical', '{}', '{caller}', '{bleed}', 4, 'canine', 2, 0.40,
     'It never hunts alone for long. One long note and the wood starts to move.'),
  ('toll_gang_bruiser',   'old_mill_road',  'Toll Gang Bruiser',    'normal', 1, 1.15, 1.00, 'physical', '{}', '{pack_leader}', '{daze}', 4, 'outlaw', 2, 1,
     'Collects the toll for a bridge that fell down years ago. His friends are in the hedge.'),
  ('quarry_slime',        'sunken_quarry',  'Quarry Slime',         'normal', 0, 1.10, 0.85, 'poison', '{"poison": 0.5, "fire": -0.25}', '{splitter}', '{poison}', 3, null, 0, 0,
     'Cut it in half and you have two problems.'),
  ('gloom_stalker',       'gloomwood_edge', 'Gloom Stalker',        'normal', 1, 0.90, 1.10, 'shadow', '{"shadow": 0.4, "arcane": -0.25}', '{phasing}', '{hex}', 4, null, 0, 0,
     'Half of it is always somewhere else. Wait for the half that is here.'),
  ('spore_mother',        'spore_hollows',  'Spore Mother',         'normal', 1, 1.20, 0.85, 'poison', '{"poison": 0.6, "fire": -0.25}', '{martyr,caller}', '{poison,mend}', 3, null, 0, 0,
     'She swells as she weakens. Stand well back when she goes.'),
  ('fen_snapper',         'weeping_fen',    'Fen Snapper',          'normal', 0, 1.25, 0.95, 'physical', '{"frost": 0.3}', '{shell}', '{heavy}', 4, null, 0, 0,
     'A boulder with a beak. The first blow always lands on the boulder.'),
  ('drowned_bellringer',  'drowned_chapel', 'Drowned Bellringer',   'normal', 1, 1.05, 1.00, 'shadow', '{"shadow": 0.4, "lightning": -0.25}', '{pack_leader}', '{silence,hex}', 4, 'undead', 2, 1,
     'He still rings for service. The congregation still comes.'),
  ('pearl_hoarder_crab',  'wreckers_strand','Pearl Hoarder Crab',   'normal', 0, 1.30, 0.70, 'physical', '{"frost": 0.3, "lightning": -0.25}', '{hoarder,shell}', '{}', 0, null, 0, 0,
     'Its shell is crusted with a hundred wrecks'' worth of coin. It knows when to leave.'),
  ('reef_caller',         'siren_rocks',    'Reef Caller',          'normal', 1, 0.95, 1.05, 'lightning', '{"lightning": 0.4}', '{caller}', '{enfeeble,flurry}', 4, null, 0, 0,
     'Its song carries a long way under water. Things come to listen.'),
  ('briar_packmother',    'thornspire',     'Briar Packmother',     'aggressive', 1, 1.10, 1.00, 'physical', '{}', '{pack_leader}', '{bleed,heavy}', 3, 'canine', 2, 1,
     'Every wolf on the Heights is hers by blood or by fear.'),
  ('thornheart_martyr',   'heart_of_briars','Thornheart Martyr',    'normal', 0, 1.00, 0.95, 'poison', '{"poison": 0.5, "fire": -0.25}', '{martyr,thorns}', '{poison}', 4, null, 0, 0,
     'Grown around a seed pod the size of a barrel. The pod is the point.'),
  ('slag_tortoise',       'cinder_slopes',  'Slag Tortoise',        'normal', 0, 1.35, 0.85, 'fire', '{"fire": 0.6, "frost": -0.25}', '{shell}', '{burn,heavy}', 4, null, 0, 0,
     'Wears a cooled lava flow on its back and is in no hurry at all.'),
  ('cinder_swarm',        'molten_heart',   'Cinder Swarm',         'normal', 1, 0.90, 1.00, 'fire', '{"fire": 0.6, "frost": -0.25}', '{splitter}', '{flurry,burn}', 3, null, 0, 0,
     'A thousand sparks with one bad temper. Scatter it and it has two.'),
  ('dune_raider_chief',   'dune_sea',       'Dune Raider Chief',    'aggressive', 1, 1.05, 1.00, 'physical', '{}', '{pack_leader}', '{daze,steal}', 3, 'outlaw', 2, 1,
     'Rides ahead of his band so that he gets first pick.'),
  ('mirror_shade',        'buried_temple',  'Mirror Shade',         'normal', 1, 0.90, 1.10, 'arcane', '{"arcane": 0.4, "shadow": -0.25}', '{phasing}', '{mana_burn,hex}', 4, null, 0, 0,
     'It is your reflection one third of the time. The rest of the time it is hungry.'),
  ('ash_jackal_matriarch','ashen_steppe',   'Ash Jackal Matriarch', 'aggressive', 1, 1.05, 1.00, 'fire', '{"fire": 0.4}', '{pack_leader,frenzy}', '{bleed}', 3, 'canine', 2, 1,
     'Grey as the steppe and twice as patient, until she is hurt.'),
  ('crownless_squire',    'hollowcrown',    'Crownless Squire',     'normal', 0, 1.05, 1.00, 'shadow', '{"shadow": 0.4}', '{caller}', '{sunder,heavy}', 4, 'undead', 2, 0.35,
     'Still calling for a knight who has been dead as long as he has.'),
  ('glasswater_mimic',    'glasswater',     'Glasswater Mimic',     'normal', 1, 1.10, 0.90, 'arcane', '{"arcane": 0.4}', '{hoarder,evasive}', '{steal}', 3, null, 0, 0,
     'A chest that was never a chest. It has swallowed a good deal of gold and would like yours.'),
  ('rime_howler',         'frostmere_shelf','Rime Howler',          'normal', 0, 0.95, 1.00, 'frost', '{"frost": 0.5, "fire": -0.25}', '{caller}', '{enfeeble,bleed}', 4, 'canine', 2, 0.40,
     'Its howl freezes in the air and still carries for miles.'),
  ('tomb_frostbound',     'glacier_tombs',  'Tomb Frostbound',      'normal', 1, 1.25, 0.95, 'frost', '{"frost": 0.5, "fire": -0.25}', '{shell}', '{heavy,hex}', 4, 'undead', 2, 0.35,
     'Buried in ice armour that was never taken off. Chip it first.'),
  ('echo_ooze',           'echo_caves',     'Echo Ooze',            'normal', 0, 1.10, 0.90, 'arcane', '{"arcane": 0.4, "lightning": -0.25}', '{splitter}', '{silence}', 4, null, 0, 0,
     'It repeats what it hears. It also repeats itself.'),
  ('forge_scavenger',     'underforge',     'Forge Scavenger',      'normal', 1, 0.85, 1.15, 'fire', '{"fire": 0.4}', '{coward}', '{steal,burn}', 3, null, 0, 0,
     'Lives on what the old smiths left behind, and on what you bring down with you.'),
  ('wither_husk',         'witherdeep',     'Wither Husk',          'normal', 0, 1.00, 1.00, 'poison', '{"poison": 0.6}', '{martyr}', '{poison,hex}', 3, 'undead', 2, 0.35,
     'A dry shell full of grey dust. Break it gently, if you can.'),
  ('gallows_crowmother',  'gallows_peak',   'Gallows Crowmother',   'aggressive', 1, 1.00, 1.00, 'shadow', '{"shadow": 0.4}', '{pack_leader}', '{flurry,bleed}', 3, 'flock', 2, 1,
     'The whole black cloud over the Peak turns when she turns.'),
  ('throne_guard_captain','briar_throne',   'Throne Guard Captain', 'aggressive', 1, 1.15, 1.00, 'physical', '{}', '{pack_leader,tenacity}', '{counter,heavy}', 3, 'outlaw', 2, 1,
     'Holds the stair for a throne nobody sits on, with whoever still follows him.'),
  ('storm_ram',           'thunder_steps',  'Storm Ram',            'normal', 0, 1.10, 1.00, 'lightning', '{"lightning": 0.5}', '{frenzy}', '{daze,heavy}', 4, null, 0, 0,
     'The angrier it gets, the more the sky agrees with it.'),
  ('skyfracture_wisp',    'eye_of_storm',   'Skyfracture Wisp',     'normal', 1, 0.85, 1.10, 'lightning', '{"lightning": 0.6, "arcane": -0.25}', '{phasing,martyr}', '{mana_burn}', 4, null, 0, 0,
     'A crack in the air with a spark caught in it. It goes out loudly.'),
  ('blight_bloat',        'sporefens',      'Blight Bloat',         'normal', 0, 1.20, 0.85, 'poison', '{"poison": 0.6, "fire": -0.25}', '{martyr,splitter}', '{poison}', 3, null, 0, 0,
     'It bursts, and what is left of it bursts again.'),
  ('hive_herald',         'weeping_hive',   'Hive Herald',          'aggressive', 1, 1.00, 1.00, 'poison', '{"poison": 0.5}', '{pack_leader}', '{flurry,hex}', 3, 'vermin', 3, 1,
     'It does not sting. It points, and the hive stings.'),
  ('shardback_crawler',   'shard_fields',   'Shardback Crawler',    'normal', 0, 1.20, 0.95, 'physical', '{"arcane": 0.4}', '{shell,thorns}', '{sunder}', 4, 'vermin', 3, 0.35,
     'A walking geode. Hitting it hurts both of you.'),
  ('resonant_shade',      'singing_spires', 'Resonant Shade',       'normal', 1, 0.90, 1.10, 'arcane', '{"arcane": 0.5, "shadow": -0.25}', '{phasing}', '{silence,mana_burn}', 4, null, 0, 0,
     'It is only here when the spires hit the right note.'),
  ('glass_jackal',        'shattered_dunes','Glass Jackal',         'normal', 0, 0.90, 1.05, 'physical', '{"fire": 0.3}', '{frenzy,evasive}', '{bleed}', 4, 'canine', 2, 0.40,
     'Hard to see against the dunes, and harder to see when it is bleeding and furious.'),
  ('gilded_scarab',       'pharaohs_necropolis','Gilded Scarab',    'normal', 1, 1.30, 0.75, 'physical', '{"arcane": 0.3}', '{hoarder,shell}', '{sunder}', 4, null, 0, 0,
     'Rolled its ball out of a king''s treasury. It will roll it away again.'),
  ('glacier_wyrmling',    'wyrmglacier',    'Glacier Wyrmling',     'normal', 0, 1.10, 1.00, 'frost', '{"frost": 0.6, "fire": -0.25}', '{frenzy}', '{heavy,enfeeble}', 4, null, 0, 0,
     'Young, cornered and colder than the ice it hatched in.'),
  ('crownfrost_sentinel', 'crown_of_ice',   'Crownfrost Sentinel',  'aggressive', 1, 1.25, 0.95, 'frost', '{"frost": 0.6, "fire": -0.25}', '{shell,tenacity}', '{counter,hex}', 3, null, 0, 0,
     'Stands where it was told to stand, a very long time ago.'),
  ('stair_imp_ringleader','burning_stair',  'Stair Imp Ringleader', 'normal', 1, 0.95, 1.00, 'fire', '{"fire": 0.5, "frost": -0.25}', '{pack_leader,caller}', '{burn,steal}', 3, 'flock', 2, 1,
     'The only imp on the Stair with a plan. The plan is the other imps.'),
  ('hoard_wyrmling',      'wyrms_forge',    'Hoard Wyrmling',       'aggressive', 1, 1.15, 1.05, 'fire', '{"fire": 0.6, "frost": -0.25}', '{hoarder,frenzy}', '{burn,heavy}', 3, null, 0, 0,
     'Sleeps on its first pile of gold and will carry it off in its jaws before it lets you have it.')
) as n(id, zone, name, kind, lvl_off, hpm, atkm, dmg, res, traits, moves, every, pack, pmax, pchance, flavor)
join lateral (select avg(m.hp)::numeric hp, avg(m.atk)::numeric atk, avg(m.level)::numeric lvl
                from public.monsters m where m.zone_id = n.zone and m.kind = 'normal' and m.id <> n.id
                 and m.id not in ('thieving_magpie','hollow_howler','toll_gang_bruiser','quarry_slime','gloom_stalker','spore_mother','fen_snapper','drowned_bellringer','pearl_hoarder_crab','reef_caller','briar_packmother','thornheart_martyr','slag_tortoise','cinder_swarm','dune_raider_chief','mirror_shade','ash_jackal_matriarch','crownless_squire','glasswater_mimic','rime_howler','tomb_frostbound','echo_ooze','forge_scavenger','wither_husk','gallows_crowmother','throne_guard_captain','storm_ram','skyfracture_wisp','blight_bloat','hive_herald','shardback_crawler','resonant_shade','glass_jackal','gilded_scarab','glacier_wyrmling','crownfrost_sentinel','stair_imp_ringleader','hoard_wyrmling')) z on z.lvl is not null
cross join lateral (select greatest(1, round(z.lvl)::int + n.lvl_off) as level) lv
on conflict (id) do update set name = excluded.name, flavor = excluded.flavor, dmg_type = excluded.dmg_type, resist = excluded.resist,
  traits = excluded.traits, moves = excluded.moves, move_every = excluded.move_every,
  pack = excluded.pack, pack_max = excluded.pack_max, pack_chance = excluded.pack_chance, kind = excluded.kind,
  level = excluded.level, hp = excluded.hp, atk = excluded.atk;
