-- v0.13.6: seven attributes, the Intelligence cut and the wider stat sheet.
--
-- * Three new attributes on heroes and items: Dexterity (dex), Spirit (spirit), Resolve (resolve).
--     Strength      power with heavy melee weapons, armor penetration, a little armor, block with a shield
--     Dexterity     power with bows, daggers, fists and quarterstaves, critical chance, accuracy
--     Agility       dodge, attack speed, double strike (no longer any damage)
--     Intelligence  spell power only (no longer mana or magic resistance)
--     Spirit        mana, mana recovery, healing power
--     Vitality      health, health recovery in a fight, poison resistance
--     Resolve       magic resistance, tenacity against what monsters leave on you
-- * One damage rule for everybody: attack = weapon + 1.5 x the weapon's attribute + level. Magic skills use
--   spell attack = weapon (in full for a staff, wand or grimoire, half otherwise) + 1.5 x Intelligence + level.
--   The old second multiplier from Intelligence (x1 + 2.5% per point) is gone, and skill tree bonuses to
--   skill and spell damage are capped at +100% together.
-- * Soft cap: an attribute above 20 + 4 per level counts at half value past that point.
-- * Lifesteal is capped at 15% and thorns at 30%.
-- * Every hero's attribute points are handed back once, to be spent again on the new sheet.
-- Re-runnable.

alter table public.characters add column if not exists dex int not null default 0;
alter table public.characters add column if not exists spirit int not null default 0;
alter table public.characters add column if not exists resolve int not null default 0;
alter table public.item_templates add column if not exists dex int not null default 0;
alter table public.item_templates add column if not exists spirit int not null default 0;
alter table public.item_templates add column if not exists resolve int not null default 0;
alter table public.item_templates add column if not exists req_dex int not null default 0;
alter table public.weapon_types add column if not exists scale text not null default 'str';
update public.weapon_types set scale = case when magic then 'int'
  when id in ('bow', 'pierce1', 'knuckles', 'gauntlet', 'qstaff') then 'dex' else 'str' end
 where scale is distinct from case when magic then 'int'
  when id in ('bow', 'pierce1', 'knuckles', 'gauntlet', 'qstaff') then 'dex' else 'str' end;

create table if not exists public.migration_flags (id text primary key, done_at timestamptz not null default now());

-- ---------------------------------------------------------------------------
-- One-time: hand every hero's attribute points back (worked out with the old four-attribute bases)
-- ---------------------------------------------------------------------------
do $$
declare r record; ob int[]; nb int[];
begin
  if exists (select 1 from public.migration_flags where id = 'v0136_attr_refund') then return; end if;
  for r in select * from public.characters loop
    ob := case r.class when 'warden' then array[7,3,2,7] when 'arcanist' then array[2,4,8,4]
                       when 'ranger' then array[3,8,2,5] when 'priest' then array[3,3,7,6]
                       when 'monk' then array[5,7,3,5] else array[4,4,4,5] end;
    nb := case r.class when 'warden' then array[7,3,2,7,3,2,4] when 'arcanist' then array[2,3,8,4,2,5,4]
                       when 'ranger' then array[3,6,2,5,8,2,2] when 'priest' then array[3,3,6,6,2,7,5]
                       when 'monk' then array[4,6,3,5,7,4,3] else array[4,4,4,5,4,3,3] end;
    update public.characters
       set stat_points = stat_points + greatest(0, (r.str + r.agi + r.intellect + r.vit) - (ob[1] + ob[2] + ob[3] + ob[4])),
           str = nb[1], agi = nb[2], intellect = nb[3], vit = nb[4], dex = nb[5], spirit = nb[6], resolve = nb[7],
           -- A hero with every point unspent must not keep fighting on its own: Auto-Battle stops here.
           auto_monster = null,
           action = case when action = 'hunt' then null else action end,
           action_zone = case when action = 'hunt' then null else action_zone end,
           action_ends_at = case when action = 'hunt' then null else action_ends_at end,
           action_started_at = case when action = 'hunt' then null else action_started_at end
     where id = r.id;
    perform public.write_log(r.id, 'info',
      'The world has been rebalanced. All of your attribute points and skill tree points are back for you to spend again'
      || case when r.auto_monster is not null then ', and Auto-Battle was stopped so you can rebuild first' else '' end
      || '. Open the Hero tab to spend them; the patch notes explain what changed.');
  end loop;
  insert into public.migration_flags (id) values ('v0136_attr_refund');
