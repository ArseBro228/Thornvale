-- v0.18.7: Skill rework. Tags on every skill, sockets, and 16 Sigils that change how a skill behaves.
--
-- * skills.tags: the same tags as the Thornweb (Melee, Spell, Fire, Summon, Song, Party...), worked out
--   from each skill's numbers by skill_tags() and kept fresh by a trigger.
-- * Sockets: every learned skill has 1 socket at level 10, 2 at 20, 3 at 35 (guesses).
-- * Sigils: owning a diamond Sigil node on the web unlocks that Sigil. Put it in a socket of any skill
--   it fits (character_skills.sigils, set_skill_sigils). battle_skills() and pvp_skills() hand fights
--   the skill with its Sigils applied, so hunts, Auto-Battle, the ring and sieges all see the same thing.
--   A Sigil whose node you no longer own simply does nothing.
-- * Cleanup: damage skills far below others of their level and cooldown are lifted to a floor.
-- Re-runnable.

-- ---------------------------------------------------------------------------
-- 1. Tags
-- ---------------------------------------------------------------------------
alter table public.skills add column if not exists tags text[] not null default '{}';

create or replace function public.skill_tags(s public.skills) returns text[]
language sql stable set search_path = public as $$
  select array_remove(array[
    case when s.kind = 'magic' then 'Spell' end,
    case when s.kind = 'physical' and s.summon is null and (s.mult > 0 or s.dot_turns > 0) then
      case when coalesce(s.class, (select x.class from public.subclasses x where x.id = s.subclass),
                         (select r.class from public.class_roles r where r.id = s.role)) = 'ranger'
                  or s.name ~* '(shot|arrow|volley|bolt|quiver|bow)' then 'Ranged' else 'Melee' end end,
    case when s.summon is not null then 'Summon' end,
    case when s.fx ? 'song' or s.fx ? 'finale' then 'Song' end,
    case when s.party then 'Party' end,
    case when s.mult > 0 or s.dot_turns > 0 or s.summon is not null then initcap(s.dmg_type) end,
    case when s.heal_pct > 0 or s.drain_pct > 0 or s.fx ? 'hot' then 'Life' end,
    case when s.heal_pct > 0 or s.fx ? 'hot' then 'Recovery' end,
    case when s.shield_pct > 0 or s.guard then 'Block' end,
    case when s.buff_k = 'ward' then 'Resist' end,
    case when s.mana_pct > 0 then 'Mana' end,
    case when s.crit or s.buff_k in ('crit', 'atk') then 'Crit' end,
    case when s.mult = 0 and s.summon is null and (s.weak_turns > 0 or s.stun) then 'Dodge' end
  ], null)
$$;

create or replace function public.skills_tags_trg() returns trigger
language plpgsql set search_path = public as $$
begin
  new.tags := public.skill_tags(new);
  return new;
end $$;
drop trigger if exists skills_tags on public.skills;
create trigger skills_tags before insert or update on public.skills
  for each row execute function public.skills_tags_trg();

-- ---------------------------------------------------------------------------
-- 2. Cleanup: lift the weakest damage skills (never lowers anything, so re-running changes nothing).
--    Power = mult x hits (+ damage over time) per turn of cooldown, compared with the median of skills
--    in the same 5-level band and the same short / long cooldown group. Anything under 60% of that is
--    raised to 70%.
-- ---------------------------------------------------------------------------
with d as (
  select id, min_level, cooldown, greatest(hits, 1) h,
         (mult * greatest(hits, 1) + dot_pct * dot_turns) / greatest(cooldown, 1) pw
    from public.skills where mult > 0 and summon is null
), m as (
  select width_bucket(min_level, 0, 45, 9) lb, cooldown >= 4 cdb,
         percentile_cont(.5) within group (order by pw)::numeric med
    from d group by 1, 2
), w as (
  select d.id, d.h, d.cooldown, m.med * .7 - d.pw gap
    from d join m on m.lb = width_bucket(d.min_level, 0, 45, 9) and m.cdb = (d.cooldown >= 4)
   where d.pw < m.med * .6
)
update public.skills s set mult = round(s.mult + w.gap * greatest(w.cooldown, 1) / w.h, 2)
  from w where w.id = s.id;

-- Fills tags on every existing row (the trigger does the work).
update public.skills set tags = public.skill_tags(skills) where tags is distinct from public.skill_tags(skills);

-- ---------------------------------------------------------------------------
-- 3. Sigils
-- ---------------------------------------------------------------------------
alter table public.character_skills add column if not exists sigils text[] not null default '{}';

