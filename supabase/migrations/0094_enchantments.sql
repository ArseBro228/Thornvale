-- v0.14.0: more enchantments (Arsen's ask: expand the variety of enchantments on gear). Re-runnable.
--
-- * 21 new enchantment lines on top of the old 18. Attributes: Dexterity, Spirit, Resolve. Offence:
--   accuracy, armor penetration, spell penetration, critical damage, first strike, world boss damage.
--   Defence: block (shields), tenacity, health recovery, thorns. Magic: max mana, mana recovery,
--   healing power. Fortune: experience, gold, loot, companion power.
-- * What a piece can take depends on what it is: weapons take offence, shields and armor take
--   defence, jewelry takes magic and fortune, belts take recovery.
-- * Drops roll from the wider list too, and six new rune kinds exist.
-- * Fortune and trigger lines reach the game through perk_bonus, like skill tree nodes do.

-- ---------------------------------------------------------------------------
-- What each slot can take
-- ---------------------------------------------------------------------------
create or replace function public.ench_pool(p_slot text) returns text[] language sql immutable as $$
  select array['str', 'dex', 'agi', 'intellect', 'spirit', 'vit', 'resolve', 'hp_pct', 'crit', 'dodge', 'speed', 'double', 'lifesteal',
               'res_fire', 'res_frost', 'res_lightning', 'res_poison', 'res_shadow', 'res_arcane']
    || case when p_slot = 'weapon' then array['atk', 'acc', 'pen', 'spen', 'crit_dmg', 'first_strike', 'boss_pct']
            when p_slot = 'shield' then array['def', 'spikes', 'block', 'tenacity', 'regen', 'thorns']
            when p_slot in ('chest', 'head', 'legs', 'feet', 'hands', 'shoulders') then array['def', 'tenacity', 'regen', 'thorns', 'mana']
            when p_slot in ('ring', 'necklace', 'artifact') then array['def', 'acc', 'pen', 'spen', 'crit_dmg', 'mana', 'mregen', 'heal_pow', 'xp_pct', 'gold_pct', 'loot_pct', 'pet']
            when p_slot = 'belt' then array['def', 'tenacity', 'regen', 'mana', 'mregen', 'heal_pow']
            else array['def'] end
$$;

-- The best roll of a stat on an item of this level, at this Enchanting level.
create or replace function public.ench_max(p_stat text, p_lvl int, p_prof int) returns numeric language sql immutable as $$
  select (case
      when p_stat in ('atk', 'def') then 1 + p_lvl / 3.0
      when p_stat in ('str', 'agi', 'intellect', 'vit', 'dex', 'spirit', 'resolve') then 1 + p_lvl / 4.0
      when p_stat = 'mana' then 4 + p_lvl * 0.75
      when p_stat = 'hp_pct' then 0.05
      when p_stat = 'crit' then 0.03
      when p_stat = 'dodge' then 0.02
      when p_stat = 'speed' then 0.10
      when p_stat = 'double' then 0.04
      when p_stat = 'lifesteal' then 0.03
      when p_stat = 'spikes' then 0.06
      when p_stat in ('acc', 'pen', 'spen', 'block') then 0.03
      when p_stat = 'tenacity' then 0.04
      when p_stat = 'regen' then 0.004
      when p_stat = 'mregen' then 0.006
      when p_stat = 'heal_pow' then 0.06
      when p_stat = 'crit_dmg' then 0.08
      when p_stat = 'first_strike' then 0.10
      when p_stat = 'thorns' then 0.03
      when p_stat = 'boss_pct' then 0.05
      when p_stat in ('xp_pct', 'loot_pct') then 0.03
      when p_stat in ('gold_pct', 'pet') then 0.04
      when p_stat like 'res\_%' then 0.03 + 0.0015 * p_lvl
      else 0 end) * (1 + least(100, p_prof) / 100.0)
$$;

create or replace function public.ench_roll(p_stat text, p_lvl int, p_prof int, p_lo numeric) returns numeric language sql as $$
  select case when p_stat in ('atk', 'def', 'str', 'agi', 'intellect', 'vit', 'dex', 'spirit', 'resolve', 'mana')
              then greatest(1, round(public.ench_max(p_stat, p_lvl, p_prof) * (p_lo + random()::numeric * (1 - p_lo))))
              else round(public.ench_max(p_stat, p_lvl, p_prof) * (p_lo + random()::numeric * (1 - p_lo)), 4) end
$$;

-- ---------------------------------------------------------------------------
-- Lines that are effects, not sheet stats: worn gear adds them where skill tree nodes do.
-- (The clamp is only there to keep the sums safe; admin test items stay uncapped per item.)
-- ---------------------------------------------------------------------------
create or replace function public.gear_fx(cid uuid, eff text) returns numeric
language sql stable security definer set search_path = public as $$
  select least(1000, coalesce((select sum((i.bonus ->> eff)::numeric) from public.inventory i
                                where i.character_id = cid and i.equipped and coalesce(i.durability, 1) > 0 and i.bonus ? eff), 0))
$$;
revoke execute on function public.gear_fx(uuid, text) from public, anon, authenticated;

create or replace function public.perk_bonus(cid uuid, eff text) returns numeric
language sql stable security definer set search_path = public as $$
  select public.perk_bonus_v0110(cid, eff)
       + case when eff in ('atk_pct', 'spell_pct', 'def_pct') then public.prof_combat_bonus(cid, eff) else 0 end
       + case when eff in ('crit_dmg', 'first_strike', 'thorns', 'pet', 'xp_pct', 'gold_pct', 'loot_pct', 'boss_pct')
              then public.gear_fx(cid, eff) else 0 end
$$;

-- ---------------------------------------------------------------------------
-- Admin item bonuses: the new lines are allowed, whole-number ones keep the high limit
-- ---------------------------------------------------------------------------
create or replace function public.bonus_limit(k text) returns numeric language sql immutable as $$
  select case when k in ('str','agi','intellect','vit','dex','spirit','resolve','mana','atk','def') then 10000000 else 1000 end::numeric
$$;
create or replace function public.bonus_limit_text(k text) returns text language sql immutable as $$
  select case when k in ('str','agi','intellect','vit','dex','spirit','resolve','mana','atk','def') then '10000000'
              when k = 'speed' then '1000'
              else '100000%' end
$$;

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;  -- already patched
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

select pg_temp.patch('public.admin_give_item(uuid, text, integer, boolean, text, text, boolean, jsonb)'::regprocedure,
$a$array['str','agi','intellect','vit','atk','def','hp_pct','crit','dodge','speed','double','lifesteal','spikes'];$a$,
$b$array['str','agi','intellect','vit','atk','def','hp_pct','crit','dodge','speed','double','lifesteal','spikes',
    'dex','spirit','resolve','mana','acc','pen','spen','block','tenacity','regen','mregen','heal_pow','crit_dmg','first_strike',
    'thorns','boss_pct','xp_pct','gold_pct','loot_pct','pet','res_fire','res_frost','res_lightning','res_poison','res_shadow','res_arcane','res_magic'];$b$);

-- ---------------------------------------------------------------------------
-- Drops roll from the wider list
-- ---------------------------------------------------------------------------
select pg_temp.patch('public.roll_item(uuid, text)'::regprocedure,
$a$  pool := array['str','agi','intellect','vit','hp_pct','crit','dodge','speed','double','lifesteal']
          || case public.gear_kind(t.slot) when 'weapon' then array['atk','atk'] when 'armor' then array['def','def'] else '{}'::text[] end;$a$,
$b$  pool := array['str','dex','agi','intellect','spirit','vit','resolve','hp_pct','crit','dodge','speed','double','lifesteal']
          || case public.gear_kind(t.slot) when 'weapon' then array['atk','atk','acc','pen','spen','crit_dmg','first_strike']
                                           when 'armor' then array['def','def','tenacity','regen','thorns','mana']
                                           when 'jewel' then array['acc','crit_dmg','mana','mregen','heal_pow','xp_pct','gold_pct','loot_pct']
                                           else '{}'::text[] end;$b$);
select pg_temp.patch('public.roll_item(uuid, text)'::regprocedure,
$a$      when 'lifesteal' then (0.01 + random() * 0.02)
      else 1 + floor(random() * (1 + lvl / 4.0)) end;$a$,
$b$      when 'lifesteal' then (0.01 + random() * 0.02)
      when 'acc' then (0.01 + random() * 0.02)
      when 'pen' then (0.01 + random() * 0.02)
      when 'spen' then (0.01 + random() * 0.02)
      when 'tenacity' then (0.01 + random() * 0.03)
      when 'regen' then (0.001 + random() * 0.003)
      when 'mregen' then (0.002 + random() * 0.004)
      when 'heal_pow' then (0.02 + random() * 0.04)
      when 'crit_dmg' then (0.03 + random() * 0.05)
      when 'first_strike' then (0.04 + random() * 0.06)
      when 'thorns' then (0.01 + random() * 0.02)
      when 'xp_pct' then (0.01 + random() * 0.02)
      when 'gold_pct' then (0.01 + random() * 0.03)
      when 'loot_pct' then (0.01 + random() * 0.02)
      when 'mana' then 2 + floor(random() * (2 + lvl * 0.75))
      else 1 + floor(random() * (1 + lvl / 4.0)) end;$b$);
select pg_temp.patch('public.roll_item(uuid, text)'::regprocedure,
$a$    v := case when k in ('atk','def','str','agi','intellect','vit') then round(v)
              when k = 'speed' then round(v, 2) else round(v, 3) end;$a$,
$b$    v := case when k in ('atk','def','str','agi','intellect','vit','dex','spirit','resolve','mana') then round(v)
              when k = 'speed' then round(v, 2) else round(v, 4) end;$b$);

-- ---------------------------------------------------------------------------
-- Six new runes
-- ---------------------------------------------------------------------------
insert into public.rune_kinds (id, name, stat, base, glyph, blurb, sort) values
  ('kenaz',  'Kenaz',  'dex',      1,     'ᚲ', 'Dexterity',     11),
  ('mannaz', 'Mannaz', 'spirit',   1,     'ᛗ', 'Spirit',        12),
  ('tiwaz',  'Tiwaz',  'resolve',  1,     'ᛏ', 'Resolve',       13),
  ('gebo',   'Gebo',   'acc',      0.002, 'ᚷ', 'Accuracy',      14),
  ('isa',    'Isa',    'tenacity', 0.003, 'ᛁ', 'Tenacity',      15),
  ('wunjo',  'Wunjo',  'heal_pow', 0.004, 'ᚹ', 'Healing power', 16)
on conflict (id) do update set name = excluded.name, stat = excluded.stat, base = excluded.base, glyph = excluded.glyph,
  blurb = excluded.blurb, sort = excluded.sort;

create or replace function public.rune_value(p_kind text, p_rank int, p_refine int) returns numeric
language sql stable security definer set search_path = public as $$
  select case when k.stat in ('str', 'agi', 'intellect', 'vit', 'dex', 'spirit', 'resolve', 'mana', 'atk', 'def')
              then round(k.base * power(2.2, p_rank - 1) * (1 + 0.1 * p_refine))
              else round(k.base * power(2.2, p_rank - 1) * (1 + 0.1 * p_refine), 4) end
    from public.rune_kinds k where k.id = p_kind
$$;
