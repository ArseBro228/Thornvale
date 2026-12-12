-- 0121 (v0.17.6): summoned creatures rework.
--  * Every summon has its own HP, armor and attack range (reach), and can be hit and destroyed.
--  * Monsters go for your summons more often than for you, but not always: heavy blows still look for
--    you, special moves (poison, silence, theft...) are always aimed at you, and a summon that ran ahead
--    may hold the foe up before it reaches you.
--  * New stats: summon damage / HP / armor / life drain / "draw blows" (summons only) and companion
--    damage / HP (every companion, hired, tamed or summoned). Fixed modifiers on scythes, the new
--    Bonebound grimoires and Spiritcaller totems, rolled bonuses on those weapons and new enchantments.
--  * The scythe's main modifier is now summon damage and summon HP (it keeps half of its old spell
--    damage as a minor stat).
--  * Dread Command, a new Bonelord perk: your summons gain a share of your spell damage bonus as damage,
--    HP and armor.
--  * Necromancers no longer get a generic "Companion": their pet bonuses (role, tree, masteries) now
--    make their summons stronger instead.
-- All numbers are first guesses. Re-runnable.

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn); n int;
begin
  if position(b in src) > 0 then return; end if;          -- already patched
  n := (length(src) - length(replace(src, a, ''))) / length(a);
  if n <> 1 then raise exception 'patch: % contains the anchor % times: %', fn, n, a; end if;
  execute replace(src, a, b);
end $$;
create function pg_temp.patch_all(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;
  if position(a in src) = 0 then raise exception 'patch_all: % lacks %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------
-- 1. Fixed modifiers on item templates (summon / companion stats), counted like gear bonuses.
-- ---------------------------------------------------------------------------
alter table public.item_templates add column if not exists mods jsonb not null default '{}'::jsonb;

create or replace function public.minion_keys() returns text[] language sql immutable as $$
  select array['summon_dmg', 'summon_hp', 'summon_def', 'summon_leech', 'summon_taunt', 'ally_dmg', 'ally_hp']
$$;

-- Gear bonuses now include a template's fixed modifiers (scaled by quality and rarity like its stats).
create or replace function public.gear_fx(cid uuid, eff text) returns numeric
language sql stable security definer set search_path = public as $$
  select least(1000, coalesce((select sum(case when i.bonus ? eff then (i.bonus ->> eff)::numeric else 0 end
                                          + case when t.mods ? eff then (t.mods ->> eff)::numeric * coalesce(i.quality_mult, 1) else 0 end)
                                 from public.inventory i join public.item_templates t on t.id = i.item_id
                                where i.character_id = cid and i.equipped and coalesce(i.durability, 1) > 0
                                  and (i.bonus ? eff or t.mods ? eff)), 0))
$$;

-- Item power (auto-dismantle "better than worn") counts the fixed modifiers like spell power.
create or replace function public.item_power(i public.inventory, t public.item_templates) returns numeric
language sql immutable as $$
  select round((coalesce(t.atk, 0) + coalesce(t.def, 0)) * coalesce(i.quality_mult, 1))
       + coalesce((i.bonus ->> 'atk')::numeric, 0) + coalesce((i.bonus ->> 'def')::numeric, 0)
       + coalesce(t.spell_power, 0) * coalesce(i.quality_mult, 1) * 200
       + coalesce((select sum(e.value::numeric) from jsonb_each_text(coalesce(t.mods, '{}'::jsonb)) e), 0) * coalesce(i.quality_mult, 1) * 150
       + coalesce(t.capacity, 0) * coalesce(i.quality_mult, 1) * 5
       + (coalesce(t.str, 0) + coalesce(t.agi, 0) + coalesce(t.intellect, 0) + coalesce(t.vit, 0)
          + coalesce(t.dex, 0) + coalesce(t.spirit, 0) + coalesce(t.resolve, 0)) * coalesce(i.quality_mult, 1) * 2
       + (select coalesce(sum(case when e.key in ('str', 'agi', 'intellect', 'vit', 'dex', 'spirit', 'resolve') then e.value::numeric * 2 else 0 end), 0)
            from jsonb_each_text(case when jsonb_typeof(i.bonus) = 'object' then i.bonus else '{}' end) e)
$$;

-- Scythes: summon damage and summon HP are the main modifier; half of the old spell damage stays.
update public.item_templates set
  mods = jsonb_build_object('summon_dmg', round(0.04 + 0.02 * (substr(id, 13)::int - 1), 2), 'summon_hp', round(0.06 + 0.03 * (substr(id, 13)::int - 1), 2)),
  spell_power = round(0.03 + 0.01 * (substr(id, 13)::int - 1), 3)
 where id ~ '^shop_scythe_[1-7]$';
update public.item_templates set mods = '{"summon_dmg":0.03,"summon_hp":0.05}', spell_power = 0.02 where id = 'grave_sickle';
update public.item_templates set mods = jsonb_build_object('summon_dmg', 0.06, 'summon_hp', 0.08), spell_power = round(spell_power / 2, 3)
 where wtype = 'scythe' and id not like 'shop_scythe_%' and id <> 'grave_sickle' and mods = '{}'::jsonb;
-- Plaguebringers don't raise much, so the scythe's smaller spell damage comes back to them on their path.
update public.class_roles set effects = effects || '{"dmg_pct": 0.20}' where id = 'plaguebringer';

-- New grimoires (summons) and totems (all companions), four tiers each, from the Curio shop.
insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, str, agi, intellect, vit, value, flavor, wtype,
                                   req_int, spell_power, prof, prof_level, mods)