end $$;

-- One-time: move item attributes onto the new sheet. Finesse weapons trade Agility for Dexterity; other
-- gear splits Agility between the two, and a third of Intelligence on gear becomes Spirit.
do $$
begin
  if exists (select 1 from public.migration_flags where id = 'v0136_item_attrs') then return; end if;
  update public.item_templates t set dex = t.agi, agi = 0, req_dex = t.req_agi, req_agi = 0
   where t.slot = 'weapon' and t.wtype in ('bow', 'pierce1', 'knuckles', 'gauntlet', 'qstaff') and (t.agi > 0 or t.req_agi > 0);
  update public.item_templates t set dex = ceil(t.agi / 2.0)::int, agi = floor(t.agi / 2.0)::int
   where t.slot <> 'weapon' and t.agi > 0;
  update public.item_templates t set spirit = floor(t.intellect / 3.0)::int, intellect = t.intellect - floor(t.intellect / 3.0)::int
   where t.slot <> 'weapon' and t.intellect >= 3;
  insert into public.migration_flags (id) values ('v0136_item_attrs');
end $$;

-- ---------------------------------------------------------------------------
-- Bases and the soft cap
-- ---------------------------------------------------------------------------
-- {str, agi, intellect, vit, dex, spirit, resolve}
create or replace function public.class_base(cls text) returns int[] language sql immutable as $$
  select case cls when 'warden' then array[7,3,2,7,3,2,4] when 'arcanist' then array[2,3,8,4,2,5,4]
                  when 'ranger' then array[3,6,2,5,8,2,2] when 'priest' then array[3,3,6,6,2,7,5]
                  when 'monk' then array[4,6,3,5,7,4,3] else array[4,4,4,5,4,3,3] end
$$;

create or replace function public.attr_cap(lvl int) returns int language sql immutable as $$
  select 20 + 4 * greatest(1, lvl)
$$;
-- What an attribute is worth: in full up to the cap, at half value above it.
create or replace function public.attr_eff(x numeric, lvl int) returns numeric language sql immutable as $$
  select least(greatest(0, x), public.attr_cap(lvl)) + greatest(0, x - public.attr_cap(lvl)) * 0.5
$$;

-- New heroes (and any insert that leaves them out) get the new attributes of their class.
create or replace function public.characters_new_attrs() returns trigger language plpgsql as $$
declare nb int[] := public.class_base(new.class);
begin
  if new.dex = 0 and new.spirit = 0 and new.resolve = 0 then
    new.dex := nb[5]; new.spirit := nb[6]; new.resolve := nb[7];
  end if;
  return new;
end $$;
drop trigger if exists characters_new_attrs on public.characters;
create trigger characters_new_attrs before insert on public.characters
  for each row execute function public.characters_new_attrs();

-- Kept for old callers (the argument keeps its old name); mana now comes from Spirit (char_stats.max_mana).
create or replace function public.max_mana(intellect int, lvl int, cls text) returns int language sql immutable as $$
  select 30 + greatest(0, intellect) * 4 + lvl * 2 + case cls when 'arcanist' then 20 when 'priest' then 25 when 'monk' then 10 else 0 end
$$;
-- The old Intelligence multipliers no longer exist: both are 1 for any value.
create or replace function public.magic_power(intellect int) returns numeric language sql immutable as $$ select 1::numeric $$;
create or replace function public.skill_power(intellect int) returns numeric language sql immutable as $$ select 1::numeric $$;

