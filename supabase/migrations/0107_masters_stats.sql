-- 0107 (v0.15.9): Class Master training, a Master for every profession, and the new combat stats.
-- Re-runnable. Arsen's asks: Class Masters with upgradeable features tied to subclasses and
-- masteries; an NPC Master for every gathering and crafting profession with learnable perks; paid
-- training whose bonuses unlock at requirements; critical damage shown; spell damage and skill
-- damage as separate stats; three cooldown reductions (magic, skill, global); Auto-Battle speed.
--
-- * trainings: one catalog for both kinds of Master. A training has ranks; each rank costs gold
--   (base x 1.8 per rank) and needs a hero level (class) or a profession level (profession).
--   Class training only works while you are of that class (and subclass, where it names one).
-- * Class effects ride on perk_bonus(), so any existing effect key works, plus:
--   mastery (multiplies the good side of one mastery or of all of them), spell_dmg, skill_dmg,
--   cdr, cdr_magic, cdr_skill. Cooldown reduction is capped at 50% and never takes a cooldown
--   below 1 turn; a fractional turn is rolled.
-- * Profession effects are per profession: prof_xp, gather_speed, gather_extra (this migration),
--   craft_safe, craft_exc, craft_save, craft_speed (used by the crafting rework that follows).
-- Every number is a first guess.

create table if not exists public.trainings (
  id        text primary key,
  master    text not null,                 -- class id or proficiency id
  kind      text not null check (kind in ('class', 'prof')),
  name      text not null,
  blurb     text not null,
  effect    text not null,
  per_rank  numeric not null,
  max_rank  int not null default 5,
  cost      int not null,
  req_level int not null default 1,
  req_step  int not null default 0,
  role      text references public.class_roles(id) on delete cascade,
  mastery   text references public.masteries(id) on delete cascade,
  sort      int not null default 0
);
alter table public.trainings enable row level security;
drop policy if exists "content is public" on public.trainings;
create policy "content is public" on public.trainings for select using (true);
grant select on public.trainings to anon, authenticated;

create table if not exists public.character_trainings (
  character_id uuid not null references public.characters(id) on delete cascade,
  training_id  text not null references public.trainings(id) on delete cascade,
  rank         int  not null check (rank > 0),
  primary key (character_id, training_id)
);
alter table public.character_trainings enable row level security;   -- read through get_my_state()

create or replace function public.training_cost(p_base int, p_rank int) returns int language sql immutable as $$
  select round(p_base * power(1.8, greatest(0, p_rank - 1)))::int
$$;

-- Sum of a training effect. Class training counts only for the class (and subclass) it belongs to.
create or replace function public.train_bonus(cid uuid, eff text, p_prof text default null) returns numeric
language sql stable security definer set search_path = public as $$
  select coalesce(sum(ct.rank * t.per_rank), 0)
    from public.character_trainings ct
    join public.trainings t on t.id = ct.training_id
    join public.characters c on c.id = ct.character_id
   where ct.character_id = cid and t.effect = eff and t.mastery is null
     and ((t.kind = 'prof' and t.master = p_prof)
       or (t.kind = 'class' and p_prof is null and t.master = c.class and (t.role is null or t.role = c.role)))
$$;

create or replace function public.mastery_boost(cid uuid, p_mastery text) returns numeric
language sql stable security definer set search_path = public as $$
  select coalesce(sum(ct.rank * t.per_rank), 0)
    from public.character_trainings ct
    join public.trainings t on t.id = ct.training_id
    join public.characters c on c.id = ct.character_id
   where ct.character_id = cid and t.kind = 'class' and t.master = c.class and (t.role is null or t.role = c.role)
     and ((t.effect = 'mastery' and t.mastery is null) or t.mastery = p_mastery)
$$;