select 'bonebound_' || n, nm, 'weapon', 'trash', t.min_level, t.atk, 0, 0, 0, t.intellect, t.vit, round(t.value * 1.25), fl, 'grimoire',
       t.req_int, round(t.spell_power / 2, 3), t.prof, t.prof_level, jsonb_build_object('summon_dmg', sd, 'summon_hp', sh)
  from (values (1, 'shop_grimoire_2', 'Bonebound Primer', 'Pages of stitched skin and knucklebone clasps. The dead read it over your shoulder.', 0.08, 0.10),
               (2, 'shop_grimoire_4', 'Bonebound Grimoire', 'Pages of stitched skin and knucklebone clasps. The dead read it over your shoulder.', 0.12, 0.15),
               (3, 'shop_grimoire_6', 'Ossuary Codex', 'Every name in it belongs to someone who still answers.', 0.17, 0.20),
               (4, 'shop_grimoire_7', 'Codex of the Thousand Graves', 'Every name in it belongs to someone who still answers.', 0.22, 0.25))
       v(n, src, nm, fl, sd, sh)
  join public.item_templates t on t.id = v.src
on conflict (id) do update set name = excluded.name, mods = excluded.mods, spell_power = excluded.spell_power, flavor = excluded.flavor;

insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, str, agi, intellect, vit, value, flavor, wtype,
                                   req_int, spell_power, prof, prof_level, mods)
select 'spiritcaller_' || n, nm, 'weapon', 'trash', t.min_level, t.atk, 0, 0, 0, t.intellect, t.vit, round(t.value * 1.25), fl, 'totem',
       t.req_int, round(t.spell_power / 2, 3), t.prof, t.prof_level, jsonb_build_object('ally_dmg', ad, 'ally_hp', ah)
  from (values (1, 'shop_totem_2', 'Spiritcaller Stick', 'Feathers, teeth and a knot of hair from every beast that ever followed you.', 0.06, 0.08),
               (2, 'shop_totem_4', 'Spiritcaller Totem', 'Feathers, teeth and a knot of hair from every beast that ever followed you.', 0.09, 0.12),
               (3, 'shop_totem_6', 'Packmother Totem', 'The carved faces on it are the faces of your friends.', 0.13, 0.16),
               (4, 'shop_totem_7', 'Totem of the Long Hunt', 'The carved faces on it are the faces of your friends.', 0.17, 0.20))
       v(n, src, nm, fl, ad, ah)
  join public.item_templates t on t.id = v.src
on conflict (id) do update set name = excluded.name, mods = excluded.mods, spell_power = excluded.spell_power, flavor = excluded.flavor;

insert into public.shop_stock (npc, item_id, price, sort)
select s.npc, x.id, round(s.price * 1.25), s.sort + 1
  from (values ('bonebound_1', 'shop_grimoire_2'), ('bonebound_2', 'shop_grimoire_4'), ('bonebound_3', 'shop_grimoire_6'), ('bonebound_4', 'shop_grimoire_7'),
               ('spiritcaller_1', 'shop_totem_2'), ('spiritcaller_2', 'shop_totem_4'), ('spiritcaller_3', 'shop_totem_6'), ('spiritcaller_4', 'shop_totem_7')) x(id, src)
  join public.shop_stock s on s.item_id = x.src