create table if not exists public.sigils (
  id text primary key,
  name text not null,
  fits text not null,
  description text not null,
  brand boolean not null default false,
  sort int not null default 0
);
alter table public.sigils enable row level security;
drop policy if exists "sigils are public" on public.sigils;
create policy "sigils are public" on public.sigils for select using (true);
grant select on public.sigils to anon, authenticated;

insert into public.sigils (id, name, fits, description, brand, sort) values
  ('bulwark', 'Bulwark Sigil', 'Melee, Block or Armor skills', 'The skill also shields you for 8% of your max health.', false, 1),
  ('rot', 'Rot Sigil', 'Poison or Summon skills', 'Damage skills leave the foe rotting for 3 turns (20% of your attack each turn). Summons deal poison damage and are 15% stronger.', false, 2),
  ('hex', 'Hex Sigil', 'Shadow or Spell damage skills', 'The skill weakens the foe by 10% for 2 turns; if it already weakens, that lasts 2 turns longer.', false, 3),
  ('overcharge', 'Overcharge Sigil', 'Spells', '+35% power (damage, healing and shields), but the skill costs 50% more mana.', false, 4),
  ('chorus', 'Chorus Sigil', 'Song, buff, healing or shield skills', 'Its healing, shields and buffs reach your whole party, and buffs last 1 turn longer.', false, 5),
  ('split', 'Split Sigil', 'Melee or Ranged damage skills', 'The skill hits twice as many times at 60% power each.', false, 6),
  ('swift', 'Swift Sigil', 'Any skill with a cooldown of 2 or more', 'Cooldown 1 turn shorter, power 15% lower.', false, 7),
  ('leech', 'Leech Sigil', 'Melee or Shadow damage skills', '10% of the damage the skill deals comes back as health.', false, 8),
  ('stone', 'Brand of Stone', 'Damage skills', 'The skill deals physical damage instead of its own type.', true, 9),
  ('venom', 'Venom Sigil', 'Damage skills', 'The skill deals poison damage instead of its own type.', true, 10),
  ('frost', 'Brand of Frost', 'Damage skills', 'The skill deals frost damage and chills the foe (10% weaker for 2 turns) if it does not weaken already.', true, 11),
  ('arcana', 'Brand of Arcana', 'Damage skills', 'The skill deals arcane damage instead of its own type.', true, 12),
  ('storm', 'Storm Sigil', 'Damage skills', 'The skill deals lightning damage and stuns the foe, but its cooldown is 2 turns longer.', true, 13),
  ('ember', 'Ember Sigil', 'Damage skills', 'The skill deals fire damage and sets the foe burning for 2 turns (15% of your attack) if it has no damage over time already.', true, 14),
  ('echo', 'Echo Sigil', 'Damage skills', 'The skill strikes one more time at 40% of a hit''s power. Cooldown 1 turn longer.', false, 15),
  ('mending', 'Mending Sigil', 'Healing or shield skills', 'Heals 20% more and also shields you for 5% of your max health.', false, 16)
on conflict (id) do update set name = excluded.name, fits = excluded.fits, description = excluded.description,
  brand = excluded.brand, sort = excluded.sort;

-- The web's Sigil nodes say what they unlock.
update public.perks p set rule = 'Unlocks the ' || g.name || ' for your skills (' || g.fits || '): ' || g.description
  from public.sigils g where p.sigil = g.id;

create or replace function public.skill_sockets(lvl int) returns int
language sql immutable as $$
  select case when lvl >= 35 then 3 when lvl >= 20 then 2 when lvl >= 10 then 1 else 0 end
$$;

create or replace function public.sigils_owned(cid uuid) returns text[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(p.sigil order by p.sigil), '{}') from public.character_perks cp
    join public.perks p on p.id = cp.perk_id where cp.character_id = cid and p.sigil is not null
$$;

create or replace function public.sigil_fits(g text, s public.skills) returns boolean
language sql immutable set search_path = public as $$
  select case g
    when 'bulwark' then s.tags && array['Melee', 'Block', 'Armor']
    when 'rot' then (s.summon is not null) or (s.mult > 0 and 'Poison' = any(s.tags))
    when 'hex' then s.mult > 0 and s.summon is null and s.tags && array['Shadow', 'Spell']
    when 'overcharge' then s.kind = 'magic'
    when 'chorus' then s.buff_k is not null or s.heal_pct > 0 or s.shield_pct > 0 or 'Song' = any(s.tags)
    when 'split' then s.mult > 0 and s.summon is null and s.tags && array['Melee', 'Ranged']
    when 'swift' then s.cooldown >= 2
    when 'leech' then s.mult > 0 and s.summon is null and s.tags && array['Melee', 'Shadow']
    when 'mending' then s.heal_pct > 0 or s.shield_pct > 0
    when 'stone' then s.mult > 0 and s.summon is null
    when 'venom' then s.mult > 0 and s.summon is null
    when 'frost' then s.mult > 0 and s.summon is null
    when 'arcana' then s.mult > 0 and s.summon is null
    when 'storm' then s.mult > 0 and s.summon is null
    when 'ember' then s.mult > 0 and s.summon is null
    when 'echo' then s.mult > 0 and s.summon is null
    else false end
