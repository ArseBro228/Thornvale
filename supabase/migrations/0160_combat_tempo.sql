-- v0.22.5: longer, tactical fights (combat rebalance, part 1 of 2: health bars, class band, tempo).
--
-- Before this, half the classes won a normal fight in 2-5 turns: both sides hit for a big share of the
-- other's health, every fight started with a full mana bar, stuns could be chained and damage per class
-- differed about 5x. Tuned with scripts/sim.mjs (npm run sim) over all 16 subclasses, levels 10-70.
--
-- 1. combat_tune: one row per global dial (read with public.ct(key)); class_balance: damage and health
--    factor per class. Both are plain data, so the numbers can be retuned without new functions.
-- 2. Bigger health bars: monsters x2 health (bosses and guards x1.4), normal monsters hit 25% harder
--    (bosses and guards 10%); heroes x1.4 health. Turn limits 40/60 -> 80/120, hoarders 12 -> 20 turns.
-- 3. Class band: attack and spell attack are multiplied by class_balance.dmg, health by class_balance.hp.
--    Simulator before the band (normal fight, turns): arcanist 6, ranger 8, monk 11, necromancer 10,
--    bard 13, priest 14, warden 18, druid 22. After: every class 7-12 on average.
-- 4. Tempo: a fight starts with at most 40% of your mana ready; the rest of what you carried flows in
--    10% of your bar a turn and is back in your pool after the fight. Taking a blow gives 4% of your bar.
--    Damage skills with a cooldown of 6 or more start the fight half cooled down.
-- 5. Stun fatigue: a monster that was stunned shrugs off stuns for the next 3 turns (Tenacity: 5).
-- 6. Piercing blow: a new announced monster move in every monster's kit. It hits for 150%, ignores half
--    of your resistance and cannot be blocked. Defend halves it.
-- Re-runnable: the one-time changes run once (flag v0225_bars); the patches skip themselves when applied.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------------------------------ dials
create table if not exists public.combat_tune (
  key text primary key,
  val numeric not null,
  note text not null default ''
);
alter table public.combat_tune enable row level security;
drop policy if exists "content is public" on public.combat_tune;
create policy "content is public" on public.combat_tune for select using (true);

insert into public.combat_tune (key, val, note) values
  ('hero_hp', 1.4, 'Hero maximum health multiplier (all classes, on top of class_balance.hp)'),
  ('turn_limit', 80, 'Turns before a monster slinks away'),
  ('turn_limit_p2', 120, 'Turns before a two-bar boss slinks away'),
  ('hoarder_turns', 20, 'Turns before a Hoarder slips away'),
  ('tempo_start', 0.40, 'Share of the mana bar ready when a fight starts'),
  ('tempo_flow', 0.10, 'Share of the mana bar that flows in from your reserve each turn'),
  ('mana_on_hurt', 0.04, 'Share of the mana bar gained when a blow lands on you'),
  ('open_cd', 0.5, 'Share of their cooldown that damage skills start a fight with'),
  ('open_cd_min', 6, 'Only skills with at least this cooldown start the fight cooling'),
  ('stun_guard', 3, 'Turns a monster shrugs off stuns after one (Tenacity adds 2)'),
  ('pierce_mult', 1.5, 'Piercing blow strength'),
  ('pierce_res', 0.5, 'Share of your resistance a Piercing blow ignores')
on conflict (key) do nothing;

create or replace function public.ct(k text) returns numeric language sql stable set search_path = public as $$
  select coalesce((select val from public.combat_tune where key = k), 1)
$$;

create table if not exists public.class_balance (
  class text primary key,
  dmg numeric not null default 1,
  hp numeric not null default 1
);
alter table public.class_balance enable row level security;
drop policy if exists "content is public" on public.class_balance;
create policy "content is public" on public.class_balance for select using (true);

insert into public.class_balance (class, dmg, hp) values
  ('warden', 1.95, 0.90), ('arcanist', 0.80, 1.45), ('ranger', 1.03, 1.30), ('priest', 1.60, 1.00),
  ('monk', 1.35, 1.00), ('necromancer', 1.30, 1.00), ('druid', 2.80, 0.85), ('bard', 1.70, 1.15)