-- ---------------------------------------------------------------------------
-- The stat sheet
-- ---------------------------------------------------------------------------
-- What a hero's subclass adds to the sheet (v0.13.8 fills this in; nothing until then).
do $do$
begin
  if to_regprocedure('public.role_fx(uuid)') is null then
    execute 'create function public.role_fx(cid uuid) returns jsonb language sql stable as $x$ select ''{}''::jsonb $x$';
  end if;
end $do$;

drop function if exists public.char_stats(uuid);
create function public.char_stats(cid uuid)
returns table(str int, agi int, intellect int, vit int, atk int, def int, max_hp int, crit numeric, dodge numeric,
              speed numeric, double numeric, gear_lifesteal numeric, res jsonb,
              dex int, spirit int, resolve int, matk int, max_mana int, scale text, cap int,
              acc numeric, pen numeric, spen numeric, block numeric, tenacity numeric,
              regen numeric, mregen numeric, heal_pow numeric)
language plpgsql stable security definer set search_path = public as $$
declare
  c public.characters;
  g record; hi jsonb; gres jsonb;
  n_str numeric; n_agi numeric; n_int numeric; n_vit numeric; n_dex numeric; n_spi numeric; n_res numeric;
  e_str numeric; e_agi numeric; e_int numeric; e_vit numeric; e_dex numeric; e_spi numeric; e_res numeric;
  n_atk numeric; n_matk numeric; n_def numeric; n_hp numeric; wpn numeric; r numeric; t text; pw numeric;
  fists boolean; staffed boolean; style numeric := 0; shields int; wt text; fx jsonb;
  f_dmg numeric; 