$$;

-- The skill as a fight sees it: Sigils in order, only those you own, only as many as your sockets,
-- only one Brand (element change) per skill.
create or replace function public.skill_sigiled(s public.skills, sig text[], owned text[], lvl int) returns public.skills
language plpgsql immutable set search_path = public as $$
declare r public.skills := s; g text; n int := 0; branded boolean := false; h int;
begin
  if sig is null or cardinality(sig) = 0 then return r; end if;
  foreach g in array sig loop
    exit when n >= public.skill_sockets(lvl);
    n := n + 1;
    continue when not (g = any(owned)) or not public.sigil_fits(g, s);
    if g in ('stone', 'venom', 'frost', 'arcana', 'storm', 'ember') then
      continue when branded;
      branded := true;
    end if;
    case g
      when 'bulwark' then r.shield_pct := r.shield_pct + 0.08;
      when 'rot' then
        if r.summon is not null then r.dmg_type := 'poison'; r.dot_pct := round(r.dot_pct * 1.15, 4);
        else r.dot_pct := greatest(r.dot_pct, 0.20); r.dot_turns := greatest(r.dot_turns, 3); end if;
      when 'hex' then
        if r.weak_turns > 0 then r.weak_turns := r.weak_turns + 2;
        else r.weak_pct := 0.10; r.weak_turns := 2; end if;
      when 'overcharge' then
        r.mult := round(r.mult * 1.35, 4); r.heal_pct := round(r.heal_pct * 1.35, 4);
        r.shield_pct := round(r.shield_pct * 1.35, 4); r.mana := ceil(greatest(r.mana, 10) * 1.5)::int;
      when 'chorus' then
        r.party := true; if r.buff_k is not null then r.buff_turns := r.buff_turns + 1; end if;
      when 'split' then r.hits := greatest(r.hits, 1) * 2; r.mult := round(r.mult * 0.6, 4);
      when 'swift' then
        r.cooldown := greatest(1, r.cooldown - 1); r.mult := round(r.mult * 0.85, 4);
        r.heal_pct := round(r.heal_pct * 0.85, 4); r.shield_pct := round(r.shield_pct * 0.85, 4);
        r.dot_pct := round(r.dot_pct * 0.85, 4);
      when 'leech' then r.drain_pct := r.drain_pct + 0.10;
      when 'stone' then r.dmg_type := 'physical';
      when 'venom' then r.dmg_type := 'poison';
      when 'arcana' then r.dmg_type := 'arcane';
      when 'frost' then
        r.dmg_type := 'frost';
        if r.weak_turns = 0 then r.weak_pct := 0.10; r.weak_turns := 2; end if;
      when 'storm' then r.dmg_type := 'lightning'; r.stun := true; r.cooldown := r.cooldown + 2;
      when 'ember' then
        r.dmg_type := 'fire';
        if r.dot_turns = 0 then r.dot_pct := 0.15; r.dot_turns := 2; end if;
      when 'echo' then
        h := greatest(r.hits, 1);
        r.mult := round(r.mult * (h + 0.4) / (h + 1), 4); r.hits := h + 1; r.cooldown := r.cooldown + 1;
      when 'mending' then r.heal_pct := round(r.heal_pct * 1.2, 4); r.shield_pct := r.shield_pct + 0.05;
      else null;
    end case;
  end loop;
  return r;
end $$;

-- Fights read skills only through these two.
create or replace function public.battle_skills(b public.battles) returns setof public.skills
language sql stable security definer set search_path = public as $$
  select k.* from public.character_skills cs
    join public.skills s on s.id = cs.skill_id
    join public.characters c on c.id = cs.character_id
    cross join lateral (select public.sigils_owned(b.character_id) owned) o
    cross join lateral public.skill_sigiled(s, cs.sigils, o.owned, coalesce((b.hero ->> 'level')::int, c.level)) k
   where cs.character_id = b.character_id and cs.equipped and public.skill_open(c, s)
     and s.min_level <= coalesce((b.hero ->> 'level')::int, 1)
   order by s.scope = 'universal', s.min_level, s.sort