create or replace function public.perk_bonus_v0110(cid uuid, eff text) returns numeric
language sql stable security definer set search_path = public as $$
  select coalesce((select sum(cp.rank * p.per_rank)
                     from public.character_perks cp join public.perks p on p.id = cp.perk_id
                    where cp.character_id = cid and p.effect = eff), 0)
       -- v0159: Class Master training sharpens the good side of a mastery
       + coalesce((select sum((m.effects ->> eff)::numeric
                              * case when (m.effects ->> eff)::numeric > 0 then 1 + public.mastery_boost(cid, m.id) else 1 end)
                     from public.character_masteries cm join public.masteries m on m.id = cm.mastery_id
                    where cm.character_id = cid and m.effects ? eff), 0)
       + coalesce((select sum((i.curse -> 'fx' ->> eff)::numeric)
                     from public.inventory i
                    where i.character_id = cid and i.curse is not null and i.equip_slot is not null
                      and coalesce(i.durability, 1) > 0 and i.curse -> 'fx' ? eff), 0)
       + public.train_bonus(cid, eff)
$$;

-- The stats that live outside the classic sheet: what skills add and how fast they come back.
create or replace function public.combat_extra(cid uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'spell_dmg', least(1.0, public.perk_bonus(cid, 'spell_dmg') + public.gear_fx(cid, 'spell_dmg')),
    'skill_dmg', least(1.0, public.perk_bonus(cid, 'skill_dmg') + public.gear_fx(cid, 'skill_dmg')),
    'cdr',       least(0.5, public.perk_bonus(cid, 'cdr') + public.gear_fx(cid, 'cdr')),
    'cdr_magic', least(0.5, public.perk_bonus(cid, 'cdr_magic') + public.gear_fx(cid, 'cdr_magic')),
    'cdr_skill', least(0.5, public.perk_bonus(cid, 'cdr_skill') + public.gear_fx(cid, 'cdr_skill')))
$$;

-- The cooldown a skill goes on after use.
create or replace function public.skill_cd_after(b public.battles, sk public.skills) returns int
language plpgsql volatile as $$
declare r numeric; v numeric;
begin
  if sk.cooldown <= 0 then return sk.cooldown; end if;
  r := least(0.5, public.hn(b, 'cdr') + case sk.kind when 'magic' then public.hn(b, 'cdr_magic')
                                                     when 'physical' then public.hn(b, 'cdr_skill')
                                                     else greatest(public.hn(b, 'cdr_magic'), public.hn(b, 'cdr_skill')) end);
  if r <= 0 then return sk.cooldown; end if;
  v := sk.cooldown * (1 - r);
  return greatest(1, floor(v)::int + (random() < v - floor(v))::int);
end $$;

create function pg_temp.patch(fn regprocedure, a text, b text, p_all boolean default false) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn); n int;
begin
  if position(b in src) > 0 then return; end if;          -- already patched
  n := (length(src) - length(replace(src, a, ''))) / length(a);
  if n < 1 or (n <> 1 and not p_all) then raise exception 'patch: % contains the anchor % times: %', fn, n, a; end if;
  execute replace(src, a, b);
end $$;

select pg_temp.patch('public.battle_new(uuid, text, text, timestamptz, boolean)'::regprocedure,
  '''max_mana'', st.max_mana);',
  '''max_mana'', st.max_mana) || public.combat_extra(cid) /* v0159 */;');