begin
  select * into c from public.characters where id = cid;
  hi := public.gear_info(cid);
  fx := coalesce(public.role_fx(cid), '{}'::jsonb);
  f_dmg := greatest(-0.5, least(0.5, coalesce((fx ->> 'dmg_pct')::numeric, 0)));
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
         coalesce(sum(coalesce((i.bonus->>'hp_pct')::numeric, 0)), 0) hp_pct,
         coalesce(sum(coalesce((i.bonus->>'crit')::numeric, 0)), 0) crit,
         coalesce(sum(coalesce((i.bonus->>'dodge')::numeric, 0)), 0) dodge,
         coalesce(sum(coalesce((i.bonus->>'double')::numeric, 0)), 0) dbl,
         coalesce(sum(coalesce((i.bonus->>'lifesteal')::numeric, 0)), 0) lifesteal,
         coalesce(sum(coalesce((i.bonus->>'res_magic')::numeric, 0)), 0) res_magic,
         coalesce(sum(coalesce((i.bonus->>'acc')::numeric, 0)), 0) acc,
         coalesce(sum(coalesce((i.bonus->>'pen')::numeric, 0)), 0) pen,
         coalesce(sum(coalesce((i.bonus->>'spen')::numeric, 0)), 0) spen,
         coalesce(sum(coalesce((i.bonus->>'block')::numeric, 0)), 0) block,
         coalesce(sum(coalesce((i.bonus->>'tenacity')::numeric, 0)), 0) tenacity,
         coalesce(sum(coalesce((i.bonus->>'regen')::numeric, 0)), 0) regen,
         coalesce(sum(coalesce((i.bonus->>'mregen')::numeric, 0)), 0) mregen,
         coalesce(sum(coalesce((i.bonus->>'heal_pow')::numeric, 0)), 0) heal_pow,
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
  n_str := least(10000000, c.str + g.str);  n_agi := least(10000000, c.agi + g.agi);
  n_int := least(10000000, c.intellect + g.intellect);  n_vit := least(10000000, c.vit + g.vit);
  n_dex := least(10000000, c.dex + g.dex);  n_spi := least(10000000, c.spirit + g.spirit);
  n_res := least(10000000, c.resolve + g.resolve);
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
  pw := case scale when 'int' then e_int when 'dex' then e_dex else e_str end;
  if fists then style := style + public.perk_bonus(cid, 'unarmed'); end if;
  if staffed then style := style + public.perk_bonus(cid, 'staff'); end if;

  wpn := greatest(0, g.atk - (hi ->> 'raw_atk')::numeric + (hi ->> 'atk')::numeric)
         -- A Monk's fists hit like a weapon of their level.
         + case when c.class = 'monk' and fists then 3 + trunc(c.level * 1.5) else 0 end;
  n_atk  := wpn + pw * 1.5 + c.level;
  n_matk := wpn * case when scale = 'int' then 1 else 0.5 end + e_int * 1.5 + c.level;
  n_def := g.def + trunc(n_vit / 2) + trunc(e_str / 4) + case c.class when 'monk' then trunc(e_agi / 4) else 0 end;
  n_hp  := 40 + n_vit * 10 + c.level * 8 + case c.class when 'warden' then 20 + c.level * 6
                                                  when 'monk' then 10 + c.level * 3 when 'priest' then 10 + c.level * 2 else 0 end;
  crit := 0.03 + least(1, e_dex * 0.0025) + case c.class when 'ranger' then 0.05 else 0 end + least(1, g.crit) + (hi ->> 'crit')::numeric
          + coalesce((fx ->> 'crit')::numeric, 0);
  dodge := greatest(0, case when c.class = 'monk' then 0.03 else 0 end + least(1, e_agi * 0.003) + least(1, g.dodge) + (hi ->> 'dodge')::numeric
          + coalesce((fx ->> 'dodge')::numeric, 0));

  -- A subclass may reward fighting behind a shield (Guardian).
  if g.shields > 0 then f_dmg := least(0.5, f_dmg + coalesce((fx ->> 'shield_dmg')::numeric, 0)); end if;
  atk    := greatest(0, least(100000,     round(n_atk  * (1 + public.perk_bonus(cid, 'atk_pct') + style) * (1 + f_dmg))));
  matk   := greatest(0, least(100000,     round(n_matk * (1 + public.perk_bonus(cid, 'atk_pct')) * (1 + f_dmg))));
  def    := greatest(0, least(100000,     round(n_def * (1 + public.perk_bonus(cid, 'def_pct')) * (1 + coalesce((fx ->> 'def_pct')::numeric, 0)))));
  max_hp := greatest(1, least(1000000000, round(n_hp  * greatest(0, 1 + public.perk_bonus(cid, 'hp_pct') + g.hp_pct + (hi ->> 'hp_pct')::numeric + coalesce((fx ->> 'hp_pct')::numeric, 0)))));
  crit   := least(0.50, crit  + public.perk_bonus(cid, 'crit'));
  dodge  := least(0.35, dodge + public.perk_bonus(cid, 'dodge'));
  speed  := least(2.5, greatest(0.3, round((hi ->> 'speed_mult')::numeric * (1 + least(10, e_agi * 0.006) + least(10, g.speed)
                       + least(0.50, public.perk_bonus(cid, 'double_strike'))) + (hi ->> 'speed_add')::numeric + coalesce((fx ->> 'speed')::numeric, 0), 2)));
  -- Chance that a basic attack lands twice: 2% + 0.25% per Agility + gear, max 35%.
  double := least(0.35, round(0.02 + least(1, e_agi * 0.0025) + least(1, g.dbl) + (hi ->> 'double')::numeric + coalesce((fx ->> 'double')::numeric, 0), 4));
  gear_lifesteal := least(1, g.lifesteal);

  max_mana := least(1000000000, round(30 + n_spi * 4 + c.level * 2 + least(1e8, g.mana)
              + case c.class when 'arcanist' then 20 when 'priest' then 25 when 'monk' then 10 else 0 end))::int;
  acc      := round(least(0.30, e_dex * 0.001 + least(1, g.acc) + coalesce((fx ->> 'acc')::numeric, 0)), 3);
  pen      := round(least(0.30, e_str * 0.001 + least(1, g.pen)), 3);
  spen     := round(least(0.30, least(1, g.spen) + greatest(0, public.perk_bonus(cid, 'spen')) + coalesce((fx ->> 'spen')::numeric, 0)), 3);
  shields  := g.shields;
  block    := case when shields > 0 then round(least(0.40, 0.10 * shields + e_str * 0.001 + least(1, g.block) + coalesce((fx ->> 'block')::numeric, 0)), 3) else 0 end;
  tenacity := round(least(0.60, e_res / (e_res + 120) + least(1, g.tenacity) + coalesce((fx ->> 'tenacity')::numeric, 0)), 3);
  regen    := round(least(0.03, e_vit * 0.0001 + least(1, g.regen)), 4);
  mregen   := round(least(0.15, 0.05 + e_spi * 0.0005 + least(1, g.mregen) + coalesce((fx ->> 'mregen')::numeric, 0)), 4);
  heal_pow := round(greatest(-0.5, least(1.0, e_spi * 0.004 + least(1, g.heal_pow) + coalesce((fx ->> 'heal_pow')::numeric, 0))), 3);

  -- Resistances (fractions, max 75%). Physical comes from armor, poison from Vitality, the rest
  -- (magic) from Resolve.
  res := '{}'::jsonb;
  foreach t in array public.dmg_types() loop
    r := least(10, greatest(-10, coalesce((gres ->> t)::numeric, 0)));
    if t = 'physical' then
      r := r + public.phys_res(def, c.level);
    elsif t = 'poison' then
      r := r + public.res_from(e_vit);
    else
      r := r + public.res_from(e_res) + least(10, greatest(-10, g.res_magic));
    end if;
    res := res || jsonb_build_object(t, round(least(0.75, greatest(-1, r)), 3));
  end loop;
  return next;