$$;

create or replace function public.pvp_skills(cid uuid) returns setof public.skills
language sql stable security definer set search_path = public as $$
  select k.* from public.character_skills cs
    join public.skills s on s.id = cs.skill_id
    join public.characters c on c.id = cs.character_id
    cross join lateral (select public.sigils_owned(cid) owned) o
    cross join lateral public.skill_sigiled(s, cs.sigils, o.owned, c.level) k
   where cs.character_id = cid and cs.equipped and public.skill_open(c, s) and s.min_level <= c.level
   order by s.scope = 'universal', s.min_level, s.sort
$$;
revoke execute on function public.skill_sigiled(public.skills, text[], text[], int) from public, anon, authenticated;
revoke execute on function public.sigils_owned(uuid) from public, anon, authenticated;

-- Put Sigils in a skill's sockets (the whole list at once; empty list = clear). Free, outside fights.
create or replace function public.set_skill_sigils(p_skill text, p_sigils text[]) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; s public.skills; owned text[]; g text; brands int := 0; list text[] := coalesce(p_sigils, '{}');
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if c.action = 'fight' then raise exception 'Finish your fight first' using detail = public.err_ev('e_finish_fight_first', '[]'::jsonb); end if;
  select k.* into s from public.character_skills cs join public.skills k on k.id = cs.skill_id
   where cs.character_id = c.id and cs.skill_id = p_skill;
  if s.id is null then raise exception 'You have not learned that skill' using detail = public.err_ev('e_have_not_learned_that', '[]'::jsonb); end if;
  if cardinality(list) > public.skill_sockets(c.level) then
    raise exception 'This skill has only % sockets at your level', public.skill_sockets(c.level)
      using detail = public.err_ev('e_skill_has_only_sockets', jsonb_build_array(public.skill_sockets(c.level)));
  end if;
  owned := public.sigils_owned(c.id);
  foreach g in array list loop
    if not exists (select 1 from public.sigils where id = g) or not (g = any(owned)) then
      raise exception 'You have not unlocked that Sigil on the Thornweb' using detail = public.err_ev('e_sigil_not_unlocked', '[]'::jsonb);
    end if;
    if not public.sigil_fits(g, s) then
      raise exception '% does not fit %', (select name from public.sigils where id = g), s.name
        using detail = public.err_ev('e_sigil_does_not_fit', jsonb_build_array((select name from public.sigils where id = g), s.name));
    end if;
    if (select count(*) from unnest(list) x where x = g) > 1 then
      raise exception 'A Sigil goes into a skill only once' using detail = public.err_ev('e_sigil_only_once', '[]'::jsonb);
    end if;
    if g in ('stone', 'venom', 'frost', 'arcana', 'storm', 'ember') then brands := brands + 1; end if;
  end loop;
  if brands > 1 then
    raise exception 'A skill can take only one Sigil that changes its damage type' using detail = public.err_ev('e_one_brand_per_skill', '[]'::jsonb);
  end if;
  update public.character_skills set sigils = list where character_id = c.id and skill_id = p_skill;
end $$;
grant execute on function public.set_skill_sigils(text, text[]) to authenticated;

-- ---------------------------------------------------------------------------
-- 4. State for the client
-- ---------------------------------------------------------------------------
create or replace function public.get_my_state() returns json
language plpgsql stable security definer set search_path = public as $$
declare s jsonb; c public.characters;
begin
  s := public.get_my_state_v0185()::jsonb;
  if s is null then return null; end if;
  select * into c from public.characters where id = (s -> 'character' ->> 'id')::uuid;
  return (s || jsonb_build_object(
    'perk_points', public.perk_points_total(c.level) - public.perk_tree_spent(c.id, 'web'),
    'branch_points', public.branch_points_total(c.level) - public.perk_tree_spent(c.id, 'branch'),
    'branch_total', public.branch_points_total(c.level),
    'web_start', public.web_start_of(c),
    'node_refund_cost', public.node_refund_cost(c),
    'free_respec_until', c.free_respec_until,
    'sockets', public.skill_sockets(c.level),
    'sigils_owned', to_jsonb(public.sigils_owned(c.id)),
    'skill_sigils', coalesce((select jsonb_object_agg(cs.skill_id, to_jsonb(cs.sigils)) from public.character_skills cs
                               where cs.character_id = c.id and cardinality(cs.sigils) > 0), '{}'::jsonb)))::json;
end $$;
grant execute on function public.get_my_state() to authenticated;

notify pgrst, 'reload schema';