select pg_temp.patch('public.battle_use_skill_core(public.battles, public.skills)'::regprocedure,
  'else coalesce((b.hero ->> ''skill_power'')::numeric, 1) end;',
  'else coalesce((b.hero ->> ''skill_power'')::numeric, 1) end;
  pw := pw * (1 + case sk.kind when ''magic'' then public.hn(b, ''spell_dmg'') when ''physical'' then public.hn(b, ''skill_dmg'') else 0 end);   -- v0159');
select pg_temp.patch('public.battle_use_skill_core(public.battles, public.skills)'::regprocedure,
  'jsonb_build_object(sk.id, sk.cooldown);',
  'jsonb_build_object(sk.id, public.skill_cd_after(b, sk));');

-- Profession training: study, speed and extra finds.
select pg_temp.patch('public.prof_gain(uuid, text, integer)'::regprocedure,
  '  if p_prof is null or p_xp <= 0 then return; end if;',
  '  if p_prof is null or p_xp <= 0 then return; end if;
  p_xp := round(p_xp * (1 + public.train_bonus(cid, ''prof_xp'', p_prof)))::int;   -- v0159');

create or replace function public.gather_time_for(cid uuid, p_prof text, p_tier int, p_prof_level int, p_tool int) returns numeric
language sql stable security definer set search_path = public as $$
  select greatest(4, round(public.gather_time(p_tier, p_prof_level, p_tool) / (1 + public.train_bonus(cid, 'gather_speed', p_prof)), 1))
$$;
select pg_temp.patch('public.gather_finish(uuid)'::regprocedure,
  'public.gather_time(tier, pl, tt)', 'public.gather_time_for(cid, pr, tier, pl, tt)', true);
select pg_temp.patch('public.gather_finish(uuid)'::regprocedure,
  '+ (random() < public.gather_tool_extra(tt))::int;',
  '+ (random() < public.gather_tool_extra(tt))::int
             + (random() < public.train_bonus(cid, ''gather_extra'', pr))::int;');
select pg_temp.patch('public.gather_begin(uuid, timestamptz)'::regprocedure,
  'public.gather_time(z.gather_tier, public.prof_level(cid, public.gather_prof(z.gather)), tt)',
  'public.gather_time_for(cid, public.gather_prof(z.gather), z.gather_tier, public.prof_level(cid, public.gather_prof(z.gather)), tt)');
select pg_temp.patch('public.gather_info(uuid, text, integer)'::regprocedure,
  'secs := public.gather_time(p_tier, pl, tt);',
  'secs := public.gather_time_for(cid, public.gather_prof(p_gather), p_tier, pl, tt);');
select pg_temp.patch('public.gather_info(uuid, text, integer)'::regprocedure,
  '+ public.gather_tool_extra(tt);',
  '+ public.gather_tool_extra(tt) + public.train_bonus(cid, ''gather_extra'', public.gather_prof(p_gather));');
select pg_temp.patch('public.gather_info(uuid, text, integer)'::regprocedure,
  '''yield_avg'', round(avg, 2),',
  '''yield_avg'', round(avg, 2), ''speed_master'', public.train_bonus(cid, ''gather_speed'', public.gather_prof(p_gather)),
    ''extra_master'', public.train_bonus(cid, ''gather_extra'', public.gather_prof(p_gather)),
    ''xp_master'', public.train_bonus(cid, ''prof_xp'', public.gather_prof(p_gather)),');
select pg_temp.patch('public.battle_material_drop()'::regprocedure,
  '+ 0.02 * public.tool_tier(new.character_id, ''skinknife'')',
  '+ 0.02 * public.tool_tier(new.character_id, ''skinknife'') + public.train_bonus(new.character_id, ''gather_extra'', ''skinning'')');

-- ---------------------------------------------------------------------------
-- The Masters stand in the Hall of Masters
-- ---------------------------------------------------------------------------
alter table public.city_spots drop constraint if exists city_spots_kind_check;
alter table public.city_spots add constraint city_spots_kind_check check (kind in
  ('gate', 'quests', 'apothecary', 'smith', 'auction', 'trainer', 'guild', 'stable', 'shop', 'craft', 'tavern', 'junk', 'master'));

insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort)
select 'hm_master_' || v.prof, 'hearthmoor', v.title, 'master', v.prof, 'class_hall', v.x, v.y, v.blurb, 30 + v.n
from (values
  (1,  'mining',         'Master Miner',         21, -15, 'Dorn Blackseam has been underground longer than most people have been alive.'),
  (2,  'woodcutting',    'Master Woodcutter',    24, -16, 'Elka Ashbough can tell you what a tree will do before the axe touches it.'),
  (3,  'herbalism',      'Master Herbalist',     27, -15, 'Fennick Greenthumb talks to his seedlings. They do well on it.'),
  (4,  'skinning',       'Master Skinner',       30, -16, 'Hale Rawhide wastes nothing and expects the same of you.'),
  (5,  'smithing',       'Master Smith',         33, -15, 'Hedda Ironvow tests every blade on her own anvil, and most of them fail.'),
  (6,  'woodworking',    'Master Woodworker',    36, -16, 'Tobin Fairgrain bends yew the way other people fold paper.'),
  (7,  'leatherworking', 'Master Leatherworker', 21, -19, 'Marta Stitchwell has never dropped a stitch, or forgiven one.'),
  (8,  'tailoring',      'Master Tailor',        24, -20, 'Ines Silkmere dresses arcanists and argues with all of them.'),
  (9,  'gemcutting',     'Master Gemcutter',     27, -19, 'Oswin Facet works with a loupe in one eye and a grudge in the other.'),
  (10, 'enchanting',     'Master Enchanter',     30, -20, 'Velra Glimmerquill writes on steel with a pen that is not there.'),
  (11, 'alchemy',        'Master Alchemist',     33, -19, 'Piet Coppervat has both eyebrows again and is proud of it.'),
  (12, 'runecrafting',   'Master Runecrafter',   36, -20, 'Runa Stonescript carves slowly, once, and never twice.')
) as v(n, prof, title, x, y, blurb)
on conflict (id) do update set name = excluded.name, blurb = excluded.blurb, kind = excluded.kind, npc = excluded.npc, area = excluded.area;

-- ---------------------------------------------------------------------------
-- The catalog
-- ---------------------------------------------------------------------------
-- Class Masters: seven drills for the whole class, one per subclass, one study per class mastery.
insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort)
select c.id || '_' || t.key, c.id, 'class', t.name, t.blurb,
       case t.key when 'power' then case when c.caster then 'spell_dmg' else 'skill_dmg' end
                  when 'tempo' then case when c.caster then 'cdr_magic' else 'cdr_skill' end else t.effect end,
       t.per_rank, 5, t.cost, t.req_level, t.req_step, null, null, t.sort
from (values ('warden', false), ('ranger', false), ('monk', false), ('arcanist', true), ('priest', true)) as c(id, caster),
     (values
  ('mastery', 'Mastery Focus',   'Every mastery you wear gives more: its bonuses grow, its drawbacks do not.', 'mastery',    0.04, 500, 10, 5, 1),
  ('power',   'Signature Drills','Your class abilities hit harder: spell damage for casters, skill damage for the rest.', '',  0.02, 300, 5, 4, 2),
  ('tempo',   'Practised Forms', 'Your class abilities come back sooner: magic cooldowns for casters, skill cooldowns for the rest.', '', 0.02, 400, 8, 5, 3),
  ('flow',    'Battle Tempo',    'Every cooldown of every kind is shorter.',                                'cdr',        0.01, 600, 20, 5, 4),
  ('edge',    'Killing Edge',    'Critical hits deal more damage.',                                         'crit_dmg',   0.04, 350, 6, 5, 5),
  ('grit',    'Hard Lessons',    'More health, the kind you only get from being knocked down in training.', 'hp_pct',     0.01, 300, 5, 5, 6),
  ('routine', 'Field Routine',   'Auto-Battle finds the next monster sooner, and you walk faster.',         'hunt_speed', 0.01, 400, 12, 5, 7)
     ) as t(key, name, blurb, effect, per_rank, cost, req_level, req_step, sort)
on conflict (id) do update set name = excluded.name, blurb = excluded.blurb, effect = excluded.effect, per_rank = excluded.per_rank,
  max_rank = excluded.max_rank, cost = excluded.cost, req_level = excluded.req_level, req_step = excluded.req_step, sort = excluded.sort;

insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort)
select r.class || '_role_' || r.id, r.class, 'class', v.name, v.blurb, v.effect, v.per_rank, 5, 450, 10, 4, r.id, null, 10 + r.sort
from public.class_roles r join (values
  ('guardian',     'Wall of the Vale',   'Guardian only. More armor.',                       'def_pct',   0.02),
  ('warlord',      'Warlord''s Reach',   'Warlord only. More skill damage.',                 'skill_dmg', 0.03),
  ('elementalist', 'Elemental Surge',    'Elementalist only. More spell damage.',            'spell_dmg', 0.03),
  ('occultist',    'Lingering Words',    'Occultist only. Shorter magic cooldowns.',         'cdr_magic', 0.03),
  ('striker',      'Open Hand',          'Striker only. More skill damage.',                 'skill_dmg', 0.03),
  ('sage',         'Still Water',        'Sage only. Every cooldown is shorter.',            'cdr',       0.02),
  ('shepherd',     'Ready Blessing',     'Shepherd only. Shorter magic cooldowns.',          'cdr_magic', 0.03),
  ('purifier',     'Searing Verse',      'Purifier only. More spell damage.',                'spell_dmg', 0.03),
  ('marksman',     'Steady Breath',      'Marksman only. Critical hits deal more damage.',   'crit_dmg',  0.05),
  ('stalker',      'Second Wind',        'Stalker only. Shorter skill cooldowns.',           'cdr_skill', 0.03)
) as v(role, name, blurb, effect, per_rank) on v.role = r.id
on conflict (id) do update set name = excluded.name, blurb = excluded.blurb, effect = excluded.effect, per_rank = excluded.per_rank,
  cost = excluded.cost, req_level = excluded.req_level, req_step = excluded.req_step, role = excluded.role, sort = excluded.sort;

insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort)
select 'study_' || m.id, m.class, 'class', 'Study: ' || m.name,
       format('The bonuses of the %s mastery grow while you wear it.', m.name), 'mastery_one', 0.10, 3, 400, 12, 6, null, m.id, 20 + m.sort
  from public.masteries m where m.subclass is null and m.class <> 'wanderer'
