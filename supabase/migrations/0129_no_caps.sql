-- v0.19.0: no hard caps on hero stats (Arsen, 2026-12-12).
--
-- Every stat works exactly as before up to its old limit (the "knee"). Past it:
--   soft_up   chances that must never reach 100% (dodge, block, resistances, tenacity, cooldown cut,
--             travel speed, weaken...): keep climbing toward 100% with less each time, never reach it.
--   soft_log  amounts with no natural ceiling (lifesteal, thorns, boss damage, tree bonus, speed,
--             penetration...): keep growing forever, slower and slower (each doubling of the part
--             above the knee adds about the knee again).
--   soft_half crit and double strike: count half above the knee. Past 100% the rest is "overflow":
--             crit -> chance of a Devastating crit (crit damage applies again), double -> triple strike.
-- The only limits left guard against numbers too big for the database (about 1 billion).
-- Re-runnable.

create or replace function public.soft_up(x numeric, k numeric) returns numeric
language sql immutable as $$
  select case when x is null then null when x <= k then x
              else 1 - (1 - k) * (1 - k) / ((1 - k) + (x - k)) end
$$;

create or replace function public.soft_log(x numeric, k numeric) returns numeric
language sql immutable as $$
  select case when x is null then null when x <= k or k <= 0 then x
              else k + k * ln(1 + (least(x, 1e12) - k) / k) end
$$;

create or replace function public.soft_half(x numeric, k numeric) returns numeric
language sql immutable as $$
  select case when x is null then null when x <= k then x else k + (x - k) * 0.5 end
$$;

-- How many extra times something past 100% happens.
-- c = 1.3 gives one extra 30% of the time, c = 2.5 one extra always and a second half the time.
create or replace function public.overflow_count(c numeric) returns int
language sql volatile as $$
  select case when coalesce(c, 0) <= 1 then 0
              else least(60, floor(c - 1)::int + case when random() < (c - 1) - floor(c - 1) then 1 else 0 end) end
$$;

-- Devastating crit: each overflow step applies the crit again at half strength.
create or replace function public.overcrit_mult(c numeric, crit_dmg numeric) returns numeric
language sql volatile as $$
  select power(greatest(1, 1.5 + coalesce(crit_dmg, 0) / 2), public.overflow_count(c))
$$;

-- Unbreakable bosses: damage past 12% of the bar now counts a quarter (was thrown away).
create or replace function public.unbreakable_cut(dmg numeric, max_hp numeric) returns int
language sql immutable as $$
  select case when dmg <= greatest(1, ceil(max_hp * 0.12)) then round(dmg)::int
              else round(least(1e9, greatest(1, ceil(max_hp * 0.12)) + (dmg - greatest(1, ceil(max_hp * 0.12))) * 0.25))::int end
$$;

revoke execute on function public.overflow_count(numeric) from anon, authenticated, public;
revoke execute on function public.overcrit_mult(numeric, numeric) from anon, authenticated, public;

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------- stat sheet
select pg_temp.patch('public.char_stats_calc(uuid)'::regprocedure,
  $a$crit := 0.03 + least(1, e_dex * 0.0025) + case c.class when 'ranger' then 0.05 else 0 end + least(1, g.crit) + (hi ->> 'crit')::numeric$a$,
  $b$crit := 0.03 + e_dex * 0.0025 + case c.class when 'ranger' then 0.05 else 0 end + g.crit + (hi ->> 'crit')::numeric$b$);