on conflict (class) do nothing;

create or replace function public.class_dmg(cls text) returns numeric language sql stable set search_path = public as $$
  select coalesce((select dmg from public.class_balance where class = cls), 1)
$$;
create or replace function public.class_hp(cls text) returns numeric language sql stable set search_path = public as $$
  select coalesce((select hp from public.class_balance where class = cls), 1) * public.ct('hero_hp')
$$;

-- ------------------------------------------------------------------------------- stat sheet
select pg_temp.patch('public.char_stats_calc(uuid)'::regprocedure,
  $a$atk    := greatest(0, least(1000000000, round(n_atk  * (1 + public.perk_bonus(cid, 'atk_pct') + style) * (1 + f_dmg))));$a$,
  $b$atk    := greatest(0, least(1000000000, round(n_atk  * (1 + public.perk_bonus(cid, 'atk_pct') + style) * (1 + f_dmg) * public.class_dmg(c.class))));   /* v0225 band */$b$);
select pg_temp.patch('public.char_stats_calc(uuid)'::regprocedure,
  $a$matk   := greatest(0, least(1000000000, round(n_matk * (1 + public.perk_bonus(cid, 'atk_pct')) * (1 + f_dmg))));$a$,
  $b$matk   := greatest(0, least(1000000000, round(n_matk * (1 + public.perk_bonus(cid, 'atk_pct')) * (1 + f_dmg) * public.class_dmg(c.class))));$b$);
select pg_temp.patch('public.char_stats_calc(uuid)'::regprocedure,
  $a$+ coalesce((fx ->> 'hp_pct')::numeric, 0)))));$a$,
  $b$+ coalesce((fx ->> 'hp_pct')::numeric, 0)) * public.class_hp(c.class))));   /* v0225 bars */$b$);

-- ------------------------------------------------------------------------------- monsters
do $$
begin
  if exists (select 1 from public.migration_flags where id = 'v0225_bars') then return; end if;
  update public.monsters
     set hp = greatest(1, least(2000000000, round(hp * case when kind in ('boss', 'guard') then 1.4 else 2.0 end)))::int,
         atk = greatest(1, round(atk * case when kind in ('boss', 'guard') then 1.1
                                          -- +25%, easing to +10% by level 70 where monsters already hit hardest
                                          else 1.25 - 0.15 * greatest(0, least(1, (level - 50) / 20.0)) end))::int;
  -- Levels 23-39 were easier than the rest of the road (shop gear tier 6-7 runs ahead there): up to +35%.
  update public.monsters
     set hp = greatest(1, round(hp * (1 + 0.35 * greatest(0, 1 - abs(level - 31) / 8.0))))::int
   where kind in ('normal', 'aggressive') and level between 23 and 39;
  -- Piercing blow joins every kit that has moves.
  update public.monsters set moves = moves || array['pierce']
   where cardinality(moves) > 0 and not ('pierce' = any(moves));
  update public.monsters set phase2 = jsonb_set(phase2, '{moves}', (phase2 -> 'moves') || '["pierce"]'::jsonb)
   where phase2 ? 'moves' and jsonb_typeof(phase2 -> 'moves') = 'array' and not (phase2 -> 'moves') ? 'pierce';
  insert into public.migration_flags (id) values ('v0225_bars');
end $$;

insert into public.monster_moves (id, name, blurb, warned, sort)
select 'pierce', 'Piercing blow', 'Announced as the turn begins. Hits for 150%, ignores half of your resistance and cannot be blocked. Defend halves it.', true,
       coalesce((select max(sort) from public.monster_moves), 0) + 1
where not exists (select 1 from public.monster_moves where id = 'pierce');