on conflict (id) do update set name = excluded.name, blurb = excluded.blurb, per_rank = excluded.per_rank, max_rank = excluded.max_rank,
  cost = excluded.cost, req_level = excluded.req_level, req_step = excluded.req_step, mastery = excluded.mastery, sort = excluded.sort;

-- Profession Masters.
insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, role, mastery, sort)
select p.id || '_' || t.key, p.id, 'prof', t.name, t.blurb, t.effect, t.per_rank, 5, t.cost, t.req_level, t.req_step, null, null, t.sort
from public.proficiencies p join (values
  ('gathering', 'speed', 'Swift Hands',  'Each gathering attempt takes less time.',                                   'gather_speed', 0.04, 150, 5, 10, 1),
  ('gathering', 'extra', 'Rich Finds',   'A chance of one more unit from every find.',                                'gather_extra', 0.03, 200, 10, 10, 2),
  ('gathering', 'xp',    'Keen Study',   'You learn this profession faster.',                                         'prof_xp',      0.05, 100, 1, 8, 3),
  ('crafting',  'safe',  'Steady Hands', 'Work above your skill fails less often.',                                   'craft_safe',   0.08, 150, 5, 10, 1),
  ('crafting',  'exc',   'Masterwork',   'A better chance that what you make comes out exceptional.',                 'craft_exc',    0.02, 250, 10, 10, 2),
  ('crafting',  'save',  'Thrift',       'A chance that a piece of work gives its materials back.',                   'craft_save',   0.03, 200, 8, 10, 3),
  ('crafting',  'speed', 'Quick Work',   'Each piece of work takes less time at the bench.',                          'craft_speed',  0.06, 150, 5, 10, 4),
  ('crafting',  'xp',    'Keen Study',   'You learn this profession faster.',                                         'prof_xp',      0.05, 100, 1, 8, 5)
) as t(pkind, key, name, blurb, effect, per_rank, cost, req_level, req_step, sort) on t.pkind = p.kind
where not (p.id = 'skinning' and t.key = 'speed')
on conflict (id) do update set name = excluded.name, blurb = excluded.blurb, effect = excluded.effect, per_rank = excluded.per_rank,
  cost = excluded.cost, req_level = excluded.req_level, req_step = excluded.req_step, sort = excluded.sort;
