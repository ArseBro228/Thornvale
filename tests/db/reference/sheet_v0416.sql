-- The slow but plain way: how the stat sheet of a hero, all bonuses together and what a piece gives when it is dismantled were worked out up to v0.41.6.
-- tests/db/state_flat.test.mjs and quick_answers.test.mjs make these in their own session (pg_temp) and compare every answer with the functions of the game.
-- They are not part of the game. When a formula of the sheet changes, change it here too.

create or replace function pg_temp.ref_gear_magic(cid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
AS $function$
declare r jsonb;
begin
  with worn as (
    select i.id, e.key k, (e.value #>> '{}')::numeric v
      from (select id, bonus from public.inventory where character_id = cid and equipped and coalesce(durability, 1) > 0 and jsonb_typeof(bonus) = 'object') i
      cross join lateral jsonb_each(i.bonus) e where e.key like 'grand:%' or e.key like 'word:%'
  ), w as (
    select x.fx, x.fix, max(o.v) rk from worn o join public.rune_words x on x.id = substr(o.k, 6) where o.k like 'word:%' group by x.id
  ), g as (
    select distinct on (x.kind) x.fx, case when x.grow is null then 1
             else floor(least(1, greatest(0, o.v - 1) / greatest(1, (x.grow ->> 'goal')::numeric)) * (x.grow ->> 'steps')::numeric) / (x.grow ->> 'steps')::numeric end part
      from worn o join public.grand_enchants x on x.id = substr(o.k, 7) where o.k like 'grand:%' order by x.kind, x.need desc, o.v desc, o.id
  )
  select jsonb_object_agg(k, v) into r from (
    select k, sum(v) v from (
      select e.key k, (e.value #>> '{}')::numeric * public.word_x(w.rk) v from w cross join lateral jsonb_each(w.fx) e
      union all select e.key, (e.value #>> '{}')::numeric from w cross join lateral jsonb_each(w.fix) e where w.rk >= 3
      union all select e.key, (e.value #>> '{}')::numeric * g.part from g cross join lateral jsonb_each(g.fx) e) x
    group by k) y;
  return coalesce(r, '{}'::jsonb);
end $function$;

create or replace function pg_temp.ref_race_fx_map(cid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
AS $function$
begin
  return (select coalesce(jsonb_object_agg(s.k, s.v), '{}'::jsonb) from (
    select x.k, sum(x.v) v from (
      select e.key k, e.value::numeric v from public.characters c join public.races r on r.id = c.race
        cross join lateral jsonb_each(case when jsonb_typeof(r.fx) = 'object' then r.fx else '{}'::jsonb end) e
       where c.id = cid and jsonb_typeof(e.value) = 'number'
      union all
      select e.key, e.value::numeric from public.characters c join public.sides d on d.id = c.side
        cross join lateral jsonb_each(case when jsonb_typeof(d.fx) = 'object' then d.fx else '{}'::jsonb end) e
       where c.id = cid and jsonb_typeof(e.value) = 'number' and e.key <> 'pt_per10') x
     group by x.k) s);
end $function$;

create or replace function pg_temp.ref_prof_combat_bonus(cid uuid, eff text)
 RETURNS numeric
 LANGUAGE plpgsql
 STABLE
AS $function$
declare v numeric := 0;
begin
  if eff = 'atk_pct' then
    select coalesce(avg(public.prof_level(cid, t.prof)), 0) * 0.005 into v
      from public.inventory i join public.item_templates t on t.id = i.item_id
      join public.weapon_types w on w.id = t.wtype
     where i.character_id = cid and i.equip_slot in ('hand1', 'hand2') and w.offensive and t.prof is not null
       and coalesce(i.durability, 1) > 0;
    if not exists (select 1 from public.inventory i where i.character_id = cid and i.equip_slot in ('hand1', 'hand2')) then
      v := 0.005 * public.prof_level(cid, 'unarmed');
    end if;
  elsif eff = 'spell_pct' then
    select coalesce(avg(public.prof_level(cid, t.prof)), 0) * 0.005 into v
      from public.inventory i join public.item_templates t on t.id = i.item_id
     where i.character_id = cid and i.equip_slot in ('hand1', 'hand2') and t.wtype in ('wand', 'staff', 'grimoire', 'scythe', 'totem')
       and t.prof is not null and coalesce(i.durability, 1) > 0;
  elsif eff = 'def_pct' then
    select coalesce(sum(greatest(1, t.def * i.quality_mult) * public.prof_level(cid, case when t.slot = 'shield' then 'heavy_armor' else t.prof end))
                    / nullif(sum(greatest(1, t.def * i.quality_mult)), 0), 0) * 0.004 into v
      from public.inventory i join public.item_templates t on t.id = i.item_id
     where i.character_id = cid and i.equip_slot is not null and ((t.armor_type is not null and t.prof is not null) or t.slot = 'shield')
       and coalesce(i.durability, 1) > 0;
  end if;
  return coalesce(v, 0);
end $function$;

create or replace function pg_temp.ref_perk_bonus_map(cid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
AS $function$
#variable_conflict use_column
declare dd jsonb := (select h.d from public.hero_deeds h where h.character_id = cid);
begin
  return (select q.v from (
select coalesce(jsonb_object_agg(b.eff, b.v), '{}'::jsonb) from (
    select a.eff, sum(a.v) as v from (
      select p.effect as eff, cp.rank * p.per_rank as v
        from public.character_perks cp join public.perks p on p.id = cp.perk_id
       where cp.character_id = cid
      union all
      select e.key, cp.rank * (e.value #>> '{}')::numeric * public.grow_part(dd, p.grow)
                    * case when p.mastery is not null and (e.value #>> '{}')::numeric > 0 then 1 + public.mastery_boost(cid, p.mastery) else 1 end
        from public.character_perks cp join public.perks p on p.id = cp.perk_id
        cross join lateral jsonb_each(case when jsonb_typeof(p.fx) = 'object' then p.fx else '{}'::jsonb end) e
       where cp.character_id = cid
      union all   -- v0.34.7: full circles
      select e.key, (e.value #>> '{}')::numeric
        from (select p.ring, count(*) n from public.character_perks cp join public.perks p on p.id = cp.perk_id
               where cp.character_id = cid and p.ring is not null group by p.ring) r
        join public.perks m on m.id = r.ring and r.n >= m.ring_n
        cross join lateral jsonb_each(case when jsonb_typeof(m.ring_fx) = 'object' then m.ring_fx else '{}'::jsonb end) e
      union all
      select e.key, (e.value #>> '{}')::numeric
                    * case when (e.value #>> '{}')::numeric > 0 then 1 + public.mastery_boost(cid, m.id) else 1 end
        from public.character_masteries cm join public.masteries m on m.id = cm.mastery_id
        cross join lateral jsonb_each(case when jsonb_typeof(m.effects) = 'object' then m.effects else '{}'::jsonb end) e
       where cm.character_id = cid
      union all
      select e.key, (e.value #>> '{}')::numeric
        from public.inventory i
        cross join lateral jsonb_each(case when jsonb_typeof(i.curse -> 'fx') = 'object' then i.curse -> 'fx' else '{}'::jsonb end) e
       where i.character_id = cid and i.curse is not null and i.equip_slot is not null and coalesce(i.durability, 1) > 0
      union all   -- v0.34.8: grand enchantments and rune words
      select e.key, (e.value #>> '{}')::numeric from jsonb_each(pg_temp.ref_gear_magic(cid)) e
      union all   -- v0.35.0: hides
      select e.key, (e.value #>> '{}')::numeric from jsonb_each(public.hide_magic(cid)) e
    ) a where a.eff is not null and a.v is not null group by a.eff) b
  ) q(v) limit 1);
end
$function$;

create or replace function pg_temp.ref_perk_bonus_sheet(cid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
AS $function$
declare r jsonb; c public.characters; g jsonb;
begin
  select * into c from public.characters where id = cid;
  g := public.gear_fx_map(cid);
  select coalesce(jsonb_object_agg(s.k, s.v), '{}'::jsonb) into r from (
    select x.k, sum(x.v) v from (
      select e.key k, e.value::numeric v from jsonb_each(pg_temp.ref_perk_bonus_map(cid)) e
      union all   -- lessons of the class (train_bonus)
      select t.effect, ct.rank * t.per_rank from public.character_trainings ct join public.trainings t on t.id = ct.training_id
       where ct.character_id = cid and t.mastery is null and t.kind = 'class' and t.master = c.class and (t.role is null or t.role = c.role)
      union all   -- skill with the weapon and the armor
      select p.k, pg_temp.ref_prof_combat_bonus(cid, p.k) from unnest(array['atk_pct', 'spell_pct', 'def_pct']) p(k)
      union all   -- gear
      select e.key, e.value::numeric from jsonb_each(g) e
       where e.key in ('crit_dmg', 'first_strike', 'thorns', 'pet', 'xp_pct', 'gold_pct', 'loot_pct', 'boss_pct', 'def_pct', 'mana_pct',
                       'dmg_fire', 'dmg_frost', 'dmg_lightning', 'dmg_poison', 'dmg_shadow', 'dmg_arcane')
      union all
      select 'atk_pct', (g ->> 'living')::numeric * floor(c.level / 10)
      union all
      select 'pet', (public.role_fx(cid) ->> 'pet')::numeric
      union all   -- race and kingdom
      select e.key, e.value::numeric from jsonb_each(pg_temp.ref_race_fx_map(cid)) e
       where e.key in ('a_str', 'a_agi', 'a_int', 'a_vit', 'a_dex', 'a_spi', 'a_res', 'hp_pct', 'dodge', 'def_pct', 'xp_pct', 'gold_pct', 'thorns')
      union all   -- food
      select e.key, public.json_num(e.value) from public.character_meals m join public.dishes d on d.id = m.dish_id
        cross join lateral jsonb_each(public.dish_bonus(d)) e
       where m.character_id = cid and m.since <= public.play_now() and m.until > public.play_now()
         and e.key in ('hp_pct', 'atk_pct', 'def_pct', 'crit', 'dodge', 'mana_pct', 'regen', 'gold_pct')
      union all   -- a victory feast
      select f.k, public.feast_fx(cid) from unnest(array['xp_pct', 'gold_pct']) f(k)) x
     where x.v is not null group by x.k) s;
  return r;
end $function$;

create or replace function pg_temp.ref_char_stats_calc(cid uuid)
 RETURNS TABLE(str integer, agi integer, intellect integer, vit integer, atk integer, def integer, max_hp integer, crit numeric, dodge numeric, speed numeric, double numeric, gear_lifesteal numeric, res jsonb, dex integer, spirit integer, resolve integer, matk integer, max_mana integer, scale text, cap integer, acc numeric, pen numeric, spen numeric, block numeric, tenacity numeric, regen numeric, mregen numeric, heal_pow numeric)
 LANGUAGE plpgsql
 STABLE
AS $function$
declare
  c public.characters;
  g record; hi jsonb; gres jsonb; pb jsonb; rf jsonb;   /* v0416 all bonuses at once */
  n_str numeric; n_agi numeric; n_int numeric; n_vit numeric; n_dex numeric; n_spi numeric; n_res numeric;
  e_str numeric; e_agi numeric; e_int numeric; e_vit numeric; e_dex numeric; e_spi numeric; e_res numeric;
  n_atk numeric; n_matk numeric; n_def numeric; n_hp numeric; wpn numeric; r numeric; t text; pw numeric;
  fists boolean; staffed boolean; style numeric := 0; shields int; wt text; fx jsonb;
  f_dmg numeric; 
begin
  select * into c from public.characters where id = cid;
  hi := public.gear_info(cid);
  pb := pg_temp.ref_perk_bonus_sheet(cid); rf := pg_temp.ref_race_fx_map(cid);
  fx := coalesce(public.role_fx(cid), '{}'::jsonb);
  f_dmg := greatest(-0.5, public.soft_log(coalesce((fx ->> 'dmg_pct')::numeric, 0), 0.5));
  -- Broken gear (durability 0) gives nothing.
  select coalesce(sum(round(tp.atk * i.quality_mult) + coalesce((i.bonus->>'atk')::numeric, 0) + coalesce((i.curse->'stats'->>'atk')::numeric, 0)), 0) atk,
         coalesce(sum(round(tp.def * i.quality_mult) + coalesce((i.bonus->>'def')::numeric, 0) + coalesce((i.curse->'stats'->>'def')::numeric, 0)), 0) def,
         coalesce(sum(round(tp.str * i.quality_mult) + coalesce((i.bonus->>'str')::numeric, 0) + coalesce((i.curse->'stats'->>'str')::numeric, 0)), 0) str,
         coalesce(sum(round(tp.agi * i.quality_mult) + coalesce((i.bonus->>'agi')::numeric, 0) + coalesce((i.curse->'stats'->>'agi')::numeric, 0)), 0) agi,
         coalesce(sum(round(tp.intellect * i.quality_mult) + coalesce((i.bonus->>'intellect')::numeric, 0) + coalesce((i.curse->'stats'->>'intellect')::numeric, 0)), 0) intellect,
         coalesce(sum(round(tp.vit * i.quality_mult) + coalesce((i.bonus->>'vit')::numeric, 0) + coalesce((i.curse->'stats'->>'vit')::numeric, 0)), 0) vit,
         coalesce(sum(round(tp.dex * i.quality_mult) + coalesce((i.bonus->>'dex')::numeric, 0) + coalesce((i.curse->'stats'->>'dex')::numeric, 0)), 0) dex,
         coalesce(sum(round(tp.spirit * i.quality_mult) + coalesce((i.bonus->>'spirit')::numeric, 0) + coalesce((i.curse->'stats'->>'spirit')::numeric, 0)), 0) spirit,
         coalesce(sum(round(tp.resolve * i.quality_mult) + coalesce((i.bonus->>'resolve')::numeric, 0) + coalesce((i.curse->'stats'->>'resolve')::numeric, 0)), 0) resolve,
         coalesce(sum(tp.speed + coalesce((i.bonus->>'speed')::numeric, 0)), 0) speed,
         coalesce(sum(coalesce((i.bonus->>'hp_pct')::numeric, 0) + coalesce((tp.mods->>'hp_pct')::numeric * i.quality_mult, 0)), 0) hp_pct,
         coalesce(sum(coalesce((i.bonus->>'crit')::numeric, 0) + coalesce((tp.mods->>'crit')::numeric * i.quality_mult, 0)), 0) crit,
         coalesce(sum(coalesce((i.bonus->>'dodge')::numeric, 0) + coalesce((tp.mods->>'dodge')::numeric * i.quality_mult, 0)), 0) dodge,
         coalesce(sum(coalesce((i.bonus->>'double')::numeric, 0) + coalesce((tp.mods->>'double')::numeric * i.quality_mult, 0)), 0) dbl,
         coalesce(sum(coalesce((i.bonus->>'lifesteal')::numeric, 0)), 0) lifesteal,
         coalesce(sum(coalesce((i.bonus->>'res_magic')::numeric, 0)), 0) res_magic,
         coalesce(sum(coalesce((i.bonus->>'acc')::numeric, 0) + coalesce((tp.mods->>'acc')::numeric * i.quality_mult, 0)), 0) acc,
         coalesce(sum(coalesce((i.bonus->>'pen')::numeric, 0) + coalesce((tp.mods->>'pen')::numeric * i.quality_mult, 0)), 0) pen,
         coalesce(sum(coalesce((i.bonus->>'spen')::numeric, 0) + coalesce((tp.mods->>'spen')::numeric * i.quality_mult, 0)), 0) spen,
         coalesce(sum(coalesce((i.bonus->>'block')::numeric, 0) + coalesce((tp.mods->>'block')::numeric * i.quality_mult, 0)), 0) block,
         coalesce(sum(coalesce((i.bonus->>'tenacity')::numeric, 0) + coalesce((tp.mods->>'tenacity')::numeric * i.quality_mult, 0)), 0) tenacity,
         coalesce(sum(coalesce((i.bonus->>'regen')::numeric, 0) + coalesce((tp.mods->>'regen')::numeric * i.quality_mult, 0)), 0) regen,
         coalesce(sum(coalesce((i.bonus->>'mregen')::numeric, 0) + coalesce((tp.mods->>'mregen')::numeric * i.quality_mult, 0)), 0) mregen,
         coalesce(sum(coalesce((i.bonus->>'heal_pow')::numeric, 0) + coalesce((tp.mods->>'heal_pow')::numeric * i.quality_mult, 0)), 0) heal_pow,
         coalesce(sum(coalesce((i.bonus->>'mana')::numeric, 0)), 0) mana,
         count(*) filter (where tp.slot = 'shield') shields
    into g
    from public.inventory i join public.item_templates tp on tp.id = i.item_id
   where i.character_id = cid and i.equipped and coalesce(i.durability, 1) > 0;

  -- Gear resistances per type (res_fire, res_poison, ...).
  select coalesce(jsonb_object_agg(k, v), '{}'::jsonb) into gres from (
    select substr(e.key, 5) k, sum(e.value::numeric) v
      from public.inventory i, jsonb_each_text(i.bonus) e
     where i.character_id = cid and i.equipped and coalesce(i.durability, 1) > 0
       and jsonb_typeof(i.bonus) = 'object' and e.key like 'res\_%' and e.key <> 'res_magic'
     group by 1) s;

  -- Worked out in numeric and clamped, so admin test gear of any size cannot overflow an int
  -- here or in battle math later.
  n_str := least(10000000, c.str + g.str + coalesce((pb ->> 'a_str')::numeric, 0));  n_agi := least(10000000, c.agi + g.agi + coalesce((pb ->> 'a_agi')::numeric, 0));
  n_int := least(10000000, c.intellect + g.intellect + coalesce((pb ->> 'a_int')::numeric, 0));  n_vit := least(10000000, c.vit + g.vit + coalesce((pb ->> 'a_vit')::numeric, 0));
  n_dex := least(10000000, c.dex + g.dex + coalesce((pb ->> 'a_dex')::numeric, 0));  n_spi := least(10000000, c.spirit + g.spirit + coalesce((pb ->> 'a_spi')::numeric, 0));
  n_res := least(10000000, c.resolve + g.resolve + coalesce((pb ->> 'a_res')::numeric, 0));  /* v0186 web attributes */
  str := n_str; agi := n_agi; intellect := n_int; vit := n_vit; dex := n_dex; spirit := n_spi; resolve := n_res;
  cap := public.attr_cap(c.level);
  e_str := public.attr_eff(n_str, c.level); e_agi := public.attr_eff(n_agi, c.level);
  e_int := public.attr_eff(n_int, c.level); e_vit := public.attr_eff(n_vit, c.level);
  e_dex := public.attr_eff(n_dex, c.level); e_spi := public.attr_eff(n_spi, c.level);
  e_res := public.attr_eff(n_res, c.level);

  -- The attribute behind your attack is the one your main weapon asks for.
  select tp.wtype into wt
    from public.inventory i join public.item_templates tp on tp.id = i.item_id
   where i.character_id = cid and i.equipped and i.equip_slot in ('hand1', 'hand2') and tp.slot = 'weapon'
     and coalesce(i.durability, 1) > 0
   order by i.equip_slot limit 1;
  fists := (hi ->> 'grip') = 'none' or coalesce((hi ->> 'unarmed')::boolean, false);
  staffed := wt = 'qstaff' or exists (select 1 from public.inventory i join public.item_templates tp on tp.id = i.item_id
                      where i.character_id = cid and i.equip_slot in ('hand1','hand2') and tp.wtype = 'qstaff' and coalesce(i.durability, 1) > 0);
  scale := coalesce((select w.scale from public.weapon_types w where w.id = wt),
                    case when (hi ->> 'grip') in ('grimoires', 'tome_shield') then 'int'
                         when fists and c.class = 'monk' then 'dex' else 'str' end);
  pw := case scale when 'int' then e_int + case when wt = 'quill' then e_spi * 0.5 else 0 end /* v0359 */ when 'agi' then e_agi + case when wt = 'trident' then e_int * 0.5 else 0 end /* v0358 */ when 'dex' then e_dex when 'resolve' then e_res + e_str * 0.5 when 'vit' then e_vit + e_str * 0.5 /* v0357 */ when 'spirit' then e_spi + case when wt = 'deck' then e_int else e_agi end /* v0356 */ * 0.5 else e_str end;
  if fists then style := style + coalesce((pb ->> 'unarmed')::numeric, 0); end if;
  if staffed then style := style + coalesce((pb ->> 'staff')::numeric, 0); end if;

  wpn := greatest(0, g.atk - (hi ->> 'raw_atk')::numeric + (hi ->> 'atk')::numeric)
         -- A Monk's fists hit like a weapon of their level.
         + case when c.class = 'monk' and fists then 3 + trunc(c.level * 1.5) else 0 end;
  n_atk  := wpn + pw * 1.5 + c.level;
  n_matk := wpn * case when scale = 'int' then 1 else 0.5 end + e_int * 1.5 + c.level;
  n_def := g.def + trunc(n_vit / 2) + trunc(e_str / 4) + case c.class when 'monk' then trunc(e_agi / 4) else 0 end;
  n_hp  := 40 + n_vit * 10 + c.level * 8 + case c.class when 'warden' then 20 + c.level * 6
                                                  when 'monk' then 10 + c.level * 3 when 'priest' then 10 + c.level * 2
                                                  when 'necromancer' then 5 + c.level * 1 when 'druid' then 10 + c.level * 3 when 'bard' then 10 + c.level * 3 when 'mimic' then 10 + c.level * 3 when 'artificer' then 10 + c.level * 3 when 'oathsworn' then 15 + c.level * 4 when 'twinsoul' then 10 + c.level * 3 when 'marshal' then 14 + c.level * 4 when 'hourkeeper' then 12 + c.level * 4 when 'augur' then 10 + c.level * 3 when 'deathless' then 12 + c.level * 4 when 'tidecaller' then 11 + c.level * 4 when 'unwritten' then 10 + c.level * 4 /* v0172 */ else 0 end;
  crit := 0.03 + e_dex * 0.0025 + case c.class when 'ranger' then 0.05 else 0 end + g.crit + (hi ->> 'crit')::numeric
          + coalesce((fx ->> 'crit')::numeric, 0);
  dodge := greatest(0, case when c.class = 'monk' then 0.03 else 0 end + e_agi * 0.003 + g.dodge + (hi ->> 'dodge')::numeric
          + coalesce((fx ->> 'dodge')::numeric, 0));

  -- A subclass may reward fighting behind a shield (Guardian).
  if g.shields > 0 then f_dmg := public.soft_log(f_dmg + coalesce((fx ->> 'shield_dmg')::numeric, 0), 0.5); end if;
  atk    := greatest(0, least(1000000000, round(n_atk  * (1 + coalesce((pb ->> 'atk_pct')::numeric, 0) + style) * (1 + f_dmg) * public.class_dmg(c.class))));   /* v0225 band */
  matk   := greatest(0, least(1000000000, round(n_matk * (1 + coalesce((pb ->> 'atk_pct')::numeric, 0)) * (1 + f_dmg) * public.class_dmg(c.class))));
  def    := greatest(0, least(1000000000, round(n_def * (1 + coalesce((pb ->> 'def_pct')::numeric, 0)) * (1 + coalesce((fx ->> 'def_pct')::numeric, 0)))));
  max_hp := greatest(1, least(1000000000, round(n_hp  * greatest(0, 1 + coalesce((pb ->> 'hp_pct')::numeric, 0) + g.hp_pct + (hi ->> 'hp_pct')::numeric + coalesce((fx ->> 'hp_pct')::numeric, 0)) * public.class_hp(c.class))));   /* v0225 bars */
  crit   := round(public.soft_half(crit + coalesce((pb ->> 'crit')::numeric, 0), 0.50), 4);      /* v0190 no caps */
  dodge  := round(public.soft_up(dodge + coalesce((pb ->> 'dodge')::numeric, 0), 0.35), 4);
  speed  := greatest(0.3, round(public.soft_log((hi ->> 'speed_mult')::numeric * (1 + e_agi * 0.006 + case when c.class = 'hourkeeper' then e_int * 0.003 else 0 end /* v0355 */ + g.speed
                       + public.soft_log(coalesce((pb ->> 'double_strike')::numeric, 0), 0.50)) + (hi ->> 'speed_add')::numeric + coalesce((fx ->> 'speed')::numeric, 0), 2.5), 2));
  -- Chance that a basic attack lands twice: 2% + 0.25% per Agility + gear, max 35%.
  double := round(public.soft_half(0.02 + e_agi * 0.0025 + g.dbl + (hi ->> 'double')::numeric + coalesce((fx ->> 'double')::numeric, 0), 0.35), 4);
  gear_lifesteal := g.lifesteal;

  max_mana := least(1000000000, round(30 + n_spi * 4 + c.level * 2 + least(1e8, g.mana)
              + case c.class when 'arcanist' then 20 when 'priest' then 25 when 'monk' then 10
                             when 'necromancer' then 20 when 'druid' then 15 when 'bard' then 15 when 'mimic' then 15 when 'artificer' then 15 when 'oathsworn' then 10 when 'twinsoul' then 15 when 'marshal' then 13 when 'hourkeeper' then 13 when 'augur' then 16 when 'deathless' then 12 when 'tidecaller' then 15 when 'unwritten' then 20 else 0 end)
              * greatest(0.1, 1 + coalesce((pb ->> 'mana_pct')::numeric, 0)))::int;   /* v0186 */
  acc      := round(public.soft_log(e_dex * 0.001 + g.acc + greatest(0, coalesce((pb ->> 'acc')::numeric, 0)) + coalesce((fx ->> 'acc')::numeric, 0), 0.30), 3);
  pen      := round(public.soft_log(e_str * 0.001 + g.pen + greatest(0, coalesce((pb ->> 'pen')::numeric, 0)), 0.30), 3);
  spen     := round(public.soft_log(g.spen + greatest(0, coalesce((pb ->> 'spen')::numeric, 0)) + coalesce((fx ->> 'spen')::numeric, 0), 0.30), 3);
  shields  := g.shields;
  block    := case when shields > 0 then round(public.soft_up(0.10 * shields + e_str * 0.001 + g.block + greatest(0, coalesce((pb ->> 'block')::numeric, 0)) + coalesce((fx ->> 'block')::numeric, 0), 0.40), 3) else 0 end;
  tenacity := round(public.soft_up(e_res / (e_res + 120) + g.tenacity + greatest(0, coalesce((pb ->> 'tenacity')::numeric, 0)) + coalesce((fx ->> 'tenacity')::numeric, 0), 0.60), 3);
  regen    := round(public.soft_log(e_vit * 0.0001 + g.regen + greatest(0, coalesce((pb ->> 'regen')::numeric, 0)), 0.03), 4);
  mregen   := round(public.soft_log(public.ct('mregen_base') + e_spi * public.ct('mregen_spirit') + g.mregen + greatest(0, coalesce((pb ->> 'mregen')::numeric, 0)) + coalesce((fx ->> 'mregen')::numeric, 0), public.ct('mregen_knee'))
                   * public.mana_ref(max_mana, c.level) / greatest(1, max_mana), 4);   /* v0288 counted bar */
  heal_pow := round(greatest(-0.5, public.soft_log(e_spi * 0.004 + g.heal_pow + coalesce((fx ->> 'heal_pow')::numeric, 0), 1.0) + coalesce((rf ->> 'heal_pow')::numeric, 0)), 3);  /* v0196 race */

  -- Resistances (fractions, max 75%). Physical comes from armor, poison from Vitality, the rest
  -- (magic) from Resolve.
  res := '{}'::jsonb;
  foreach t in array public.dmg_types() loop
    r := least(10, greatest(-10, coalesce((gres ->> t)::numeric, 0))) + coalesce((rf ->> ('res_' || t))::numeric, 0) + coalesce((rf ->> 'res_all')::numeric, 0);  /* v0196 race */
    if t = 'physical' then
      r := r + public.phys_res(def, c.level);
    elsif t = 'poison' then
      r := r + public.res_from(e_vit);
    else
      r := r + public.res_from(e_res) + least(10, greatest(-10, g.res_magic));
    end if;
    res := res || jsonb_build_object(t, round(greatest(-1, public.soft_up(r, 0.75)), 3));
  end loop;
  return next;
end $function$;

create or replace function pg_temp.ref_dismantle_yield(i inventory, t item_templates)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
AS $function$
declare tier int := public.tpl_tier(t); rr int := public.rarity_rank(coalesce(i.rarity, t.rarity));
        n int; x numeric; mat text; mat2 text; out jsonb := '{}'; big boolean; e int;
begin
  if t.slot in ('mount', 'tome', 'arrows') then return '{}'; end if;
  big := t.slot in ('chest', 'legs') or (t.slot = 'weapon' and (select hands from public.weapon_types where id = t.wtype) = 2);
  n := 1 + big::int + rr / 2 + (coalesce(i.quality, 'normal') in ('superior', 'masterwork'))::int + coalesce(i.upgrade, 0) / 3;
  x := (n - big::int * 0.5) * case when t.slot in ('belt', 'backpack', 'ring', 'necklace', 'artifact') then least(5, public.tier_bulk(tier)) else public.tier_bulk(tier) end / 3.0
       * case when t.slot = 'legs' then 0.33 when t.slot in ('head', 'shoulders', 'hands', 'feet') then 0.45 else 1 end;   /* v0364 */
  n := greatest(1, round(x));
  if t.slot = 'weapon' then
    if t.wtype in ('bow', 'qstaff', 'staff', 'wand', 'totem', 'lute', 'crossbow', 'deck', 'quill') then mat := 'plank';
    elsif t.wtype = 'grimoire' then mat := 'leather'; mat2 := 'herb';
    else mat := 'ingot'; end if;
  elsif t.tool_kind in ('fishrod', 'rod') then mat := 'plank';  /* v0407 */
  elsif t.slot in ('shield', 'tool') then mat := 'ingot';
  elsif t.slot = 'camp' then mat := case when t.camp_kind in ('spit', 'cauldron', 'oven') then 'ingot' when t.camp_kind = 'wards' then 'plank' when t.camp_kind = 'tent' then 'cloth' else 'leather' end;   /* v0385 */
  elsif t.slot = 'backpack' then mat := 'cloth'; mat2 := 'leather'; elsif t.slot = 'belt' then mat := 'leather';
  elsif t.slot in ('ring', 'necklace') then mat := 'gem';
  elsif t.slot = 'artifact' then mat := 'essence';
  elsif t.armor_type = 'heavy' then mat := 'ingot';
  elsif t.armor_type = 'medium' then mat := 'ingot'; mat2 := 'leather';
  elsif t.armor_type = 'robe' then mat := 'cloth';
  else mat := 'leather'; end if;
  if x < 0.75 and mat in ('ingot', 'plank', 'leather', 'cloth') then mat := case mat when 'ingot' then 'ore' when 'plank' then 'wood' when 'cloth' then 'rag' else 'hide' end; n := 2; mat2 := null; end if;   /* v0364 */
  if mat2 is not null and n > 1 then
    out := jsonb_build_object(mat || '_' || public.mat_no(tier), greatest(1, (n + 1) / 2), mat2 || '_' || public.mat_no(tier), greatest(1, n / 2));
  else
    out := jsonb_build_object(mat || '_' || public.mat_no(tier), n);
  end if;
  e := greatest(0, rr - 2) + (case when jsonb_typeof(i.ench) = 'object' then (select count(*) from jsonb_object_keys(i.ench)) else 0 end)::int
       + coalesce(i.enchanted, false)::int;
  if e > 0 then out := public.res_add(out, 'essence_' || public.mat_no(tier), e); end if;
  if rr >= 4 then out := public.res_add(out, 'cutgem_' || public.mat_no(tier), rr - 3); end if;
  if i.temper is not null and public.temper_units(t) >= 2 then out := public.res_add(out, i.temper, public.temper_units(t) / 2); end if;   /* v0364 temper */
  return (select jsonb_object_agg(key, value::numeric::int) from jsonb_each_text(out));
end $function$;