end $$;
revoke execute on function public.char_stats(uuid) from public, anon;
grant execute on function public.char_stats(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Fights read the new sheet
-- ---------------------------------------------------------------------------
create or replace function public.battle_new(cid uuid, mid text, p_mode text, p_at timestamptz default now(), p_ambush boolean default false)
returns public.battles language plpgsql security definer set search_path = public as $$
declare c public.characters; m public.monsters; st record; pk record; snap jsonb; b public.battles; gi jsonb;
begin
  select * into c from public.characters where id = cid;
  select * into m from public.monsters where id = mid;
  select * into st from public.char_stats(cid);
  select * into pk from public.perk_set(cid);
  gi := public.gear_info(cid);
  snap := to_jsonb(st) || to_jsonb(pk)
          || jsonb_build_object('class', c.class, 'level', c.level, 'subclass', c.subclass, 'name', c.name, 'gear', gi,
                                'lifesteal', least(0.15, pk.lifesteal + st.gear_lifesteal),
                                -- Magic skills strike with spell attack: this is its ratio to plain attack.
                                'magic', round(st.matk::numeric / greatest(1, st.atk) * (1 + coalesce((gi ->> 'spell_bonus')::numeric, 0)), 3),
                                'skill_power', 1,
                                'max_mana', st.max_mana);
  insert into public.battles (character_id, monster_id, monster_name, monster_level, monster_atk, mode, kind,
                              ambush, monster_heavy, hero_hp, hero_max_hp, monster_hp, monster_max_hp, hero, log,
                              started_at, mana, max_mana, m_dmg_type, m_res)
  values (cid, m.id, m.name, m.level, round(m.atk * (1 - pk.weaken), 2), p_mode, m.kind,
          p_ambush, m.heavy_every, public.hp_at(cid, p_at), st.max_hp, m.hp, m.hp, snap,
          jsonb_build_array(public.log_entry(case when p_ambush then 0 else 1 end, 'info',
            case when p_ambush then format('Ambush! %s%s (lv %s) leaps at you.',
                                           case when m.name like 'The %' then '' else 'A ' end, m.name, m.level)
                 when m.kind = 'boss' then format('%s (lv %s) rises before you.', m.name, m.level)
                 else format('%s%s (lv %s) blocks your path.',
                             case when m.name like 'The %' then '' else 'A ' end, m.name, m.level) end)),
          p_at, st.max_mana, st.max_mana, m.dmg_type, m.resist)
  returning * into b;
  if p_ambush then
    b := public.battle_monster_strike(b);
  end if;
  if b.status = 'active' then
    b := public.battle_begin_turn(b);
  end if;
  perform public.battle_save(b);
  if b.status <> 'active' then
    b := public.battle_conclude(b);
  end if;
  return b;
end $$;

-- Skill tree bonuses to skill and spell damage: at most +100% together.
create or replace function public.battle_amp_on_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare sk numeric; sp numeric; ra numeric; t text; sub2 text;
begin
  if new.character_id is null or new.hero is null or jsonb_typeof(new.hero) <> 'object' then return new; end if;
  sk := least(1, greatest(-0.9, public.perk_bonus(new.character_id, 'skill_pct')));
  sp := least(1, greatest(-0.9, public.perk_bonus(new.character_id, 'spell_pct')));
  ra := least(0.75, greatest(0, public.perk_bonus(new.character_id, 'res_all')));
  select subclass2 into sub2 from public.characters where id = new.character_id;
  new.hero := new.hero || jsonb_build_object('skill_pct', sk, 'spell_pct', sp, 'res_all', ra, 'subclass2', sub2);
  if sk <> 0 or sp <> 0 then
    if new.hero ? 'magic' then
      new.hero := jsonb_set(new.hero, '{magic}', to_jsonb(round(coalesce((new.hero ->> 'magic')::numeric, 1) * (1 + least(1, greatest(-0.9, sk + sp))), 3)));
    end if;
    if new.hero ? 'skill_power' then
      new.hero := jsonb_set(new.hero, '{skill_power}', to_jsonb(round(coalesce((new.hero ->> 'skill_power')::numeric, 1) * (1 + sk), 3)));
    end if;
  end if;
  if ra > 0 and jsonb_typeof(new.hero -> 'res') = 'object' then
    for t in select unnest(array['physical','fire','frost','lightning','poison','shadow','arcane']) loop
      new.hero := jsonb_set(new.hero, array['res', t],
        to_jsonb(least(0.75, coalesce((new.hero -> 'res' ->> t)::numeric, 0) + ra)));
    end loop;
  end if;
  return new;
end $$;

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;  -- already patched
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- Spirit makes your own healing and shields stronger.
select pg_temp.patch('public.battle_use_skill_core(public.battles, public.skills)'::regprocedure,
$a$round(b.hero_max_hp * sk.heal_pct)::int);$a$,
$b$round(b.hero_max_hp * sk.heal_pct * (1 + public.hn(b, 'heal_pow')))::int);$b$);
select pg_temp.patch('public.battle_use_skill_core(public.battles, public.skills)'::regprocedure,
$a$round(b.hero_max_hp::numeric * sk.shield_pct))::int;$a$,
$b$round(b.hero_max_hp::numeric * sk.shield_pct * (1 + public.hn(b, 'heal_pow'))))::int;$b$);

