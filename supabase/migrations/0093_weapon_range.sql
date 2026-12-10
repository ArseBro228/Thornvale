-- v0.13.9: weapon range rework (Arsen's ask: different weapons reach differently, bows get a real
-- tactical role). Builds on the v0.5.8 range rules (0040) and the monster kits (0089). Re-runnable.
--
-- * Reach by weapon: fists, daggers and one-handed weapons 1; two-handed swords, mauls and warpicks 2;
--   short spears and quarterstaves 2; halberds 3; wands and staves 5; bows 7. Spells reach 6.
-- * Fights start further apart: 4 steps (bosses 5). A bow opens 2 steps further away, a wand or
--   staff 1. Ambushes still start on top of you.
-- * Bows: Long shot (+15% damage from 4 steps or more) and Point blank (-25% at 1 step or closer).
-- * Fall back covers your whole move, can be used once every 4 turns, and with a bow, wand or staff
--   looses a parting shot at 50%. A monster that has to step in does not strike that turn, so a
--   well-timed step back also dodges an announced blow.
-- * Charge: your first advance of a fight covers one extra step, and an advance never carries you
--   closer than your own reach.
-- * Brace (polearms, quarterstaves): a monster that steps closer while already inside your reach
--   takes a free strike (40%, halberds 60%).
-- * Thorned hide and Counter stance only answer blows landed from inside the monster's reach.
-- * Shields block 10% more often against blows from 2 steps or more.
-- * Bosses cover at least 2 steps a turn, and any monster still far off runs (one extra step while
--   it is more than a move and a step short of reaching you).
-- * Parties: heroes with a reach of 4+ stand in the back row. While a front-row hero or a companion
--   stands, the monster picks them far less often, they get Long shot, and thorns and counters do
--   not reach them. With nobody in front they fight at point blank.

alter table public.weapon_types
  add column if not exists far numeric not null default 0,
  add column if not exists near numeric not null default 0,
  add column if not exists brace numeric not null default 0,
  add column if not exists opening int not null default 0,
  add column if not exists parting numeric not null default 0;

update public.weapon_types w set reach = v.reach, far = v.far, near = v.near, brace = v.brace, opening = v.opening,
       parting = v.parting, blurb = v.blurb
  from (values
  ('slash1',   1, 0,    0,    0,   0, 0,   'Swords, axes and cleavers. Reliable, and they find the gaps: +3% crit. Reach 1.'),
  ('slash2',   2, 0,    0,    0,   0, 0,   'Greatswords and greataxes. Big, sweeping cuts: +5% crit, 10% slower. Reach 2: you strike a step before a short weapon can.'),
  ('pierce1',  1, 0,    0,    0,   0, 0,   'Daggers and rapiers. Quick, and they slip through armor: ignore 15% of physical resistance, +3% double strike. Reach 1.'),
  ('pierce2',  2, 0,    0,    0,   0, 0,   'Warpicks and estocs. Punch through plate: ignore 30% of physical resistance, 10% slower. Reach 2.'),
  ('blunt1',   1, 0,    0,    0,   0, 0,   'Maces and cudgels. A good knock: 5% chance to stun. Reach 1.'),
  ('blunt2',   2, 0,    0,    0,   0, 0,   'Mauls and warhammers. Crushing: 10% chance to stun, 15% slower. Reach 2.'),
  ('pole1',    2, 0,    0,    0.4, 0, 0,   'Short spears. Keep foes at arm''s length: +2% dodge, reach 2. Brace: a foe that steps closer inside your reach takes a free strike at 40%.'),
  ('pole2',    3, 0,    0,    0.6, 0, 0,   'Halberds and glaives. Long reach (3), +2% crit and dodge, 10% slower. Brace: a foe that steps closer inside your reach takes a free strike at 60%.'),
  ('qstaff',   2, 0,    0,    0.4, 0, 0,   'A plain fighting staff. +3% dodge, 4% stun, reach 2. Brace: a foe that steps closer inside your reach takes a free strike at 40%.'),
  ('bow',      7, 0.15, 0.25, 0,   2, 0.5, 'Held in both hands; your quiver feeds it. +2% crit, reach 7, and you open every fight 2 steps further away. Long shot: +15% damage from 4 steps or more. Point blank: 25% less at 1 step or closer. Falling back looses a parting shot at 50%. Needs arrows.'),
  ('wand',     5, 0,    0,    0,   1, 0.5, 'Strikes with arcane bolts and adds a little spell damage. Reach 5, opens fights 1 step further away, and falling back looses a parting bolt at 50%.'),
  ('staff',    5, 0,    0,    0,   1, 0.5, 'Two-handed. Arcane bolts and a big spell bonus. Reach 5, opens fights 1 step further away, and falling back looses a parting bolt at 50%.'),
  ('knuckles', 1, 0,    0,    0,   0, 0,   'Unarmed: a Monk keeps fighting bare-handed. Quick and sharp: +3% crit, +3% double strike, 5% faster. Reach 1.'),
  ('gauntlet', 1, 0,    0,    0,   0, 0,   'Unarmed: a Monk keeps fighting bare-handed. Heavy fists: 5% stun, ignore 10% of physical resistance. Reach 1.')
  ) v(id, reach, far, near, brace, opening, parting, blurb)
 where w.id = v.id;

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------
-- Spells reach 6 steps.
create or replace function public.skill_in_reach(b public.battles, p_kind text) returns boolean
language sql immutable as $$
  select case when p_kind = 'support' then true
              when p_kind = 'magic' then b.distance <= 6
              else b.distance <= public.hero_reach(b) end