on conflict (npc, item_id) do update set price = excluded.price;

-- ---------------------------------------------------------------------------
-- 2. Rolled bonuses: scythes and summon grimoires can roll summon stats, totems companion stats.
-- ---------------------------------------------------------------------------
create or replace function public.minion_affixes(t public.item_templates) returns text[] language sql immutable as $$
  select case
    when t.slot <> 'weapon' then '{}'::text[]
    when t.wtype = 'scythe' or (t.wtype = 'grimoire' and coalesce(t.mods, '{}') ? 'summon_dmg')
      then array['summon_dmg', 'summon_hp', 'summon_def', 'summon_leech', 'ally_dmg']
    when t.wtype = 'totem' then array['ally_dmg', 'ally_hp', 'summon_taunt']
    else '{}'::text[] end
$$;

select pg_temp.patch('public.roll_item(uuid, text)'::regprocedure,
  'when ''jewel'' then array[''acc'',''crit_dmg'',''mana'',''mregen'',''heal_pow'',''xp_pct'',''gold_pct'',''loot_pct'']
                                           else ''{}''::text[] end;',
  'when ''jewel'' then array[''acc'',''crit_dmg'',''mana'',''mregen'',''heal_pow'',''xp_pct'',''gold_pct'',''loot_pct'']
                                           else ''{}''::text[] end
          || public.minion_affixes(t) || public.minion_affixes(t) /* v0176 */;');
select pg_temp.patch('public.roll_item(uuid, text)'::regprocedure,
  'when ''loot_pct'' then (0.01 + random() * 0.02)',
  'when ''loot_pct'' then (0.01 + random() * 0.02)
      when ''summon_dmg'' then (0.03 + random() * 0.06)
      when ''summon_hp'' then (0.04 + random() * 0.08)
      when ''summon_def'' then (0.05 + random() * 0.10)
      when ''summon_leech'' then (0.01 + random() * 0.03)
      when ''summon_taunt'' then (0.03 + random() * 0.05)
      when ''ally_dmg'' then (0.02 + random() * 0.05)
      when ''ally_hp'' then (0.03 + random() * 0.06)');

-- ---------------------------------------------------------------------------
-- 3. Enchantments for summons: on scythes, totems and summon grimoires all of them, on jewelry the
--    damage and health lines.
-- ---------------------------------------------------------------------------
create or replace function public.ench_pool_tpl(t public.item_templates) returns text[] language sql immutable as $$
  select public.ench_pool(t.slot)
      || case when t.slot = 'weapon' and (t.wtype in ('scythe', 'totem') or coalesce(t.mods, '{}') ?| public.minion_keys())
              then public.minion_keys()
              when t.slot in ('ring', 'necklace', 'artifact') then array['summon_dmg', 'summon_hp', 'ally_dmg', 'ally_hp']
              else '{}'::text[] end
$$;
create or replace function public.ench_pool_inv(p_inv bigint) returns text[] language sql stable security definer set search_path = public as $$
  select public.ench_pool_tpl(t) from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = p_inv
$$;
select pg_temp.patch_all('public.enchant_random(bigint)'::regprocedure, 'public.ench_pool(r.slot)', 'public.ench_pool_inv(r.id)');
select pg_temp.patch_all('public.enchant_targeted(bigint, text[])'::regprocedure, 'public.ench_pool(r.slot)', 'public.ench_pool_inv(r.id)');
select pg_temp.patch_all('public.enchant_info()'::regprocedure, 'public.ench_pool(t.slot)', 'public.ench_pool_tpl(t)');

select pg_temp.patch('public.ench_max(text, integer, integer)'::regprocedure,
  'when p_stat in (''gold_pct'', ''pet'') then 0.04',
  'when p_stat in (''gold_pct'', ''pet'') then 0.04
      when p_stat = ''summon_dmg'' then 0.08
      when p_stat = ''summon_hp'' then 0.10
      when p_stat = ''summon_def'' then 0.15
      when p_stat = ''summon_leech'' then 0.03
      when p_stat = ''summon_taunt'' then 0.06
      when p_stat = ''ally_dmg'' then 0.05
      when p_stat = ''ally_hp'' then 0.07');

-- ---------------------------------------------------------------------------
-- 4. Dread Command (Bonelord): tree nodes can now require a path (perks.req_role).
-- ---------------------------------------------------------------------------
alter table public.perks drop constraint if exists perks_effect_check;
alter table public.perks add constraint perks_effect_check check (effect = any (array['atk_pct', 'def_pct', 'hp_pct', 'crit', 'dodge', 'crit_dmg', 'lifesteal',
  'first_strike', 'double_strike', 'thorns', 'weaken', 'pet', 'xp_pct', 'gold_pct', 'loot_pct', 'boss_pct', 'hunt_speed', 'skill_pct', 'spell_pct',
  'res_all', 'heal_power', 'unarmed', 'staff', 'block', 'tenacity', 'acc', 'pen', 'spen', 'regen', 'mregen', 'summon_scale']));

alter table public.perks add column if not exists req_role text references public.class_roles(id);

select pg_temp.patch('public.learn_perk_core(text)'::regprocedure,
  '  -- It must touch a node the hero owns (in either direction). The root needs nothing.',
  '  if p.req_role is not null and c.role is distinct from p.req_role then   /* v0176 */
    raise exception ''% needs the % path'', p.name, (select name from public.class_roles where id = p.req_role);
  end if;
  -- It must touch a node the hero owns (in either direction). The root needs nothing.');
select pg_temp.patch('public.spec_cleanup(uuid)'::regprocedure,
  'or (p.req_subclass is not null and not public.has_spec(c, p.req_subclass)));',
  'or (p.req_subclass is not null and not public.has_spec(c, p.req_subclass))
          or (p.req_role is not null and c.role is distinct from p.req_role));   /* v0176 */');

insert into public.perks (id, subclass_id, tier, sort, name, flavor, effect, per_rank, max_rank, class, branch, kind, x, y, links, req_subclass, req_role, req_level, rule)
values ('nc_dread_command', null, 6, 81, 'Dread Command',
        'Your raised dead take your power as their own: they gain 20% of your spell damage bonus per rank as damage, health and armor.',
        'summon_scale', 0.2, 2, 'necromancer', 'Legion', 'notable', -5.32, -4.79, '{nc_host_of_graves}', null, 'bonelord', 25, null)
on conflict (id) do update set name = excluded.name, flavor = excluded.flavor, effect = excluded.effect, per_rank = excluded.per_rank,
  max_rank = excluded.max_rank, x = excluded.x, y = excluded.y, links = excluded.links, req_role = excluded.req_role, req_level = excluded.req_level;

-- ---------------------------------------------------------------------------
-- 5. Summon and companion stats in every fight's hero snapshot (runs after battle_amp_on_insert,
--    before battle_pets_on_insert).
-- ---------------------------------------------------------------------------
create or replace function public.minion_stats(cid uuid, h jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare k text; o jsonb := '{}'; v numeric; sp numeric; sc numeric;
begin
  foreach k in array public.minion_keys() loop
    v := public.perk_bonus(cid, k) + public.gear_fx(cid, k);
    o := o || jsonb_build_object(k, round(least(case when k in ('summon_leech') then 0.25 when k = 'summon_taunt' then 0.3 else 3 end, greatest(0, v)), 4));
  end loop;
  -- Dread Command: a share of your spell damage bonus (tree and masteries, the stat, your gear's spell power).
  sc := greatest(0, public.perk_bonus(cid, 'summon_scale'));
  sp := greatest(0, coalesce((h ->> 'spell_pct')::numeric, 0) + coalesce((h ->> 'spell_dmg')::numeric, 0)
                    + coalesce((h -> 'gear' ->> 'spell_bonus')::numeric, 0));
  return o || jsonb_build_object('summon_scale', round(sc, 3), 'summon_boost', round(least(3, sc * sp), 4));
end $$;

create or replace function public.battle_minion_on_insert() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.character_id is null or new.hero is null or jsonb_typeof(new.hero) <> 'object' then return new; end if;
  new.hero := new.hero || public.minion_stats(new.character_id, new.hero);
  return new;
end $$;
drop trigger if exists battle_minion_on_insert on public.battles;
create trigger battle_minion_on_insert before insert on public.battles for each row execute function public.battle_minion_on_insert();

-- ---------------------------------------------------------------------------
-- 6. Pets at the start of a fight: no generic Companion for a Necromancer; companion stats apply to
--    every companion (class, tamed, hired).
-- ---------------------------------------------------------------------------
select pg_temp.patch('public.hero_pets(jsonb)'::regprocedure,
  '  elsif pet > 0 then',
  '  elsif pet > 0 and cls is distinct from ''necromancer'' then   /* v0176: a Necromancer''s pet bonus feeds its summons */');

create or replace function public.pet_boost(p jsonb, h jsonb) returns jsonb language sql immutable as $$
  select case when p ->> 'kind' = 'summon' then p else
    p || jsonb_build_object(
      'hp', greatest(1, least(1000000000, round((p ->> 'hp')::numeric * (1 + coalesce((h ->> 'ally_hp')::numeric, 0)))))::int,
      'max_hp', greatest(1, least(1000000000, round((p ->> 'max_hp')::numeric * (1 + coalesce((h ->> 'ally_hp')::numeric, 0)))))::int,
      'power', round(coalesce((p ->> 'power')::numeric, 0) * (1 + coalesce((h ->> 'ally_dmg')::numeric, 0)), 3))
    || case when p ? 'atk' then jsonb_build_object('atk', round((p ->> 'atk')::numeric * (1 + coalesce((h ->> 'ally_dmg')::numeric, 0)))) else '{}'::jsonb end
  end
$$;

create or replace function public.battle_pets_on_insert() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.pets is null or new.pets = '[]'::jsonb then
    new.pets := public.hero_pets(new.hero) || public.hired_pets(new.character_id, new.hero);
    if (coalesce((new.hero ->> 'ally_dmg')::numeric, 0) > 0 or coalesce((new.hero ->> 'ally_hp')::numeric, 0) > 0)
       and jsonb_array_length(new.pets) > 0 then
      new.pets := (select jsonb_agg(public.pet_boost(p, new.hero) order by i) from jsonb_array_elements(new.pets) with ordinality e(p, i));
    end if;
  end if;
  return new;
end $$;

-- ---------------------------------------------------------------------------
-- 7. Summons: a body for each (HP, armor, reach, draws blows).
-- ---------------------------------------------------------------------------
-- Per-summon shape: share of your max HP, reach, and whether it draws the foe's blows.
create or replace function public.summon_shape(p_name text) returns jsonb language sql immutable as $$
  select case
    when p_name in ('Bone Archer') then '{"hpf":0.08,"reach":4}'
    when p_name in ('Bound Wraith', 'Frost Wraith', 'Banshee', 'Phantasm', 'Phantom Player') then '{"hpf":0.10,"reach":3}'
    when p_name in ('Fly Swarm') then '{"hpf":0.06,"reach":2}'
    when p_name in ('Plague Rats', 'Shroomling', 'Thorny Vines', 'Skeleton') then '{"hpf":0.10,"reach":1}'
    when p_name in ('Risen Corpse') then '{"hpf":0.13,"reach":1,"taunt":true}'
    when p_name in ('Skeleton Warrior', 'Death Steed', 'Wolf Pack', 'Wild Companion', 'Guardian Ancestor') then '{"hpf":0.16,"reach":1}'
    when p_name in ('Grave Knight', 'Barrow Wight', 'Bone Phalanx', 'Great Boar', 'Young Treant') then '{"hpf":0.22,"reach":1,"taunt":true}'
    when p_name in ('Abomination', 'Toadstool Giant', 'Dead Riders', 'Phantom Troupe') then '{"hpf":0.26,"reach":1,"taunt":true}'
    when p_name in ('Bone Giant', 'Great Elk', 'The Old King') then '{"hpf":0.28,"reach":2,"taunt":true}'
    when p_name in ('Flesh Golem', 'Rot Colossus', 'Damned Host') then '{"hpf":0.31,"reach":1,"taunt":true}'
    when p_name in ('Colossus of Flesh') then '{"hpf":0.39,"reach":2,"taunt":true}'
    else '{"hpf":0.13,"reach":1}' end::jsonb
$$;

create or replace function public.summon_build(h jsonb, sk public.skills, p_power numeric, p_dt text, p_icon text, p_verb text)
returns jsonb language plpgsql immutable as $$
declare sh jsonb := public.summon_shape(sk.summon); boost numeric := coalesce((h ->> 'summon_boost')::numeric, 0);
        mhp numeric := greatest(1, coalesce((h ->> 'max_hp')::numeric, 1)); df numeric := greatest(0, coalesce((h ->> 'def')::numeric, 0));
        hp int; pw numeric;
begin
  -- Damage: the skill's power, plus pet bonuses (role, tree, masteries), summon and companion damage, Dread Command.
  pw := p_power * (1 + least(5, 0.2 * coalesce((h ->> 'pet')::numeric, 0) + coalesce((h ->> 'summon_dmg')::numeric, 0)
                              + coalesce((h ->> 'ally_dmg')::numeric, 0) + boost));
  hp := greatest(1, least(1000000000, round(mhp * coalesce((sh ->> 'hpf')::numeric, 0.13)
            * (1 + coalesce((h ->> 'summon_hp')::numeric, 0) + coalesce((h ->> 'ally_hp')::numeric, 0) + boost))))::int;
  return jsonb_build_object('id', 'summon_' || sk.id, 'name', sk.summon, 'icon', p_icon, 'verb', p_verb, 'kind', 'summon',
    'power', round(pw, 4), 'dtype', p_dt, 'turns', sk.dot_turns, 'max_turns', sk.dot_turns,
    'hp', hp, 'max_hp', hp,
    'def', least(100000, round(df * 0.5 * (1 + coalesce((h ->> 'summon_def')::numeric, 0) + boost)))::int,
    'reach', coalesce((sh ->> 'reach')::int, 1), 'taunt', coalesce((sh ->> 'taunt')::boolean, false),
    'leech', coalesce((h ->> 'summon_leech')::numeric, 0));
end $$;

select pg_temp.patch('public.battle_use_skill_core(battles, skills)'::regprocedure,
  '''kind'', ''summon'', ''power'', round(sk.dot_pct * pw, 4), ''dtype'', dt,
                               ''turns'', sk.dot_turns, ''max_turns'', sk.dot_turns);',
  '''kind'', ''summon'', ''power'', round(sk.dot_pct * pw, 4), ''dtype'', dt,
                               ''turns'', sk.dot_turns, ''max_turns'', sk.dot_turns);
      sm := public.summon_build(b.hero, sk, round(sk.dot_pct * pw, 4), dt, sm ->> ''icon'', sm ->> ''verb'');   /* v0176 */');
select pg_temp.patch('public.battle_use_skill_core(battles, skills)'::regprocedure,
  'bits := bits || format(''%s rise to fight for %s turns'', sk.summon, sk.dot_turns);',
  'bits := bits || format(''%s %s to fight for %s turns (%s HP)'', sk.summon, public.summon_verb(sk.summon, ''rises'', ''rise''), sk.dot_turns, sm ->> ''hp'');');

-- "The Bone Giant rises" / "The Plague Rats rise".
create or replace function public.summon_verb(p_name text, one text, many text) returns text language sql immutable as $$
  select case when p_name ~ '(s|Host|Pack|Swarm|Troupe|Phalanx|Riders)$' and p_name not in ('Colossus of Flesh', 'Rot Colossus') then many else one end
$$;

-- ---------------------------------------------------------------------------
-- 8. Your side's turn: summons reach for the foe, drain for you, crumble when destroyed.
-- ---------------------------------------------------------------------------
create or replace function public.battle_pets_act(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare p jsonb; kept jsonb := '[]'::jsonb; gone text[] := '{}'; nm text; dmg int; r numeric; dt text; n int;
        base numeric; heal int; lch int;
begin
  n := jsonb_array_length(coalesce(b.pets, '[]'::jsonb));
  for i in 0 .. n - 1 loop
    p := b.pets -> i;
    -- A destroyed summon is gone for good (it no longer counts towards your limit).
    if p ->> 'kind' = 'summon' and jsonb_typeof(p -> 'hp') = 'number' and (p ->> 'hp')::numeric <= 0 then
      continue;
    end if;
    if b.status = 'active' and (coalesce((p ->> 'power')::numeric, 0) > 0 or coalesce((p ->> 'atk')::numeric, 0) > 0)
       and (jsonb_typeof(p -> 'hp') is distinct from 'number' or (p ->> 'hp')::numeric > 0) then
      -- v0176 reach: out of range, a summon spends its turn closing in, then fights at the foe's side.
      if b.group_id is null and p ? 'reach' and not coalesce((p ->> 'eng')::boolean, false) and b.distance > (p ->> 'reach')::int then
        p := p || '{"eng": true}';
        b.log := b.log || public.log_entry(b.turn, 'pet', format('%s %s on it.', public.pet_label(p), public.summon_verb(p ->> 'name', 'advances', 'advance')));
      else
        dt := coalesce(p ->> 'dtype', 'physical');
        r := public.m_res(b, dt);
        base := coalesce((p ->> 'atk')::numeric, public.hn(b, 'atk') * (p ->> 'power')::numeric);
        dmg := greatest(1, round(least(1e9, base * (0.85 + random() * 0.3) * (1 - r))))::int;
        b.dmg_dealt := least(2000000000, b.dmg_dealt::bigint + least(dmg, b.monster_hp))::int;
        b.monster_hp := greatest(0, b.monster_hp - dmg);
        b.log := b.log || public.log_entry(b.turn, 'pet', format('%s %s it for %s%s%s.',
          public.pet_label(p), coalesce(p ->> 'verb', 'strikes'), dmg, public.dmg_word(dt), public.res_note(r)));
        -- Summon life drain: you heal part of what your summons deal.
        if coalesce((p ->> 'leech')::numeric, 0) > 0 and b.hero_hp > 0 and b.hero_hp < b.hero_max_hp then
          lch := least(b.hero_max_hp - b.hero_hp, greatest(1, round(dmg * (p ->> 'leech')::numeric))::int);
          b.hero_hp := b.hero_hp + lch;
        end if;
        if b.monster_hp <= 0 then
          b := public.battle_m_down(b);
        end if;
        if b.status = 'active' and coalesce((p ->> 'heal')::numeric, 0) > 0 and b.hero_hp > 0 and b.hero_hp < b.hero_max_hp then
          heal := least(b.hero_max_hp - b.hero_hp, greatest(1, round(b.hero_max_hp * (p ->> 'heal')::numeric))::int);
          b.hero_hp := b.hero_hp + heal;
          b.log := b.log || public.log_entry(b.turn, 'pet', format('%s mends you (+%s HP).', public.pet_label(p), heal));
        end if;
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
  -- battle_m_down may have changed the pets (a pack member's summons); keep what we walked.
  b.pets := kept;
  if b.status = 'active' then
    foreach nm in array gone loop
      b.log := b.log || public.log_entry(b.turn, 'pet', format('Your %s %s away.', nm, public.summon_verb(nm, 'fades', 'fade')));
    end loop;
  end if;
  return b;
end $$;

-- ---------------------------------------------------------------------------
-- 9. The foe's choice of target.
-- ---------------------------------------------------------------------------
-- Index into b.pets of the companion the foe strikes, or null for you.
create or replace function public.pet_pick(b public.battles, mv text, heavy boolean) returns int
language plpgsql volatile as $$
declare hold int := (b.m_state ->> 'hold')::int; ns int; nc int; tn int; ch numeric; pick int;
begin
  if hold is not null and coalesce((b.pets -> hold ->> 'hp')::numeric, 0) > 0 then return hold; end if;
  -- Special moves (poison, silence, theft, mana burn...) are meant for you.
  if mv is not null and mv <> 'flurry' then return null; end if;
  select count(*) filter (where e.p ->> 'kind' = 'summon'), count(*) filter (where e.p ->> 'kind' <> 'summon'),
         count(*) filter (where coalesce((e.p ->> 'taunt')::boolean, false))
    into ns, nc, tn
    from jsonb_array_elements(coalesce(b.pets, '[]'::jsonb)) e(p)
   where jsonb_typeof(e.p -> 'hp') = 'number' and (e.p ->> 'hp')::numeric > 0;
  if ns + nc = 0 then return null; end if;
  -- Raised dead crowd the foe: 32% with one summon, +5% for each more; companions alone 30% (as before).
  ch := case when ns > 0 then 0.32 + 0.05 * (ns - 1) else public.pet_target_chance() end
        + case when tn > 0 then 0.06 else 0 end
        + coalesce((b.hero ->> 'summon_taunt')::numeric, 0) * case when ns > 0 then 1 else 0 end
        + case when b.guarding then 0.10 else 0 end;
  ch := least(0.50, ch);
  if heavy then ch := ch * 0.5; end if;                 -- its big blows still look for you
  if b.kind = 'boss' then ch := ch * 0.85; end if;      -- bosses know who the master is
  if random() >= ch then return null; end if;
  select (e.i - 1)::int into pick
    from jsonb_array_elements(b.pets) with ordinality e(p, i)
   where jsonb_typeof(e.p -> 'hp') = 'number' and (e.p ->> 'hp')::numeric > 0
   order by -ln(greatest(1e-9, random()))
            / ((case when e.p ->> 'kind' = 'summon' then 1.0 else 0.6 end)
               * (case when coalesce((e.p ->> 'taunt')::boolean, false) then 2.5 else 1 end)
               * (case when coalesce((e.p ->> 'reach')::int, 1) >= 3 and not coalesce((e.p ->> 'eng')::boolean, false) then 0.4 else 1 end))
   limit 1;
  return pick;
end $$;

select pg_temp.patch('public.battle_monster_strike_v0170(battles)'::regprocedure,
  '    if mv is null and not heavy then
      tgt := public.pet_alive(b);
      if tgt is not null and random() >= public.pet_target_chance() then tgt := null; end if;
    end if;',
  '    tgt := public.pet_pick(b, mv, heavy);   /* v0176 */
    ms := ms - ''hold'';');
select pg_temp.patch('public.battle_monster_strike_v0170(battles)'::regprocedure,
  '      raw := atk * (0.85 + random() * 0.3);
      if dt = ''physical'' then',
  '      raw := atk * (0.85 + random() * 0.3) * case when heavy then 2 when mv = ''flurry'' then 1.5 else 1 end;   /* v0176 */
      if dt = ''physical'' then');
select pg_temp.patch('public.battle_monster_strike_v0170(battles)'::regprocedure,
  '      if php <= 0 then
        b.log := b.log || public.log_entry(b.turn, ''pet'', format(''%s falls. %s'', public.pet_label(p), case when coalesce((p ->> ''hired'')::boolean, false)
        then ''They will be back on their feet for the next fight.'' else ''It will be back for the next fight.'' end));
      end if;',
  '      if php <= 0 and p ->> ''kind'' = ''summon'' then   /* v0176 */
        b.pets := b.pets - tgt;
        b.log := b.log || public.log_entry(b.turn, ''pet'', format(''%s %s to pieces.'', public.pet_label(p), public.summon_verb(p ->> ''name'', ''is smashed'', ''are smashed'')));
      elsif php <= 0 then
        b.log := b.log || public.log_entry(b.turn, ''pet'', format(''%s falls. %s'', public.pet_label(p), case when coalesce((p ->> ''hired'')::boolean, false)
        then ''They will be back on their feet for the next fight.'' else ''It will be back for the next fight.'' end));
      end if;');
select pg_temp.patch_all('public.battle_monster_strike_v0170(battles)'::regprocedure,
  'b.m_state := ms - ''next'' - ''counter'';',
  'b.m_state := ms - ''next'' - ''counter'' - ''hold'';');

-- A summon that ran ahead may hold the foe up before it reaches you (20%, 30% for one that draws blows).
create or replace function public.pet_hold(b public.battles) returns public.battles
language plpgsql volatile as $$
declare k int;
begin
  if b.group_id is not null or b.distance <= b.m_reach then return b; end if;
  select (e.i - 1)::int into k from jsonb_array_elements(coalesce(b.pets, '[]'::jsonb)) with ordinality e(p, i)
   where e.p ->> 'kind' = 'summon' and coalesce((e.p ->> 'eng')::boolean, false) and (e.p ->> 'hp')::numeric > 0
   order by coalesce((e.p ->> 'taunt')::boolean, false) desc, random() limit 1;
  if k is null then return b; end if;
  if random() >= (case when coalesce((b.pets -> k ->> 'taunt')::boolean, false) then 0.30 else 0.20 end) then return b; end if;
  b.m_state := coalesce(b.m_state, '{}'::jsonb) || jsonb_build_object('hold', k) - 'next';
  b.log := b.log || public.log_entry(b.turn, 'monster', format('%s is held up by %s.', public.mthe(b), public.pet_label(b.pets -> k, false)));
  return b;
end $$;

select pg_temp.patch('public.battle_monster_turn_v0170(battles)'::regprocedure,
  '  if b.group_id is null and b.distance > b.m_reach then
    b := public.battle_monster_advance(b);',
  '  b := public.pet_hold(b);   /* v0176 */
  if b.group_id is null and b.distance > b.m_reach and not (coalesce(b.m_state, ''{}''::jsonb) ? ''hold'') then
    b := public.battle_monster_advance(b);');

-- ---------------------------------------------------------------------------
-- 10. Grants
-- ---------------------------------------------------------------------------
revoke execute on function public.minion_stats(uuid, jsonb), public.battle_minion_on_insert(), public.ench_pool_inv(bigint),
  public.pet_hold(public.battles), public.pet_pick(public.battles, text, boolean) from public, anon, authenticated;