-- Mana everywhere comes from the sheet.
select pg_temp.patch('public.mana_at(uuid, timestamp with time zone)'::regprocedure,
$a$m := public.max_mana(st.intellect, c.level, c.class);$a$, $b$m := st.max_mana;$b$);
select pg_temp.patch('public.get_my_state_core()'::regprocedure,
$a$'max_mana', public.max_mana(st.intellect, c.level, c.class),$a$, $b$'max_mana', st.max_mana,$b$);
select pg_temp.patch('public.get_my_state_core()'::regprocedure,
$a$'magic_power', round(public.magic_power(st.intellect) * (1 + coalesce((public.gear_info(c.id) ->> 'spell_bonus')::numeric, 0)), 3),$a$,
$b$'magic_power', round(st.matk::numeric / greatest(1, st.atk) * (1 + coalesce((public.gear_info(c.id) ->> 'spell_bonus')::numeric, 0)), 3),$b$);

-- The world boss: the same power rule as a normal fight.
select pg_temp.patch('public.attack_boss(text)'::regprocedure,
$a$v_max := public.max_mana(st.intellect, c.level, c.class);$a$, $b$v_max := st.max_mana;$b$);
select pg_temp.patch('public.attack_boss(text)'::regprocedure,
$a$      pw := public.magic_power(st.intellect) * (1 + coalesce((gi ->> 'spell_bonus')::numeric, 0))
            * (1 + least(5, greatest(-0.9, public.perk_bonus(c.id, 'skill_pct')))
                 + least(5, greatest(-0.9, public.perk_bonus(c.id, 'spell_pct'))));
    else
      pw := public.skill_power(st.intellect) * (1 + least(5, greatest(-0.9, public.perk_bonus(c.id, 'skill_pct'))));$a$,
$b$      pw := st.matk::numeric / greatest(1, st.atk) * (1 + coalesce((gi ->> 'spell_bonus')::numeric, 0))
            * (1 + least(1, greatest(-0.9, public.perk_bonus(c.id, 'skill_pct') + public.perk_bonus(c.id, 'spell_pct'))));
    else
      pw := 1 + least(1, greatest(-0.9, public.perk_bonus(c.id, 'skill_pct')));$b$);