update public.trainings set name = 'Clean Cuts', blurb = 'A better chance to take a hide from what you kill.' where id = 'skinning_extra';

-- ---------------------------------------------------------------------------
-- Training
-- ---------------------------------------------------------------------------
create or replace function public.train(p_id text) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; t public.trainings; r int; need int; price int; have int;
begin
  select * into t from public.trainings where id = p_id;
  if t.id is null then raise exception 'No Master teaches that'; end if;
  c := public.city_require(case when t.kind = 'class' then 'trainer' else 'master' end, t.master);
  select rank into r from public.character_trainings where character_id = c.id and training_id = t.id;
  r := coalesce(r, 0);
  if r >= t.max_rank then raise exception 'There is nothing more to learn of %', t.name; end if;
  need := t.req_level + t.req_step * r;
  if t.kind = 'class' then
    if c.class is distinct from t.master then raise exception 'Only % train here', public.class_name(t.master) || 's'; end if;
    if t.role is not null and c.role is distinct from t.role then
      raise exception '% is taught to the % subclass only', t.name, (select name from public.class_roles where id = t.role);
    end if;
    if c.level < need then raise exception 'Rank % of % needs level % (you are level %)', r + 1, t.name, need, c.level; end if;
  else
    have := public.prof_level(c.id, t.master);
    if have < need then
      raise exception 'Rank % of % needs % % (you have %)', r + 1, t.name, (select name from public.proficiencies where id = t.master), need, have;
    end if;
  end if;
  price := public.training_cost(t.cost, r + 1);
  if c.gold < price then raise exception 'The lesson costs % gold. You have %', price, c.gold; end if;
  perform public.set_hp(c.id, public.current_hp(c.id));
  update public.characters set gold = gold - price where id = c.id;
  insert into public.character_trainings (character_id, training_id, rank) values (c.id, t.id, 1)
  on conflict (character_id, training_id) do update set rank = character_trainings.rank + 1;
  perform public.write_log(c.id, 'level', format('Training: %s is now rank %s of %s (%s gold).', t.name, r + 1, t.max_rank, price));
  return json_build_object('id', t.id, 'rank', r + 1, 'paid', price);
