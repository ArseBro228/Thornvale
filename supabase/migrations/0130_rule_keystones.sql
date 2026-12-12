-- v0.19.1: Rule-changing keystones on the Thornweb, and Titan's Grip for every class.
--
-- * perks.rule_key: a node that changes a rule of combat. The 8 far-ring keystones now each bend one
--   rule (with a cost), and Titan's Grip gets a node on the shared tree (Warbringers keep theirs).
-- * web_dmg() carries the hero's rule keys ('rules'), so fight snapshots (PvE hero json, PvP fighter
--   json) know them.
-- * Skill rules are applied in battle_skills() / pvp_skills() after Sigils (skill_ruled); hit rules in
--   the battle_hit / pvp_hit wrappers (Blight Bloom: every hit is poison; Last Ember: double damage
--   under 35% health).
-- Re-runnable.

alter table public.perks add column if not exists rule_key text;

-- ---------------------------------------------------------------------------
-- 1. Keystone data
-- ---------------------------------------------------------------------------
update public.perks p set fx = v.fx::jsonb, rule = v.rule, rule_key = v.k, req_level = v.lvl
  from (values
    ('w_key_iron_oath', 'iron_oath', 20, '{"block": 0.20, "def_pct": 0.25, "dodge": -1}',
     'Every skill you use also shields you for 6% of your max health. You can never dodge.'),
    ('w_key_blight_bloom', 'blight_bloom', 20, '{"dmg_poison": 0.30, "hp_pct": -0.08}',
     'All the damage you deal is poison damage, whatever its source.'),
    ('w_key_blood_price', 'blood_price', 20, '{"spell_pct": 0.25, "lifesteal": 0.04, "hp_pct": -0.05}',
     'Your skills cost no mana. Each one costs 5% of your max health instead (never your last point).'),
    ('w_key_glass_lantern', 'glass_lantern', 20, '{"spell_pct": 0.15, "hp_pct": -0.30}',
     'Your spells always land a critical hit.'),
    ('w_key_one_voice', 'one_voice', 20, '{"heal_power": 0.25}',
     'Your healing, shield and buff skills reach your whole party and their buffs last 2 turns longer. Your damage skills deal 25% less.'),
    ('w_key_thousand_cuts', 'thousand_cuts', 20, '{"double_strike": 0.15, "crit": -1}',
     'Your damage skills hit twice as many times, at 55% power each. You can never land a critical hit.'),
    ('w_key_last_ember', 'last_ember', 20, '{"hp_pct": -0.15, "regen": -0.01}',
     'While you are under 35% health, all your damage is doubled.'),
    ('w_key_unbroken', 'unbroken', 20, '{"tenacity": 1, "hp_pct": 0.08, "dodge": -0.10}',
     'You shrug off stuns (+100% tenacity). Every skill''s cooldown is 1 turn longer.')
  ) v(id, k, lvl, fx, rule)
 where p.id = v.id;

-- Titan's Grip on the shared tree: past Heavy Hand, on the Warden's far side, open to every class.
insert into public.perks (id, class, branch, tier, sort, kind, name, flavor, effect, per_rank, max_rank, x, y, links, req_level, tags, fx, rule, rule_key)
values ('w_titans_grip', 'web', 'Keystone', 1, 600, 'keystone', 'Titan''s Grip', 'Two great blades, and the arms to swing both.',
        'multi', 0, 1, 0, -1190, array['w_heavy_hand'], 20, array['Melee', 'Physical'], '{"atk_pct": 0.05}'::jsonb,
        (select rule from public.perks where id = 'wa_warlord'), 'titans_grip')
on conflict (id) do update set kind = excluded.kind, name = excluded.name, flavor = excluded.flavor, x = excluded.x, y = excluded.y,
  links = excluded.links, req_level = excluded.req_level, tags = excluded.tags, fx = excluded.fx, rule = excluded.rule, rule_key = excluded.rule_key;
update public.perks set rule_key = 'titans_grip' where id = 'wa_warlord';

create or replace function public.has_titan_grip(cid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.character_perks cp join public.perks p on p.id = cp.perk_id
                  where cp.character_id = cid and cp.rank > 0 and p.rule_key = 'titans_grip')
$$;

-- ---------------------------------------------------------------------------
-- 2. Rules into the fight snapshots
-- ---------------------------------------------------------------------------
create or replace function public.hero_rules(cid uuid) returns text[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct p.rule_key order by p.rule_key), '{}') from public.character_perks cp
    join public.perks p on p.id = cp.perk_id where cp.character_id = cid and cp.rank > 0 and p.rule_key is not null
$$;
revoke execute on function public.hero_rules(uuid) from public, anon, authenticated;

create or replace function public.web_dmg(cid uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'el', (select jsonb_object_agg(t, public.perk_bonus(cid, 'dmg_' || t)) from unnest(array['physical','fire','frost','lightning','poison','shadow','arcane']) t),
    'melee', public.perk_bonus(cid, 'melee_pct'), 'ranged', public.perk_bonus(cid, 'ranged_pct'),
    'rules', to_jsonb(public.hero_rules(cid)))
$$;
revoke execute on function public.web_dmg(uuid) from public, anon, authenticated;