$$;

-- Does this hero stand in the back row of a party? (A reach of 4 or more.)
create or replace function public.back_row(b public.battles) returns boolean language sql immutable as $$
  select coalesce((b.hero -> 'gear' ->> 'reach')::int, 1) >= 4
$$;

-- Is somebody holding the front of this party (a front-row hero, or any companion)?
create or replace function public.party_has_front(p_group bigint, p_not bigint default null) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.battles o
                  where o.group_id = p_group and o.status = 'active'
                    and ((o.id is distinct from p_not and coalesce((o.hero -> 'gear' ->> 'reach')::int, 1) < 4)
                         or jsonb_array_length(coalesce(o.pets, '[]'::jsonb)) > 0))
$$;

-- Is the hero's blow landed from inside the monster's reach? (Thorns and counters need that.)
create or replace function public.in_melee(b public.battles) returns boolean
language sql stable security definer set search_path = public as $$
  select case when b.group_id is not null then not (public.back_row(b) and public.party_has_front(b.group_id, b.id))
              else b.distance <= greatest(1, b.m_reach) end
$$;

-- Long shot and point blank.
create or replace function public.hero_range_mult(b public.battles) returns numeric
language plpgsql stable security definer set search_path = public as $$
declare far numeric := coalesce((b.hero -> 'gear' ->> 'far')::numeric, 0);
        near numeric := coalesce((b.hero -> 'gear' ->> 'near')::numeric, 0);
begin
  if far = 0 and near = 0 then return 1; end if;
  if b.group_id is not null then
    return case when public.party_has_front(b.group_id, b.id) then 1 + far else 1 - near end;
  end if;
  return case when b.distance >= 4 then 1 + far when b.distance <= 1 then 1 - near else 1 end;