-- ------------------------------------------------------------------------------- turn limits
select pg_temp.patch('public.battle_begin_turn(battles)'::regprocedure,
  $a$then 12 /* v0158 */
                    when coalesce((b.m_state ->> 'phases')::int, 1) > 1 then 60 else 40 end$a$,
  $b$then public.ct('hoarder_turns')::int /* v0225 */
                    when coalesce((b.m_state ->> 'phases')::int, 1) > 1 then public.ct('turn_limit_p2')::int else public.ct('turn_limit')::int end$b$);
select pg_temp.patch('public.party_monster_turn(party_fights)'::regprocedure,
  $a$lim int := case when coalesce((g.m_state ->> 'phases')::int, 1) > 1 then 60 else 40 end$a$,
  $b$lim int := case when coalesce((g.m_state ->> 'phases')::int, 1) > 1 then public.ct('turn_limit_p2')::int else public.ct('turn_limit')::int end$b$);

-- ------------------------------------------------------------------------------- tempo
-- Mana ready at the start and the reserve that flows in. Runs after every other insert trigger.
create or replace function public.battle_tempo_on_insert() returns trigger language plpgsql security definer set search_path = public as $$
declare ready int; cds jsonb := coalesce(new.skill_cds, '{}'::jsonb); s record;
begin
  ready := least(coalesce(new.mana, 0), round(coalesce(new.max_mana, 0) * public.ct('tempo_start'))::int);
  new.h_state := coalesce(new.h_state, '{}'::jsonb) || jsonb_build_object('reserve', greatest(0, coalesce(new.mana, 0) - ready));
  new.mana := ready;
  for s in select k.id, k.cooldown from public.battle_skills(new) k
            where k.mult > 0 and k.cooldown >= public.ct('open_cd_min') loop
    cds := cds || jsonb_build_object(s.id, greatest(coalesce((cds ->> s.id)::int, 0), ceil(s.cooldown * public.ct('open_cd'))::int));
  end loop;
  new.skill_cds := cds;
  return new;
end $$;
drop trigger if exists battle_zzz_tempo_on_insert on public.battles;
create trigger battle_zzz_tempo_on_insert before insert on public.battles
  for each row execute function public.battle_tempo_on_insert();

-- The reserve flows in each turn, after the normal regeneration.
select pg_temp.patch('public.battle_begin_turn(battles)'::regprocedure,
  $a$    b.mana := least(b.max_mana, b.mana + greatest(1, round(b.max_mana * coalesce((b.hero ->> 'mregen')::numeric, 0.05)))::int);$a$,
  $b$    b.mana := least(b.max_mana, b.mana + greatest(1, round(b.max_mana * coalesce((b.hero ->> 'mregen')::numeric, 0.05)))::int);
    if coalesce((b.h_state ->> 'reserve')::int, 0) > 0 then   /* v0225 tempo */
      b := public.battle_reserve_flow(b, round(b.max_mana * public.ct('tempo_flow'))::int);
    end if;$b$);

create or replace function public.battle_reserve_flow(b battles, amt int) returns battles language plpgsql stable as $$
declare res int := coalesce((b.h_state ->> 'reserve')::int, 0); moved int;
begin
  moved := greatest(0, least(res, amt, b.max_mana - b.mana));
  b.mana := b.mana + moved;
  -- What does not fit stays in the reserve.
  b.h_state := coalesce(b.h_state, '{}'::jsonb) || jsonb_build_object('reserve', res - moved);
  return b;
end $$;

-- After the fight the reserve is back in your pool.
select pg_temp.patch('public.battle_mana_on_end()'::regprocedure,
  $a$set mana = greatest(0, coalesce(new.mana, 0)),$a$,
  $b$set mana = greatest(0, least(coalesce(new.max_mana, 0), coalesce(new.mana, 0) + coalesce((new.h_state ->> 'reserve')::int, 0))),   /* v0225 */$b$);

-- A blow that lands gives a little mana; a Piercing blow ignores part of your resistance and any block.
select pg_temp.patch('public.battle_hurt_v0170(battles,numeric,text,boolean)'::regprocedure,
  $a$  r := public.h_res(b, dt);$a$,
  $b$  r := public.h_res(b, dt);
  if coalesce((b.h_state ->> 'pierce')::boolean, false) and r > 0 then r := r * (1 - public.ct('pierce_res')); end if;   /* v0225 */$b$);