end $$;
revoke all on function public.train(text) from public, anon;
grant execute on function public.train(text) to authenticated;

-- What the profession side of the stats panel shows.
create or replace function public.profession_sheet() returns json
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; out jsonb := '{}'::jsonb; g text; tier int; pl int;
begin
  c := public.my_character();
  if c.id is null then return null; end if;
  foreach g in array array['mine', 'forest', 'herbs'] loop
    pl := public.prof_level(c.id, public.gather_prof(g));
    select coalesce(max(x), 1) into tier from generate_series(1, 6) x where public.prof_need(x) <= pl;
    out := out || jsonb_build_object(g, public.gather_info(c.id, g, tier));
  end loop;
  return jsonb_build_object(
    'gather', out,
    'res_cap', public.res_cap(c.id), 'res_used', public.res_used(c.id),
    'skin_chance', least(1, 0.35 + 0.003 * public.prof_level(c.id, 'skinning') + 0.02 * public.tool_tier(c.id, 'skinknife')
                            + public.train_bonus(c.id, 'gather_extra', 'skinning')),
    'bonus', coalesce((select jsonb_object_agg(master, fx) from (
                select t.master, jsonb_object_agg(t.effect, ct.rank * t.per_rank) fx
                  from public.character_trainings ct join public.trainings t on t.id = ct.training_id
                 where ct.character_id = c.id and t.kind = 'prof' group by t.master) s), '{}'::jsonb))::json;
end $$;
revoke all on function public.profession_sheet() from public, anon;
grant execute on function public.profession_sheet() to authenticated;

-- State: the extra combat stats and the ranks you hold.
do $$
begin
  if not exists (select 1 from pg_proc where pronamespace = 'public'::regnamespace and proname = 'get_my_state_v0158') then
    alter function public.get_my_state() rename to get_my_state_v0158;
  end if;
end $$;
create or replace function public.get_my_state() returns json
language plpgsql stable security definer set search_path = public as $$
declare s jsonb; cid uuid;
begin
  s := public.get_my_state_v0158()::jsonb;
  if s is null then return null; end if;
  cid := (s -> 'character' ->> 'id')::uuid;
  return (s || jsonb_build_object(
    'sheet', public.combat_extra(cid) || jsonb_build_object(
      'crit_mult', 2 + coalesce((s -> 'perk_effects' ->> 'crit_dmg')::numeric, 0),
      'auto_speed', coalesce((s -> 'perk_effects' ->> 'hunt_speed')::numeric, 0)),
    'trainings', coalesce((select jsonb_object_agg(training_id, rank) from public.character_trainings where character_id = cid), '{}'::jsonb)))::json;
end $$;
revoke all on function public.get_my_state() from public, anon;
grant execute on function public.get_my_state() to authenticated;
revoke all on function public.get_my_state_v0158() from public, anon, authenticated;

do $$
declare f text;
begin
  foreach f in array array['training_cost(int, int)', 'train_bonus(uuid, text, text)', 'mastery_boost(uuid, text)', 'combat_extra(uuid)',
    'skill_cd_after(public.battles, public.skills)', 'gather_time_for(uuid, text, int, int, int)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
  end loop;
end $$;