end $$;
revoke execute on function public.party_has_front(bigint, bigint), public.in_melee(public.battles), public.hero_range_mult(public.battles) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- A fight's opening: distance, moves, and what the hero's weapon does at range
-- ---------------------------------------------------------------------------
create or replace function public.battle_range_init() returns trigger
language plpgsql security definer set search_path = public as $$
declare m public.monsters; agi numeric; heavy int; w record; g jsonb;
begin
  select * into m from public.monsters where id = new.monster_id;
  new.m_reach := coalesce(m.reach, 1);
  -- Bosses do not shuffle: at least 2 steps a turn.
  new.m_move := greatest(coalesce(m.move, 1), case when new.kind = 'boss' then 2 else 1 end);
  agi := coalesce((new.hero ->> 'agi')::numeric, 0);
  heavy := coalesce((new.hero -> 'gear' -> 'armor' ->> 'heavy')::int, 0);
  new.h_move := greatest(1, 1 + (agi >= 40)::int + (agi >= 120)::int - (heavy >= 4)::int);
  g := coalesce(new.hero -> 'gear', '{}'::jsonb);
  select coalesce(max(wt.far), 0) far, coalesce(max(wt.near), 0) near, coalesce(max(wt.brace), 0) brace,
         coalesce(max(wt.opening), 0) opening, coalesce(max(wt.parting), 0) parting
    into w
    from public.inventory i join public.item_templates t on t.id = i.item_id join public.weapon_types wt on wt.id = t.wtype
   where i.character_id = new.character_id and i.equip_slot in ('hand1', 'hand2') and coalesce(i.durability, 1) > 0 and wt.offensive;
  if g ->> 'grip' = 'bow_empty' then
    -- Out of arrows: the bow is a stick.
    g := g || jsonb_build_object('reach', 1, 'far', 0, 'near', 0, 'brace', 0, 'opening', 0, 'parting', 0);
  else
    g := g || jsonb_build_object('far', w.far, 'near', w.near, 'brace', w.brace, 'opening', w.opening, 'parting', w.parting);
  end if;
  if new.hero is not null then new.hero := jsonb_set(new.hero, '{gear}', g); end if;
  new.distance := case when new.group_id is not null or new.ambush then 0
                       else (case when new.kind = 'boss' then 5 else 4 end) + coalesce((g ->> 'opening')::int, 0) end;
  return new;
end $$;