select pg_temp.patch('public.char_stats_calc(uuid)'::regprocedure,
  $a$dodge := greatest(0, case when c.class = 'monk' then 0.03 else 0 end + least(1, e_agi * 0.003) + least(1, g.dodge) + (hi ->> 'dodge')::numeric$a$,
  $b$dodge := greatest(0, case when c.class = 'monk' then 0.03 else 0 end + e_agi * 0.003 + g.dodge + (hi ->> 'dodge')::numeric$b$);
select pg_temp.patch('public.char_stats_calc(uuid)'::regprocedure,
  $a$f_dmg := greatest(-0.5, least(0.5, coalesce((fx ->> 'dmg_pct')::numeric, 0)));$a$,
  $b$f_dmg := greatest(-0.5, public.soft_log(coalesce((fx ->> 'dmg_pct')::numeric, 0), 0.5));$b$);
select pg_temp.patch('public.char_stats_calc(uuid)'::regprocedure,
  $a$if g.shields > 0 then f_dmg := least(0.5, f_dmg + coalesce((fx ->> 'shield_dmg')::numeric, 0)); end if;$a$,
  $b$if g.shields > 0 then f_dmg := public.soft_log(f_dmg + coalesce((fx ->> 'shield_dmg')::numeric, 0), 0.5); end if;$b$);
select pg_temp.patch('public.char_stats_calc(uuid)'::regprocedure,
  $a$atk    := greatest(0, least(100000,     round($a$, $b$atk    := greatest(0, least(1000000000, round($b$);
select pg_temp.patch('public.char_stats_calc(uuid)'::regprocedure,
  $a$matk   := greatest(0, least(100000,     round($a$, $b$matk   := greatest(0, least(1000000000, round($b$);
select pg_temp.patch('public.char_stats_calc(uuid)'::regprocedure,
  $a$def    := greatest(0, least(100000,     round($a$, $b$def    := greatest(0, least(1000000000, round($b$);
select pg_temp.patch('public.char_stats_calc(uuid)'::regprocedure,
  $a$crit   := least(0.50, crit  + public.perk_bonus(cid, 'crit'));
  dodge  := least(0.35, dodge + public.perk_bonus(cid, 'dodge'));
  speed  := least(2.5, greatest(0.3, round((hi ->> 'speed_mult')::numeric * (1 + least(10, e_agi * 0.006) + least(10, g.speed)
                       + least(0.50, public.perk_bonus(cid, 'double_strike'))) + (hi ->> 'speed_add')::numeric + coalesce((fx ->> 'speed')::numeric, 0), 2)));$a$,
  $b$crit   := round(public.soft_half(crit + public.perk_bonus(cid, 'crit'), 0.50), 4);      /* v0190 no caps */
  dodge  := round(public.soft_up(dodge + public.perk_bonus(cid, 'dodge'), 0.35), 4);
  speed  := greatest(0.3, round(public.soft_log((hi ->> 'speed_mult')::numeric * (1 + e_agi * 0.006 + g.speed
                       + public.soft_log(public.perk_bonus(cid, 'double_strike'), 0.50)) + (hi ->> 'speed_add')::numeric + coalesce((fx ->> 'speed')::numeric, 0), 2.5), 2));$b$);
select pg_temp.patch('public.char_stats_calc(uuid)'::regprocedure,
  $a$double := least(0.35, round(0.02 + least(1, e_agi * 0.0025) + least(1, g.dbl) + (hi ->> 'double')::numeric + coalesce((fx ->> 'double')::numeric, 0), 4));
  gear_lifesteal := least(1, g.lifesteal);$a$,
  $b$double := round(public.soft_half(0.02 + e_agi * 0.0025 + g.dbl + (hi ->> 'double')::numeric + coalesce((fx ->> 'double')::numeric, 0), 0.35), 4);
  gear_lifesteal := g.lifesteal;$b$);
select pg_temp.patch('public.char_stats_calc(uuid)'::regprocedure,
  $a$acc      := round(least(0.30, e_dex * 0.001 + least(1, g.acc) + greatest(0, public.perk_bonus(cid, 'acc')) + coalesce((fx ->> 'acc')::numeric, 0)), 3);
  pen      := round(least(0.30, e_str * 0.001 + least(1, g.pen) + greatest(0, public.perk_bonus(cid, 'pen'))), 3);
  spen     := round(least(0.30, least(1, g.spen) + greatest(0, public.perk_bonus(cid, 'spen')) + coalesce((fx ->> 'spen')::numeric, 0)), 3);$a$,
  $b$acc      := round(public.soft_log(e_dex * 0.001 + g.acc + greatest(0, public.perk_bonus(cid, 'acc')) + coalesce((fx ->> 'acc')::numeric, 0), 0.30), 3);
  pen      := round(public.soft_log(e_str * 0.001 + g.pen + greatest(0, public.perk_bonus(cid, 'pen')), 0.30), 3);
  spen     := round(public.soft_log(g.spen + greatest(0, public.perk_bonus(cid, 'spen')) + coalesce((fx ->> 'spen')::numeric, 0), 0.30), 3);$b$);
select pg_temp.patch('public.char_stats_calc(uuid)'::regprocedure,
  $a$round(least(0.40, 0.10 * shields + e_str * 0.001 + least(1, g.block) + greatest(0, public.perk_bonus(cid, 'block')) + coalesce((fx ->> 'block')::numeric, 0)), 3)$a$,
  $b$round(public.soft_up(0.10 * shields + e_str * 0.001 + g.block + greatest(0, public.perk_bonus(cid, 'block')) + coalesce((fx ->> 'block')::numeric, 0), 0.40), 3)$b$);
select pg_temp.patch('public.char_stats_calc(uuid)'::regprocedure,
  $a$tenacity := round(least(0.60, e_res / (e_res + 120) + least(1, g.tenacity) + greatest(0, public.perk_bonus(cid, 'tenacity')) + coalesce((fx ->> 'tenacity')::numeric, 0)), 3);$a$,
  $b$tenacity := round(public.soft_up(e_res / (e_res + 120) + g.tenacity + greatest(0, public.perk_bonus(cid, 'tenacity')) + coalesce((fx ->> 'tenacity')::numeric, 0), 0.60), 3);$b$);
select pg_temp.patch('public.char_stats_calc(uuid)'::regprocedure,
  $a$regen    := round(least(0.03, e_vit * 0.0001 + least(1, g.regen) + greatest(0, public.perk_bonus(cid, 'regen'))), 4);
  mregen   := round(least(0.15, 0.05 + e_spi * 0.0005 + least(1, g.mregen) + greatest(0, public.perk_bonus(cid, 'mregen')) + coalesce((fx ->> 'mregen')::numeric, 0)), 4);
  heal_pow := round(greatest(-0.5, least(1.0, e_spi * 0.004 + least(1, g.heal_pow) + coalesce((fx ->> 'heal_pow')::numeric, 0))), 3);$a$,
  $b$regen    := round(public.soft_log(e_vit * 0.0001 + g.regen + greatest(0, public.perk_bonus(cid, 'regen')), 0.03), 4);
  mregen   := round(public.soft_log(0.05 + e_spi * 0.0005 + g.mregen + greatest(0, public.perk_bonus(cid, 'mregen')) + coalesce((fx ->> 'mregen')::numeric, 0), 0.15), 4);
  heal_pow := round(greatest(-0.5, public.soft_log(e_spi * 0.004 + g.heal_pow + coalesce((fx ->> 'heal_pow')::numeric, 0), 1.0)), 3);$b$);
select pg_temp.patch('public.char_stats_calc(uuid)'::regprocedure,
  $a$res := res || jsonb_build_object(t, round(least(0.75, greatest(-1, r)), 3));$a$,
  $b$res := res || jsonb_build_object(t, round(greatest(-1, public.soft_up(r, 0.75)), 3));$b$);

create or replace function public.phys_res(armor numeric, lvl integer) returns numeric
language sql immutable as $$
  select round(public.soft_up(greatest(0, least(1e9, armor)) / (greatest(0, least(1e9, armor)) + 40 + 8 * greatest(1, lvl)), 0.60), 4)
$$;
create or replace function public.res_from(rating numeric) returns numeric
language sql immutable as $$
  select round(public.soft_up(greatest(0, rating) / (greatest(0, rating) + 150), 0.60), 4)
$$;

-- Perk set: raw values; each reader bends them.
select pg_temp.patch('public.perk_set_calc(uuid)'::regprocedure,
  $a$least(0.30, public.perk_bonus(cid,'lifesteal'))$a$, $b$public.perk_bonus(cid,'lifesteal') /* v0190 */$b$);
select pg_temp.patch('public.perk_set_calc(uuid)'::regprocedure,
  $a$least(0.50, public.perk_bonus(cid,'double_strike'))$a$, $b$public.soft_log(public.perk_bonus(cid,'double_strike'), 0.50)$b$);
select pg_temp.patch('public.perk_set_calc(uuid)'::regprocedure,
  $a$least(0.50, public.perk_bonus(cid,'weaken'))$a$, $b$public.soft_up(public.perk_bonus(cid,'weaken'), 0.50)$b$);
select pg_temp.patch('public.perk_set_calc(uuid)'::regprocedure,
  $a$least(0.40, public.perk_bonus(cid,'hunt_speed'))$a$, $b$public.soft_up(public.perk_bonus(cid,'hunt_speed'), 0.40)$b$);

select pg_temp.patch('public.combat_extra(uuid)'::regprocedure,
  $a$'spell_dmg', least(1.0, public.perk_bonus(cid, 'spell_dmg') + public.gear_fx(cid, 'spell_dmg')),
    'skill_dmg', least(1.0, public.perk_bonus(cid, 'skill_dmg') + public.gear_fx(cid, 'skill_dmg')),
    'cdr',       least(0.5, public.perk_bonus(cid, 'cdr') + public.gear_fx(cid, 'cdr')),
    'cdr_magic', least(0.5, public.perk_bonus(cid, 'cdr_magic') + public.gear_fx(cid, 'cdr_magic')),
    'cdr_skill', least(0.5, public.perk_bonus(cid, 'cdr_skill') + public.gear_fx(cid, 'cdr_skill')))$a$,
  $b$'spell_dmg', public.soft_log(public.perk_bonus(cid, 'spell_dmg') + public.gear_fx(cid, 'spell_dmg'), 1.0),
    'skill_dmg', public.soft_log(public.perk_bonus(cid, 'skill_dmg') + public.gear_fx(cid, 'skill_dmg'), 1.0),
    'cdr',       public.perk_bonus(cid, 'cdr') + public.gear_fx(cid, 'cdr'),            /* v0190: bent in skill_cd_after */
    'cdr_magic', public.perk_bonus(cid, 'cdr_magic') + public.gear_fx(cid, 'cdr_magic'),
    'cdr_skill', public.perk_bonus(cid, 'cdr_skill') + public.gear_fx(cid, 'cdr_skill'))$b$);
select pg_temp.patch('public.skill_cd_after(battles,skills)'::regprocedure,
  $a$r := least(0.5, public.hn(b, 'cdr') + case sk.kind when 'magic' then public.hn(b, 'cdr_magic')
                                                     when 'physical' then public.hn(b, 'cdr_skill')
                                                     else greatest(public.hn(b, 'cdr_magic'), public.hn(b, 'cdr_skill')) end);$a$,
  $b$r := public.soft_up(public.hn(b, 'cdr') + case sk.kind when 'magic' then public.hn(b, 'cdr_magic')
                                                     when 'physical' then public.hn(b, 'cdr_skill')
                                                     else greatest(public.hn(b, 'cdr_magic'), public.hn(b, 'cdr_skill')) end, 0.5);$b$);

create or replace function public.web_mult(w jsonb, dtype text, ranged boolean) returns numeric
language sql immutable as $$
  select case when w is null or jsonb_typeof(w) <> 'object' then 1
    else greatest(0.1, public.soft_log(1 + coalesce((w -> 'el' ->> coalesce(dtype, 'physical'))::numeric, 0)
                               + coalesce((w ->> case when ranged then 'ranged' else 'melee' end)::numeric, 0), 4)) end
$$;

select pg_temp.patch('public.minion_stats(uuid,jsonb)'::regprocedure,
  $a$o := o || jsonb_build_object(k, round(least(case when k in ('summon_leech') then 0.25 when k = 'summon_taunt' then 0.3 else 3 end, greatest(0, v)), 4));$a$,
  $b$o := o || jsonb_build_object(k, round(case when k = 'summon_taunt' then public.soft_up(greatest(0, v), 0.3)
                                             else public.soft_log(greatest(0, v), case when k = 'summon_leech' then 0.25 else 3 end) end, 4));$b$);
select pg_temp.patch('public.pet_pick(battles,text,boolean)'::regprocedure,
  $a$ch := least(0.50, ch);$a$, $b$ch := public.soft_up(ch, 0.50);$b$);
select pg_temp.patch('public.cm_song_riders(jsonb,numeric,text,text)'::regprocedure,
  $a$least(0.6, round((p ->> 'weak')::numeric * sc, 3))$a$, $b$round(public.soft_up((p ->> 'weak')::numeric * sc, 0.6), 3)$b$);
select pg_temp.patch('public.cm_song_riders(jsonb,numeric,text,text)'::regprocedure,
  $a$least(0.5, round((coalesce((p ->> 'charm')::numeric, 0) + case when k = 'trick' then 0.1 else 0 end) * sc, 3))$a$,
  $b$round(public.soft_up((coalesce((p ->> 'charm')::numeric, 0) + case when k = 'trick' then 0.1 else 0 end) * sc, 0.5), 3)$b$);

-- ---------------------------------------------------------------- fights
select pg_temp.patch('public.battle_new(uuid,text,text,timestamp with time zone,boolean)'::regprocedure,
  $a$'lifesteal', least(0.15, pk.lifesteal + st.gear_lifesteal),$a$,
  $b$'lifesteal', round(public.soft_log(pk.lifesteal + st.gear_lifesteal, 0.15), 4),$b$);

select pg_temp.patch('public.battle_amp_on_insert()'::regprocedure,
  $a$sk := least(1, greatest(-0.9, public.perk_bonus(new.character_id, 'skill_pct')));
  sp := least(1, greatest(-0.9, public.perk_bonus(new.character_id, 'spell_pct')));
  ra := least(0.75, greatest(0, public.perk_bonus(new.character_id, 'res_all')));$a$,
  $b$sk := greatest(-0.9, public.soft_log(public.perk_bonus(new.character_id, 'skill_pct'), 1));
  sp := greatest(-0.9, public.soft_log(public.perk_bonus(new.character_id, 'spell_pct'), 1));
  ra := greatest(0, public.soft_up(public.perk_bonus(new.character_id, 'res_all'), 0.75));$b$);
select pg_temp.patch('public.battle_amp_on_insert()'::regprocedure,
  $a$(1 + least(1, greatest(-0.9, sk + sp)))$a$, $b$(1 + greatest(-0.9, public.soft_log(sk + sp, 1)))$b$);
select pg_temp.patch('public.battle_amp_on_insert()'::regprocedure,
  $a$to_jsonb(least(0.75, coalesce((new.hero -> 'res' ->> t)::numeric, 0) + ra)));$a$,
  $b$to_jsonb(round(public.soft_up(coalesce((new.hero -> 'res' ->> t)::numeric, 0) + ra, 0.75), 3)));$b$);

create or replace function public.h_res(b battles, dtype text) returns numeric
language sql immutable as $$
  select greatest(-1, public.soft_up(coalesce((b.hero -> 'res' ->> coalesce(dtype, 'physical'))::numeric, 0), 0.75))
$$;

select pg_temp.patch('public.battle_begin_turn(battles)'::regprocedure,
  $a$round(b.hero_max_hp * least(0.05, public.hn(b, 'regen')))$a$, $b$round(b.hero_max_hp * public.soft_log(public.hn(b, 'regen'), 0.05))$b$);

select pg_temp.patch('public.battle_hit_v0170(battles,numeric,boolean,text,text)'::regprocedure,
  $a$r := r * (1 - least(0.9, coalesce((b.hero -> 'gear' ->> 'pierce')::numeric, 0) + public.hn(b, 'pen')));
  elsif r > 0 then
    r := r * (1 - least(0.9, public.hn(b, 'spen')));$a$,
  $b$r := r * (1 - public.soft_up(coalesce((b.hero -> 'gear' ->> 'pierce')::numeric, 0) + public.hn(b, 'pen'), 0.9));
  elsif r > 0 then
    r := r * (1 - public.soft_up(public.hn(b, 'spen'), 0.9));$b$);
select pg_temp.patch('public.battle_hit_v0170(battles,numeric,boolean,text,text)'::regprocedure,
  $a$dmg * (1 + least(0.60, public.hn(b, 'boss_pct')))$a$, $b$dmg * (1 + public.soft_log(public.hn(b, 'boss_pct'), 0.60))$b$);
select pg_temp.patch('public.battle_hit_v0170(battles,numeric,boolean,text,text)'::regprocedure,
  $a$    dmg := round(least(1e9, dmg * (2 + public.hn(b, 'crit_dmg'))))::int;
    b.crits := b.crits + 1;$a$,
  $b$    dmg := round(least(1e9, dmg * (2 + public.hn(b, 'crit_dmg'))))::int;
    b.crits := b.crits + 1;
    -- Crit past 100%: a chance (or more) of a Devastating crit (v0.19.0).
    raw := public.overcrit_mult(public.hn(b, 'crit'), public.hn(b, 'crit_dmg'));
    if raw > 1 then dmg := round(least(1e9, dmg * raw))::int; note := note || ' (devastating!)'; end if;$b$);
select pg_temp.patch('public.battle_hit_v0170(battles,numeric,boolean,text,text)'::regprocedure,
  $a$    cap := greatest(1, ceil(b.monster_max_hp * 0.12))::int;
    if dmg > cap then dmg := cap; note := note || ' (unbreakable: the rest is wasted)'; end if;$a$,
  $b$    cap := greatest(1, ceil(b.monster_max_hp * 0.12))::int;
    if dmg > cap then dmg := public.unbreakable_cut(dmg, b.monster_max_hp); note := note || ' (unbreakable: the rest is blunted)'; end if;$b$);

select pg_temp.patch('public.battle_hurt_v0170(battles,numeric,text,boolean)'::regprocedure,
  $a$random() < least(0.6, public.hn(b, 'block') + case when b.group_id is null and b.distance >= 2 then 0.10 else 0 end)$a$,
  $b$random() < public.soft_up(public.hn(b, 'block') + case when b.group_id is null and b.distance >= 2 then 0.10 else 0 end, 0.6)$b$);

select pg_temp.patch('public.battle_monster_strike_v0170(battles)'::regprocedure,
  $a$ten numeric := least(0.6, public.hn(b, 'tenacity'));$a$, $b$ten numeric := public.soft_up(public.hn(b, 'tenacity'), 0.6);$b$);
select pg_temp.patch('public.battle_monster_strike_v0170(battles)'::regprocedure,
  $a$* least(0.30, public.hn(b, 'thorns')) * (1 - public.m_res(b, 'physical'))$a$,
  $b$* public.soft_log(public.hn(b, 'thorns'), 0.30) * (1 - public.m_res(b, 'physical'))$b$);
select pg_temp.patch('public.battle_monster_strike_v0170(battles)'::regprocedure,
  $a$if public.ms_has(ms, 'unbreakable') then refl := least(refl, greatest(1, ceil(b.monster_max_hp * 0.12))::int); end if;$a$,
  $b$if public.ms_has(ms, 'unbreakable') then refl := public.unbreakable_cut(refl, b.monster_max_hp); end if;$b$);

select pg_temp.patch('public.battle_act_core_v0170(battles,text)'::regprocedure,
  $a$chance := least(0.9, 0.5 + public.hn(b, 'dodge'));$a$, $b$chance := public.soft_up(0.5 + public.hn(b, 'dodge'), 0.9);$b$);
select pg_temp.patch('public.battle_act_core_v0170(battles,text)'::regprocedure,
  $a$    if b.status = 'active' and random() < public.hn(b, 'double') then
      b := public.battle_hit(b, 1, false, 'Double strike! You hit again', coalesce(b.hero -> 'gear' ->> 'atk_type', 'physical'));
    end if;$a$,
  $b$    if b.status = 'active' and random() < public.hn(b, 'double') then
      b := public.battle_hit(b, 1, false, 'Double strike! You hit again', coalesce(b.hero -> 'gear' ->> 'atk_type', 'physical'));
      -- Double strike past 100%: triple strikes and more (v0.19.0).
      for xk in 1 .. public.overflow_count(public.hn(b, 'double')) loop
        exit when b.status <> 'active';
        b := public.battle_hit(b, 1, false, 'Another strike! You hit again', coalesce(b.hero -> 'gear' ->> 'atk_type', 'physical'));
      end loop;
    end if;$b$);

-- Riposte strength (Duelist mechanic) grows past its old 2.5x line, slower.
select pg_temp.patch(p.oid::regprocedure, $a$least(2.5, (cm ->> 'rip')::numeric)$a$, $b$public.soft_log((cm ->> 'rip')::numeric, 2.5)$b$)
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public' and p.prosrc like '%least(2.5, (cm ->> ''rip'')::numeric)%';

-- World boss strikes.
select pg_temp.patch('public.attack_boss(text)'::regprocedure,
  $a$* (1 + least(1, greatest(-0.9, public.perk_bonus(c.id, 'skill_pct') + public.perk_bonus(c.id, 'spell_pct'))));$a$,
  $b$* (1 + greatest(-0.9, public.soft_log(public.perk_bonus(c.id, 'skill_pct') + public.perk_bonus(c.id, 'spell_pct'), 1)));$b$);
select pg_temp.patch('public.attack_boss(text)'::regprocedure,
  $a$pw := 1 + least(1, greatest(-0.9, public.perk_bonus(c.id, 'skill_pct')));$a$,
  $b$pw := 1 + greatest(-0.9, public.soft_log(public.perk_bonus(c.id, 'skill_pct'), 1));$b$);
select pg_temp.patch('public.attack_boss(text)'::regprocedure,
  $a$if sk.buff_k = 'crit' then critc := least(1, critc + sk.buff_add); end if;$a$,
  $b$if sk.buff_k = 'crit' then critc := critc + sk.buff_add; end if;$b$);
select pg_temp.patch('public.attack_boss(text)'::regprocedure,
  $a$if crit then hit := hit * (2 + pk.crit_dmg); any_crit := true; end if;$a$,
  $b$if crit then hit := hit * (2 + pk.crit_dmg) * public.overcrit_mult(critc, pk.crit_dmg); any_crit := true; end if;$b$);
select pg_temp.patch('public.attack_boss(text)'::regprocedure,
  $a$if crit then total := total * (2 + pk.crit_dmg); any_crit := true; end if;$a$,
  $b$if crit then total := total * (2 + pk.crit_dmg) * public.overcrit_mult(critc, pk.crit_dmg); any_crit := true; end if;$b$);
select pg_temp.patch('public.attack_boss(text)'::regprocedure,
  $a$* (1 - least(0.75, greatest(-1, coalesce((st.res ->> 'physical')::numeric, 0))));$a$,
  $b$* (1 - greatest(-1, public.soft_up(coalesce((st.res ->> 'physical')::numeric, 0), 0.75)));$b$);

-- ---------------------------------------------------------------- PvP
select pg_temp.patch('public.pvp_fighter_live_v0170(uuid,text)'::regprocedure,
  $a$'crit', least(0.75, st.crit), 'critd', pk.crit_dmg, 'dodge', least(0.5, st.dodge), 'block', least(0.6, st.block),
    'speed', least(4, greatest(0.5, st.speed)), 'dbl', least(0.5, st.double),
    'steal', least(0.15, pk.lifesteal + st.gear_lifesteal), 'first', pk.first_strike,
    'thorns', least(0.30, pk.thorns), 'crown', public.has_crown_of_thorns(cid), 'weaken', least(0.30, pk.weaken),$a$,
  $b$'crit', st.crit, 'critd', pk.crit_dmg, 'dodge', st.dodge, 'block', public.soft_up(st.block, 0.6),
    'speed', greatest(0.5, public.soft_log(st.speed, 4)), 'dbl', st.double,
    'steal', round(public.soft_log(pk.lifesteal + st.gear_lifesteal, 0.15), 4), 'first', pk.first_strike,
    'thorns', round(public.soft_log(pk.thorns, 0.30), 4), 'crown', public.has_crown_of_thorns(cid), 'weaken', round(public.soft_up(pk.weaken, 0.30), 4),$b$);
select pg_temp.patch('public.pvp_fighter_live_v0170(uuid,text)'::regprocedure,
  $a$'tenacity', least(0.6, st.tenacity), 'regen', least(0.05, st.regen), 'mregen', st.mregen,$a$,
  $b$'tenacity', public.soft_up(st.tenacity, 0.6), 'regen', public.soft_log(st.regen, 0.05), 'mregen', st.mregen,$b$);
select pg_temp.patch('public.pvp_fighter(uuid,text)'::regprocedure,
  $a$'crit', least(0.6, s.crit), 'dodge', least(0.5, s.dodge), 'speed', least(4, greatest(0.5, s.speed)),
    'double', least(0.5, s.double), 'steal', least(0.5, coalesce(s.gear_lifesteal, 0)), 'res', s.res);$a$,
  $b$'crit', s.crit, 'dodge', public.soft_up(s.dodge, 0.5), 'speed', greatest(0.5, public.soft_log(s.speed, 4)),
    'double', s.double, 'steal', round(public.soft_log(coalesce(s.gear_lifesteal, 0), 0.5), 4), 'res', s.res);$b$);
select pg_temp.patch('public.pvp_begin(pvp_fights,timestamp with time zone)'::regprocedure,
  $a$sw := least(4, greatest(1, floor(public.pvp_fn(f, 'meter') + public.pvp_fn(f, 'speed'))::int));$a$,
  $b$sw := greatest(1, floor(public.pvp_fn(f, 'meter') + public.pvp_fn(f, 'speed'))::int);$b$);
select pg_temp.patch('public.pvp_hit_v0170(pvp_fights,integer,integer,numeric,boolean,text,text,boolean)'::regprocedure,
  $a$random() < least(0.5, greatest(0, public.pvp_fn(t, 'dodge') - public.pvp_fn(a, 'acc')))$a$,
  $b$random() < public.soft_up(greatest(0, public.pvp_fn(t, 'dodge') - public.pvp_fn(a, 'acc')), 0.5)$b$);
select pg_temp.patch('public.pvp_hit_v0170(pvp_fights,integer,integer,numeric,boolean,text,text,boolean)'::regprocedure,
  $a$r := least(0.75, greatest(-1, coalesce((t -> 'res' ->> dtype)::numeric, 0)));$a$,
  $b$r := greatest(-1, public.soft_up(coalesce((t -> 'res' ->> dtype)::numeric, 0), 0.75));$b$);
select pg_temp.patch('public.pvp_hit_v0170(pvp_fights,integer,integer,numeric,boolean,text,text,boolean)'::regprocedure,
  $a$r := r * (1 - least(0.9, case when dtype = 'physical' then public.pvp_fn(a, 'pierce') + public.pvp_fn(a, 'pen')
                                  else public.pvp_fn(a, 'spen') end));$a$,
  $b$r := r * (1 - public.soft_up(case when dtype = 'physical' then public.pvp_fn(a, 'pierce') + public.pvp_fn(a, 'pen')
                                  else public.pvp_fn(a, 'spen') end, 0.9));$b$);
select pg_temp.patch('public.pvp_hit_v0170(pvp_fights,integer,integer,numeric,boolean,text,text,boolean)'::regprocedure,
  $a$if crit then raw := raw * (2 + public.pvp_fn(a, 'critd')); end if;$a$,
  $b$if crit then raw := raw * (2 + public.pvp_fn(a, 'critd')) * public.overcrit_mult(public.pvp_fn(a, 'crit'), public.pvp_fn(a, 'critd')); end if;$b$);
select pg_temp.patch('public.pvp_hit_v0170(pvp_fights,integer,integer,numeric,boolean,text,text,boolean)'::regprocedure,
  $a$* (1 - least(0.75, greatest(0, coalesce((a -> 'res' ->> 'physical')::numeric, 0)))))::int;$a$,
  $b$* (1 - greatest(0, public.soft_up(coalesce((a -> 'res' ->> 'physical')::numeric, 0), 0.75))))::int;$b$);
select pg_temp.patch(p.oid::regprocedure, $a$least(1.0, 0.4 * (r -> 'cm' ->> 'rip')::numeric)$a$, $b$public.soft_log(0.4 * (r -> 'cm' ->> 'rip')::numeric, 1.0)$b$)
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public' and p.prosrc like '%least(1.0, 0.4 * (r -> ''cm'' ->> ''rip'')::numeric)%';
select pg_temp.patch('public.pvp_use_skill_v0170(pvp_fights,integer,integer,skills)'::regprocedure,
  $a$r := least(0.75, greatest(-1, coalesce((t -> 'res' ->> dt)::numeric, 0)));$a$,
  $b$r := greatest(-1, public.soft_up(coalesce((t -> 'res' ->> dt)::numeric, 0), 0.75));$b$);
select pg_temp.patch('public.cm_apply_p(pvp_fights,integer,integer,jsonb)'::regprocedure,
  $a$r := least(0.75, greatest(-1, coalesce((t -> 'res' ->> 'fire')::numeric, 0)));$a$,
  $b$r := greatest(-1, public.soft_up(coalesce((t -> 'res' ->> 'fire')::numeric, 0), 0.75));$b$);
select pg_temp.patch('public.pvp_do_v0170(pvp_fights,integer,text,integer)'::regprocedure,
  $a$    if p.state -> 'f' -> ti ->> 'out' is null and random() < public.pvp_fn(a, 'dbl') then
      p := public.pvp_hit(p, ai, ti, 1, false, format('Double strike! %s hits', nm), a ->> 'atype');
    end if;$a$,
  $b$    if p.state -> 'f' -> ti ->> 'out' is null and random() < public.pvp_fn(a, 'dbl') then
      p := public.pvp_hit(p, ai, ti, 1, false, format('Double strike! %s hits', nm), a ->> 'atype');
      for xk in 1 .. public.overflow_count(public.pvp_fn(a, 'dbl')) loop   -- v0190 triple strikes
        exit when p.state -> 'f' -> ti ->> 'out' is not null;
        p := public.pvp_hit(p, ai, ti, 1, false, format('Another strike! %s hits', nm), a ->> 'atype');
      end loop;
    end if;$b$);

-- ---------------------------------------------------------------- travel, gathering, crafting
select pg_temp.patch(p.oid::regprocedure, $a$least(0.40, public.perk_bonus(cid, 'hunt_speed'))$a$, $b$public.soft_up(public.perk_bonus(cid, 'hunt_speed'), 0.40)$b$)
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public' and p.prosrc like '%least(0.40, public.perk_bonus(cid, ''hunt_speed''))%';
select pg_temp.patch('public.party_auto_schedule(party_autos,timestamp with time zone)'::regprocedure,
  $a$least(0.40, public.perk_bonus(m.id, 'hunt_speed'))$a$, $b$public.soft_up(public.perk_bonus(m.id, 'hunt_speed'), 0.40)$b$);
select pg_temp.patch('public.travel(text)'::regprocedure,
  $a$least(0.40, public.perk_bonus(c.id, 'hunt_speed'))$a$, $b$public.soft_up(public.perk_bonus(c.id, 'hunt_speed'), 0.40)$b$);
select pg_temp.patch('public.gather_finish(uuid)'::regprocedure,
  $a$p := least(0.97, public.gather_chance(tt, tier) + 0.004 * pl);$a$, $b$p := public.soft_up(public.gather_chance(tt, tier) + 0.004 * pl, 0.97);$b$);
select pg_temp.patch('public.gather_info(uuid,text,integer)'::regprocedure,
  $a$p := least(0.97, public.gather_chance(tt, p_tier) + 0.004 * pl);$a$, $b$p := public.soft_up(public.gather_chance(tt, p_tier) + 0.004 * pl, 0.97);$b$);
select pg_temp.patch('public.gather_odds(uuid,text,integer)'::regprocedure,
  $a$select least(0.97, public.gather_chance((public.gather_tool(cid, public.gather_kind_tool(p_gather)) ->> 'tier')::int, p_tier)
                     + 0.004 * public.prof_level(cid, public.gather_prof(p_gather)))$a$,
  $b$select public.soft_up(public.gather_chance((public.gather_tool(cid, public.gather_kind_tool(p_gather)) ->> 'tier')::int, p_tier)
                     + 0.004 * public.prof_level(cid, public.gather_prof(p_gather)), 0.97)$b$);
select pg_temp.patch('public.alchemy_extra_chance(uuid)'::regprocedure,
  $a$least(0.60, 0.005 * public.prof_level(cid, 'herbalism') + 0.0025 * public.prof_level(cid, 'alchemy'))$a$,
  $b$public.soft_up(0.005 * public.prof_level(cid, 'herbalism') + 0.0025 * public.prof_level(cid, 'alchemy'), 0.60)$b$);
select pg_temp.patch('public.craft_exc_chance(integer,integer,numeric)'::regprocedure,
  $a$least(0.60, 0.02 + 0.01 * (p_level - coalesce(p_need, 0)) + coalesce(p_exc, 0))$a$,
  $b$public.soft_up(0.02 + 0.01 * (p_level - coalesce(p_need, 0)) + coalesce(p_exc, 0), 0.60)$b$);
select pg_temp.patch('public.craft_fail_chance(integer,integer,numeric)'::regprocedure,
  $a$(1 - least(0.40, greatest(0, coalesce(p_safe, 0))))$a$, $b$(1 - public.soft_up(greatest(0, coalesce(p_safe, 0)), 0.40))$b$);
select pg_temp.patch('public.craft_quality_bonus(uuid,text,integer)'::regprocedure,
  $a$least(1.5, (p ->> 'base')::numeric + least(0.30, 0.01 * greatest(0, (p ->> 'level')::int - coalesce(p_need, 0))))$a$,
  $b$public.soft_log((p ->> 'base')::numeric + public.soft_log(0.01 * greatest(0, (p ->> 'level')::int - coalesce(p_need, 0)), 0.30), 1.5)$b$);
select pg_temp.patch('public.craft_untaxed(text,integer)'::regprocedure,
  $a$ps := least(0.5, public.train_bonus(c.id, 'craft_save', r.prof));$a$, $b$ps := public.soft_up(public.train_bonus(c.id, 'craft_save', r.prof), 0.5);$b$);
select pg_temp.patch('public.gather_gem_chance(integer)'::regprocedure,
  $a$least(0.5, 0.15 + 0.01 * greatest(0, coalesce(p_tool, 0)))$a$, $b$public.soft_up(0.15 + 0.01 * greatest(0, coalesce(p_tool, 0)), 0.5)$b$);
select pg_temp.patch('public.gather_tool_extra(integer)'::regprocedure,
  $a$least(0.9, 0.12 * greatest(0, coalesce(p_tool, 0)))$a$, $b$public.soft_up(0.12 * greatest(0, coalesce(p_tool, 0)), 0.9)$b$);
select pg_temp.patch('public.craft_aim_chance(integer,integer)'::regprocedure,
  $a$round(least(0.85, power(0.45, p_steps) * (1 + 0.02 * greatest(0, coalesce(p_above, 0)))), 4)$a$,
  $b$round(public.soft_up(power(0.45, p_steps) * (1 + 0.02 * greatest(0, coalesce(p_above, 0))), 0.85), 4)$b$);
select pg_temp.patch('public.rune_refine_cost(uuid,integer,integer)'::regprocedure,
  $a$(1 - least(0.4, 0.005 * public.prof_level(cid, 'runecrafting')))$a$,
  $b$(1 - public.soft_up(0.005 * public.prof_level(cid, 'runecrafting'), 0.4))$b$);