-- Duels and sieges: the better of attack and spell attack, no extra Intelligence multiplier.
select pg_temp.patch('public.pvp_fighter(uuid, text)'::regprocedure,
$a$'atk', round(s.atk * case when magic then 1 + 0.015 * s.intellect else 1 end, 2),$a$,
$b$'atk', round(greatest(s.atk, case when magic then s.matk else 0 end)::numeric, 2),$b$);
select pg_temp.patch('public.siege_strike()'::regprocedure,
$a$round((st.atk + st.intellect) * 3 * (0.85 + random() * 0.3))$a$,
$b$round(greatest(st.atk, st.matk) * 3 * (0.85 + random() * 0.3))$b$);

-- ---------------------------------------------------------------------------
-- Spending and resetting points
-- ---------------------------------------------------------------------------
create or replace function public.allocate_stat(p_stat text, p_amount int) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters;
begin
  if p_stat not in ('str','agi','intellect','vit','dex','spirit','resolve') then raise exception 'Unknown stat'; end if;
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if p_amount < 1 or p_amount > c.stat_points then raise exception 'Not enough stat points'; end if;
  perform public.set_hp(c.id, public.current_hp(c.id));
  execute format('update public.characters set %I = %I + $1, stat_points = stat_points - $1 where id = $2',
                 p_stat, p_stat)
    using p_amount, c.id;
end $$;

create or replace function public.trainer_reset_stats() returns int
language plpgsql security definer set search_path = public as $$
declare c public.characters; b int[]; refund int; cost int;
begin
  c := public.city_require('trainer', null);
  if c.class is not null and (select npc from public.city_spots where id = c.city_spot) is distinct from c.class then
    raise exception 'Only the % trainer can reset %', public.class_name(c.class), public.class_a(c.class);
  end if;
  b := public.class_base(c.class);
  refund := (c.str + c.agi + c.intellect + c.vit + c.dex + c.spirit + c.resolve) - (b[1] + b[2] + b[3] + b[4] + b[5] + b[6] + b[7]);
  if refund <= 0 then raise exception 'Nothing to reset. Your stats are already at the base'; end if;
  cost := public.reset_stats_cost(c.level);
  if c.gold < cost then raise exception 'Resetting your stats costs % gold', cost; end if;
  perform public.set_hp(c.id, public.current_hp(c.id));
  update public.characters
     set str = b[1], agi = b[2], intellect = b[3], vit = b[4], dex = b[5], spirit = b[6], resolve = b[7],
         stat_points = stat_points + refund, gold = gold - cost
   where id = c.id;
  update public.characters set hp = least(hp, (select max_hp from public.char_stats(c.id))) where id = c.id;
  perform public.write_log(c.id, 'info', format('Your trainer works the habits out of you. %s stat points to spend again (%s gold).', refund, cost));
  return cost;