select pg_temp.patch('public.battle_hurt_v0170(battles,numeric,text,boolean)'::regprocedure,
  $a$    if public.hn(b, 'block') > 0 and random()$a$,
  $b$    if public.hn(b, 'block') > 0 and not coalesce((b.h_state ->> 'pierce')::boolean, false) and random()$b$);
select pg_temp.patch('public.battle_hurt_v0170(battles,numeric,text,boolean)'::regprocedure,
  $a$  b.hero_hp := greatest(0, b.hero_hp - taken);$a$,
  $b$  b.hero_hp := greatest(0, b.hero_hp - taken);
  if taken > 0 and b.max_mana > 0 then   /* v0225 tempo */
    b.mana := least(b.max_mana, b.mana + greatest(1, round(b.max_mana * public.ct('mana_on_hurt')))::int);
  end if;$b$);

-- ------------------------------------------------------------------------------- monster side
-- Stun fatigue for every monster; Piercing blow.
select pg_temp.patch('public.battle_monster_strike_v0170(battles)'::regprocedure,
  $a$  if b.stunned and tough and b.turn < coalesce((ms ->> 'stun_ok')::int, 0) then$a$,
  $b$  if b.stunned and b.turn < coalesce((ms ->> 'stun_ok')::int, 0) then   /* v0225 stun fatigue */$b$);
select pg_temp.patch('public.battle_monster_strike_v0170(battles)'::regprocedure,
  $a$    if tough then ms := ms || jsonb_build_object('stun_ok', b.turn + 4); end if;$a$,
  $b$    ms := ms || jsonb_build_object('stun_ok', b.turn + 1 + public.ct('stun_guard')::int + case when tough then 2 else 0 end);$b$);
select pg_temp.patch('public.battle_monster_strike_v0170(battles)'::regprocedure,
  $a$    elsif mv = 'flurry' then nhit := 3; mult := 0.5; verb := 'rakes';$a$,
  $b$    elsif mv = 'pierce' then mult := public.ct('pierce_mult'); verb := 'drives a piercing blow through';   /* v0225 */
      b.h_state := coalesce(b.h_state, '{}'::jsonb) || jsonb_build_object('pierce', true);
    elsif mv = 'flurry' then nhit := 3; mult := 0.5; verb := 'rakes';$b$);
-- The flag only lives for this one strike.
do $$ begin
  if to_regprocedure('public.battle_monster_strike_v0225(battles)') is null then
    alter function public.battle_monster_strike(battles) rename to battle_monster_strike_v0225;
  end if;
end $$;
create or replace function public.battle_monster_strike(b battles) returns battles language plpgsql security definer set search_path = public as $$
begin
  b := public.battle_monster_strike_v0225(b);
  if b.h_state ? 'pierce' then b.h_state := b.h_state - 'pierce'; end if;
  return b;
end $$;

create or replace function public.m_warning(mv text, nm text) returns text language sql immutable as $$
  select case mv
    when 'heavy' then format('%s gathers itself for a crushing blow. Defend!', nm)
    when 'counter' then format('%s drops into a counter stance: every blow you land this turn will be answered. Defend, wait or use your belt.', nm)
    when 'daze' then format('%s winds up a stunning blow. Defend, or lose your next attack!', nm)
    when 'silence' then format('%s draws breath for a sealing shriek. Defend to keep your skills!', nm)
    when 'mana_burn' then format('%s reaches for your mana. Defend to hold on to it!', nm)
    when 'pierce' then format('%s lines up a piercing blow that armor will not stop. Defend!', nm)
    else null end
$$;
create or replace function public.m_heavy_now(b battles) returns boolean language sql immutable as $$
  select (b.monster_heavy is not null and b.turn > 0 and b.turn % b.monster_heavy = 0)
      or coalesce(b.m_state ->> 'next', '') in ('heavy', 'daze', 'pierce')
$$;