-- ---------------------------------------------------------------------------
-- The monster steps in: polearms brace
-- ---------------------------------------------------------------------------
create or replace function public.battle_monster_advance(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare step int; d0 int := b.distance; br numeric := coalesce((b.hero -> 'gear' ->> 'brace')::numeric, 0);
begin
  if b.stunned then
    b.stunned := false;
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s is stunned and cannot move.', public.mthe(b)));
    return b;
  end if;
  -- Still far off, it runs: one extra step while it is more than a move and a step short of reaching you.
  step := least(b.m_move + case when b.distance - b.m_reach > b.m_move + 1 then 1 else 0 end, b.distance - b.m_reach);
  b.distance := greatest(0, b.distance - greatest(1, step));
  b.log := b.log || public.log_entry(b.turn, 'monster',
    case when b.distance <= b.m_reach then format('%s closes in. It can reach you now.', public.mthe(b))
         else format('%s %s (%s %s away).', public.mthe(b), case when step > b.m_move then 'runs at you' else 'comes closer' end, b.distance, case when b.distance = 1 then 'step' else 'steps' end) end);
  -- Brace: it walked onto your point.
  if br > 0 and d0 <= public.hero_reach(b) and b.distance < d0 and public.hs_n(b, 'daze') = 0 then
    b.m_state := coalesce(b.m_state, '{}'::jsonb) - 'counter';
    b := public.battle_hit(b, br, false, 'Braced, you strike as it steps in', coalesce(b.hero -> 'gear' ->> 'atk_type', 'physical'));
  end if;
  return b;
end $$;

-- ---------------------------------------------------------------------------
-- Patches (text replacement, each applied once)
-- ---------------------------------------------------------------------------
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;  -- already patched
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- Long shot / point blank on every blow the hero lands.
select pg_temp.patch('public.battle_hit(public.battles, numeric, boolean, text, text)'::regprocedure,
$a$phase0 int;$a$, $b$phase0 int; rmul numeric := 1;$b$);
select pg_temp.patch('public.battle_hit(public.battles, numeric, boolean, text, text)'::regprocedure,
$a$  dmg := greatest(1, round(least(1e9, public.hn(b, 'atk') * mult * (0.85 + random() * 0.3) * (1 - r)$a$,
$b$  rmul := public.hero_range_mult(b);
  if rmul > 1 then note := note || ' (long shot)'; elsif rmul < 1 then note := note || ' (point blank)'; end if;
  dmg := greatest(1, round(least(1e9, public.hn(b, 'atk') * mult * rmul * (0.85 + random() * 0.3) * (1 - r)$b$);
-- Thorns and counters need you inside the monster's reach (in a party: the front row).
select pg_temp.patch('public.battle_hit(public.battles, numeric, boolean, text, text)'::regprocedure,
$a$and dtype = 'physical' and (b.group_id is not null or b.distance <= greatest(1, b.m_reach)) then$a$,
$b$and dtype = 'physical' and public.in_melee(b) then$b$);
select pg_temp.patch('public.battle_hit(public.battles, numeric, boolean, text, text)'::regprocedure,
$a$if coalesce((ms ->> 'counter')::boolean, false) and (b.group_id is not null or b.distance <= b.m_reach) then$a$,
$b$if coalesce((ms ->> 'counter')::boolean, false) and public.in_melee(b) then$b$);

-- A shield is raised in time against a blow from 2 steps or more.
select pg_temp.patch('public.battle_hurt(public.battles, numeric, text, boolean)'::regprocedure,
$a$random() < least(0.5, public.hn(b, 'block')) then$a$,
$b$random() < least(0.6, public.hn(b, 'block') + case when b.group_id is null and b.distance >= 2 then 0.10 else 0 end) then$b$);

-- Charge on the first advance; never closer than your own reach.
select pg_temp.patch('public.battle_act_core(public.battles, text)'::regprocedure,
$a$    b.distance := greatest(1, b.distance - b.h_move);
    b.swings_left := 0;
    b.log := b.log || public.log_entry(b.turn, 'hero',
      case when b.distance <= public.hero_reach(b) then format('You close in on %s.', public.mthe(b))$a$,
$b$    b.distance := greatest(public.hero_reach(b), b.distance - b.h_move
                           - case when coalesce((b.h_state ->> 'charged')::boolean, false) then 0 else 1 end);
    b.swings_left := 0;
    b.log := b.log || public.log_entry(b.turn, 'hero',
      case when b.distance <= public.hero_reach(b)
           then format(case when coalesce((b.h_state ->> 'charged')::boolean, false) then 'You close in on %s.' else 'You charge in on %s.' end, public.mthe(b))$b$);
select pg_temp.patch('public.battle_act_core(public.battles, text)'::regprocedure,
$a$                       case when b.distance - public.hero_reach(b) = 1 then 'step' else 'steps' end) end);
  elsif act = 'advance' then$a$,
$b$                       case when b.distance - public.hero_reach(b) = 1 then 'step' else 'steps' end) end);
    b.h_state := coalesce(b.h_state, '{}'::jsonb) || jsonb_build_object('charged', true);
  elsif act = 'advance' then$b$);

-- Fall back: your whole move, once every 4 turns, with a parting shot from a ranged weapon.
select pg_temp.patch('public.battle_act_core(public.battles, text)'::regprocedure,
$a$    b.distance := least(8, b.distance + 1);
    b.swings_left := 0;
    b.log := b.log || public.log_entry(b.turn, 'hero', format('You fall back (%s %s apart).', b.distance,
                                       case when b.distance = 1 then 'step' else 'steps' end));$a$,
$b$    if b.distance >= 8 then raise exception 'You cannot fall back any further'; end if;
    if b.turn < coalesce((b.h_state ->> 'fb')::int, 0) then
      raise exception 'You gave ground a moment ago. You can fall back again in % turn%', (b.h_state ->> 'fb')::int - b.turn,
        case when (b.h_state ->> 'fb')::int - b.turn = 1 then '' else 's' end;
    end if;
    b.distance := least(8, b.distance + b.h_move);
    b.h_state := coalesce(b.h_state, '{}'::jsonb) || jsonb_build_object('fb', b.turn + 4);
    b.swings_left := 0;
    b.log := b.log || public.log_entry(b.turn, 'hero', format('You fall back (%s %s apart).', b.distance,
                                       case when b.distance = 1 then 'step' else 'steps' end));
    if coalesce((b.hero -> 'gear' ->> 'parting')::numeric, 0) > 0 and public.hs_n(b, 'daze') = 0
       and not coalesce((b.hero -> 'gear' ->> 'no_attack')::boolean, false) and b.distance <= public.hero_reach(b) then
      b := public.battle_hit(b, (b.hero -> 'gear' ->> 'parting')::numeric, false,
             case when b.hero -> 'gear' ->> 'grip' = 'bow' then 'A parting arrow strikes' else 'A parting bolt strikes' end,
             coalesce(b.hero -> 'gear' ->> 'atk_type', 'physical'));
    end if;$b$);

-- Parties: the back row is picked far less often while somebody stands in front.
select pg_temp.patch('public.party_monster_turn(public.party_fights)'::regprocedure,
$a$     order by -ln(greatest(1e-9, random())) / (1 + case when guarding then 2 else 0 end
                                               + case when hero ->> 'class' = 'warden' then 1 else 0 end)$a$,
$b$     order by -ln(greatest(1e-9, random())) / ((1 + case when guarding then 2 else 0 end
                                               + case when hero ->> 'class' = 'warden' then 1 else 0 end)
               * case when coalesce((hero -> 'gear' ->> 'reach')::int, 1) >= 4 and public.party_has_front(g.id, null) then 0.4 else 1 end)$b$);

-- ---------------------------------------------------------------------------
-- Skills that always crit were worth two and a half ordinary skills. Their damage comes down
-- (the crit is still guaranteed). Plain values, safe to run again.
-- ---------------------------------------------------------------------------
update public.skills s set mult = v.mult, exec_mult = coalesce(v.exec_mult, s.exec_mult), description = coalesce(v.description, s.description)
  from (values
  ('aimed',            0.8, null::numeric, null::text),
  ('deadeye',          0.7, null, 'Three guaranteed critical shots of 70% damage.'),
  ('twin_arrows',      0.9, null, null),
  ('piercing_shot',    1.5, null, 'A guaranteed critical hit of 150% damage.'),
  ('killshot',         1.1, 3.5,  'A critical hit of 110%, or 350% if it is below 35% HP.'),
  ('heartseeker',      2.0, 4.0,  'A critical shot of 200%, or 400% if it is below 50% HP.'),
  ('arrow_of_ages',    3.2, null, null),
  ('ambush_strike',    1.7, null, null),
  ('ascension_strike', 2.6, null, null),
  ('rising_dragon',    1.5, null, null),
  ('silent_palm',      1.6, null, null),
  ('sun_strike',       2.0, null, null),
  ('overload',         1.6, null, null),
  ('foretold_blow',    1.1, null, null),
  ('doom_foreseen',    1.8, null, null),
  ('lucky_strike',     1.6, null, 'Sometimes it just works: 160% damage, always a critical hit.'),
  ('nobodys_gambit',   2.2, null, 'All in: 220% damage, always a critical hit, and the foe misses its next attack.')
  ) v(id, mult, exec_mult, description)
 where s.id = v.id;

-- Party log: an archer's shots were told as "You loose an arrow" to everybody.
select pg_temp.patch('public.party_text(text, text)'::regprocedure,
$a$  txt := replace(txt, 'You strike', n || ' strikes');$a$,
$b$  txt := replace(txt, 'You loose an arrow', n || ' looses an arrow');
  txt := replace(txt, 'You strike', n || ' strikes');$b$);