end $$;

select pg_temp.patch('public.initiate_class(uuid, text)'::regprocedure,
$a$refund := greatest(0, (c.str + c.agi + c.intellect + c.vit) - (old_base[1] + old_base[2] + old_base[3] + old_base[4]));$a$,
$b$refund := greatest(0, (c.str + c.agi + c.intellect + c.vit + c.dex + c.spirit + c.resolve)
                       - (old_base[1] + old_base[2] + old_base[3] + old_base[4] + old_base[5] + old_base[6] + old_base[7]));$b$);
select pg_temp.patch('public.initiate_class(uuid, text)'::regprocedure,
$a$str = nb[1], agi = nb[2], intellect = nb[3], vit = nb[4],$a$,
$b$str = nb[1], agi = nb[2], intellect = nb[3], vit = nb[4], dex = nb[5], spirit = nb[6], resolve = nb[7],$b$);
select pg_temp.patch('public.get_town()'::regprocedure,
$a$'stats_spent', greatest(0, (c.str + c.agi + c.intellect + c.vit) - (b[1] + b[2] + b[3] + b[4])),$a$,
$b$'stats_spent', greatest(0, (c.str + c.agi + c.intellect + c.vit + c.dex + c.spirit + c.resolve) - (b[1] + b[2] + b[3] + b[4] + b[5] + b[6] + b[7])),$b$);

-- ---------------------------------------------------------------------------
-- Items
-- ---------------------------------------------------------------------------
create or replace function public.gear_req_error(cid uuid, t public.item_templates) returns text
language plpgsql stable security definer set search_path = public as $$
declare s record; miss text[] := '{}';
begin
  select * into s from public.char_stats(cid);
  if t.req_str > s.str then miss := miss || format('%s Strength', t.req_str); end if;
  if t.req_agi > s.agi then miss := miss || format('%s Agility', t.req_agi); end if;
  if t.req_dex > s.dex then miss := miss || format('%s Dexterity', t.req_dex); end if;
  if t.req_int > s.intellect then miss := miss || format('%s Intellect', t.req_int); end if;
  if t.prof is not null and public.prof_level(cid, t.prof) < t.prof_level then
    miss := miss || format('%s %s', (select name from public.proficiencies where id = t.prof), t.prof_level);
  end if;
  if cardinality(miss) = 0 then return null; end if;
  return format('You need %s for the %s', array_to_string(miss, ' and '), t.name);
end $$;

create or replace function public.item_power(i public.inventory, t public.item_templates) returns numeric
language sql immutable as $$
  select round((coalesce(t.atk, 0) + coalesce(t.def, 0)) * coalesce(i.quality_mult, 1))
       + coalesce((i.bonus ->> 'atk')::numeric, 0) + coalesce((i.bonus ->> 'def')::numeric, 0)
       + coalesce(t.spell_power, 0) * coalesce(i.quality_mult, 1) * 200
       + coalesce(t.capacity, 0) * coalesce(i.quality_mult, 1) * 5
       + (coalesce(t.str, 0) + coalesce(t.agi, 0) + coalesce(t.intellect, 0) + coalesce(t.vit, 0)
          + coalesce(t.dex, 0) + coalesce(t.spirit, 0) + coalesce(t.resolve, 0)) * coalesce(i.quality_mult, 1) * 2
       + (select coalesce(sum(case when e.key in ('str', 'agi', 'intellect', 'vit', 'dex', 'spirit', 'resolve') then e.value::numeric * 2 else 0 end), 0)
            from jsonb_each_text(case when jsonb_typeof(i.bonus) = 'object' then i.bonus else '{}' end) e)
$$;

-- Nobody keeps more health than the new sheet allows.
update public.characters c set hp = least(c.hp, (select s.max_hp from public.char_stats(c.id) s))
 where c.hp > (select s.max_hp from public.char_stats(c.id) s);