create or replace function public.web_rule(w jsonb, k text) returns boolean
language sql immutable as $$
  select coalesce(jsonb_typeof(w) = 'object' and (w -> 'rules') ? k, false)
$$;

-- ---------------------------------------------------------------------------
-- 3. Skill rules (after Sigils)
-- ---------------------------------------------------------------------------
create or replace function public.skill_ruled(s public.skills, rules text[]) returns public.skills
language plpgsql immutable set search_path = public as $$
declare r public.skills := s; dmg boolean := s.mult > 0 and s.summon is null;
begin
  if rules is null or cardinality(rules) = 0 then return r; end if;
  if 'iron_oath' = any(rules) then r.shield_pct := r.shield_pct + 0.06; end if;
  if 'blood_price' = any(rules) and r.mana > 0 then
    r.mana := 0;
    r.fx := r.fx || jsonb_build_object('hp_cost', coalesce((r.fx ->> 'hp_cost')::numeric, 0) + 0.05);
  end if;
  if 'glass_lantern' = any(rules) and r.kind = 'magic' and dmg then r.crit := true; end if;
  if 'one_voice' = any(rules) then
    if r.heal_pct > 0 or r.shield_pct > 0 or r.buff_k is not null then
      r.party := true;
      if r.buff_k is not null then r.buff_turns := r.buff_turns + 2; end if;
    end if;
    if dmg then r.mult := round(r.mult * 0.75, 4); end if;
  end if;
  if 'thousand_cuts' = any(rules) and dmg then
    r.hits := greatest(r.hits, 1) * 2; r.mult := round(r.mult * 0.55, 4); r.crit := false;
  end if;
  if 'unbroken' = any(rules) then r.cooldown := r.cooldown + 1; end if;
  return r;
end $$;

create or replace function public.battle_skills(b public.battles) returns setof public.skills
language sql stable security definer set search_path = public as $$
  select x.* from public.character_skills cs
    join public.skills s on s.id = cs.skill_id
    join public.characters c on c.id = cs.character_id
    cross join lateral (select public.sigils_owned(b.character_id) owned, public.hero_rules(b.character_id) rules) o
    cross join lateral public.skill_sigiled(s, cs.sigils, o.owned, coalesce((b.hero ->> 'level')::int, c.level)) k
    cross join lateral public.skill_ruled(k, o.rules) x
   where cs.character_id = b.character_id and cs.equipped and public.skill_open(c, s)
     and s.min_level <= coalesce((b.hero ->> 'level')::int, 1)
   order by s.scope = 'universal', s.min_level, s.sort
$$;

create or replace function public.pvp_skills(cid uuid) returns setof public.skills
language sql stable security definer set search_path = public as $$
  select x.* from public.character_skills cs
    join public.skills s on s.id = cs.skill_id
    join public.characters c on c.id = cs.character_id
    cross join lateral (select public.sigils_owned(cid) owned, public.hero_rules(cid) rules) o
    cross join lateral public.skill_sigiled(s, cs.sigils, o.owned, c.level) k
    cross join lateral public.skill_ruled(k, o.rules) x
   where cs.character_id = cid and cs.equipped and public.skill_open(c, s) and s.min_level <= c.level
   order by s.scope = 'universal', s.min_level, s.sort
$$;
revoke execute on function public.skill_ruled(public.skills, text[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 4. Hit rules
-- ---------------------------------------------------------------------------
create or replace function public.battle_hit(b public.battles, mult numeric, force_crit boolean, label text, dtype text default 'physical')
returns public.battles language plpgsql security definer set search_path = public as $$
declare w jsonb := b.hero -> 'web';
begin
  if public.web_rule(w, 'blight_bloom') then dtype := 'poison'; end if;
  if public.web_rule(w, 'last_ember') and b.hero_hp > 0 and b.hero_hp < b.hero_max_hp * 0.35 then mult := mult * 2; end if;
  return public.battle_hit_v0185(b, mult * public.web_mult(w, dtype, public.hero_reach(b) >= 3), force_crit, label, dtype);
end $$;

create or replace function public.pvp_hit(p public.pvp_fights, ai integer, ti integer, mult numeric, force_crit boolean, label text,
                                          dtype text default 'physical', p_pet boolean default false)
returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare a jsonb := p.state -> 'f' -> ai;
begin
  if not p_pet and a is not null then
    if public.web_rule(a -> 'web', 'blight_bloom') then dtype := 'poison'; end if;
    if public.web_rule(a -> 'web', 'last_ember') and public.pvp_fn(a, 'hp') > 0
       and public.pvp_fn(a, 'hp') < public.pvp_fn(a, 'max') * 0.35 then mult := mult * 2; end if;
    mult := mult * public.web_mult(a -> 'web', dtype, coalesce(public.pvp_fn(a, 'reach'), 1) >= 3);
  end if;
  return public.pvp_hit_v0185(p, ai, ti, mult, force_crit, label, dtype, p_pet);
end $$;
revoke execute on function public.battle_hit(public.battles, numeric, boolean, text, text) from public, anon, authenticated;
revoke execute on function public.pvp_hit(public.pvp_fights, integer, integer, numeric, boolean, text, text, boolean) from public, anon, authenticated;

notify pgrst, 'reload schema';
