-- v0.3.7: Physical Resistance from armor, Crown of Thorns reflect, specializations.
--
-- 1. Physical Resistance is real now. It comes from your armor rating (gear armor, Vitality,
--    a Warden's Strength and armor perks) with diminishing returns against your level:
--      phys_res = armor / (armor + 40 + 8 * level), at most 60% (gear res_physical can add more, total max 75%).
--    It replaces the old flat "half your armor" subtraction for physical blows, both in fights
--    and against the Briar King, so the number on the Hero tab is exactly what combat uses.
--    Elemental blows are unchanged (matching resistance, then a quarter of armor).
-- 2. Reflected damage: Thornguards no longer reflect the full blow just for their path. The
--    Crown of Thorns perk now grants it (reflect counted before armor and resistance), and any
--    Warden who reaches it at level 20 can take it. Without the Crown, thorns reflect what got through.
-- 3. Paths are presented as specializations: which set of skills you want to master.
--    New wording in errors and the log, skill-focused descriptions.
--
-- Numbers are first guesses. No hero data changes.

-- Physical Resistance from an armor rating at a given level. 0..0.60, overflow-safe.
create or replace function public.phys_res(armor numeric, lvl int) returns numeric
language sql immutable as $$
  select least(0.60, round(greatest(0, least(1e9, armor)) / (greatest(0, least(1e9, armor)) + 40 + 8 * greatest(1, lvl)), 4))
$$;

-- Does this hero own the Crown of Thorns perk?
create or replace function public.has_crown_of_thorns(cid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.character_perks cp join public.perks p on p.id = cp.perk_id
                  where cp.character_id = cid and cp.rank > 0 and p.name = 'Crown of Thorns')
$$;

-- Perks can carry a plain rule line shown under their bonus.
alter table public.perks add column if not exists rule text;

update public.perks
   set req_subclass = null,
       rule = 'Your reflected damage is counted from the full blow, before your armor and Physical Resistance soften it. Without the Crown, thorns only reflect the damage that gets through.',
       flavor = 'You and the briars are one now.'
 where id = 'wa_crown_of_thorns';

update public.subclasses set description = d from (values
  ('bulwark',       'Shield skills: Bastion, Fortress and Last Bastion. Raise shields, heal mid-fight and blunt every blow.'),
  ('thornguard',    'Briar skills: Briar Lash, Thorn Nova and Crown of Thorns. Lashes that drain life and thorns that shield you.'),
  ('warbringer',    'Heavy weapon skills: Cleave, Decapitate and Warlord''s Fury. Big swings that finish wounded foes.'),
  ('emberwright',   'Fire spells: Fireball, Inferno and Meteor. The biggest single hits in the valley, plus burning.'),
  ('hexweaver',     'Shadow spells: Soul Drain, Withering Curse and Soul Harvest. Curses that weaken foes and drain their life.'),
  ('rootcaller',    'Nature spells: Grasping Roots, Wild Growth and Ancient Wrath. Poison, healing and living vines that fight for you.'),
  ('sharpshooter',  'Bow skills: Piercing Shot, Killshot and Heartseeker. Guaranteed critical hits that grow on wounded prey.'),
  ('shadowstalker', 'Blade skills: Shadowstep, Thousand Cuts and Death Lotus. Flurries of quick cuts and slipping away.'),
  ('beastmaster',   'Pack skills: Maul, Pack Hunt and Alpha''s Call. Your wolves strike and stagger the enemy.')
) v(id, d) where subclasses.id = v.id;

create or replace function public.char_stats(cid uuid)
returns table (str int, agi int, intellect int, vit int, atk int, def int,
               max_hp int, crit numeric, dodge numeric, speed numeric, double numeric,
               gear_lifesteal numeric, res jsonb)
language plpgsql stable security definer set search_path = public as $$
declare
  c public.characters;
  g record;
  gres jsonb;
  primary_stat numeric; n_str numeric; n_agi numeric; n_int numeric; n_vit numeric;
  n_atk numeric; n_def numeric; n_hp numeric; r numeric; t text;
begin
  select * into c from public.characters where id = cid;
  -- Broken gear (durability 0) gives nothing.
  select coalesce(sum(round(tp.atk * i.quality_mult) + coalesce((i.bonus->>'atk')::numeric, 0)), 0) atk,
         coalesce(sum(round(tp.def * i.quality_mult) + coalesce((i.bonus->>'def')::numeric, 0)), 0) def,
         coalesce(sum(round(tp.str * i.quality_mult) + coalesce((i.bonus->>'str')::numeric, 0)), 0) str,
         coalesce(sum(round(tp.agi * i.quality_mult) + coalesce((i.bonus->>'agi')::numeric, 0)), 0) agi,
         coalesce(sum(round(tp.intellect * i.quality_mult) + coalesce((i.bonus->>'intellect')::numeric, 0)), 0) intellect,
         coalesce(sum(round(tp.vit * i.quality_mult) + coalesce((i.bonus->>'vit')::numeric, 0)), 0) vit,
         coalesce(sum(tp.speed + coalesce((i.bonus->>'speed')::numeric, 0)), 0) speed,
         coalesce(sum(coalesce((i.bonus->>'hp_pct')::numeric, 0)), 0) hp_pct,
         coalesce(sum(coalesce((i.bonus->>'crit')::numeric, 0)), 0) crit,
         coalesce(sum(coalesce((i.bonus->>'dodge')::numeric, 0)), 0) dodge,
         coalesce(sum(coalesce((i.bonus->>'double')::numeric, 0)), 0) dbl,
         coalesce(sum(coalesce((i.bonus->>'lifesteal')::numeric, 0)), 0) lifesteal,
         coalesce(sum(coalesce((i.bonus->>'res_magic')::numeric, 0)), 0) res_magic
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
  -- here or in battle math later (monsters have at most ~25k HP, so the caps never matter in play).
  n_str := least(10000000, c.str + g.str);  n_agi := least(10000000, c.agi + g.agi);
  n_int := least(10000000, c.intellect + g.intellect);  n_vit := least(10000000, c.vit + g.vit);
  str := n_str; agi := n_agi; intellect := n_int; vit := n_vit;
  primary_stat := case c.class when 'warden' then n_str when 'arcanist' then n_int else n_agi end;

  n_atk := g.atk + primary_stat * 2 + c.level
           + case c.class when 'arcanist' then trunc(n_int * 0.4) else 0 end;
  n_def := g.def + trunc(n_vit / 2) + case c.class when 'warden' then trunc(n_str / 3) else 0 end;
  n_hp  := 40 + n_vit * 8 + c.level * 5 + case c.class when 'warden' then 20 + c.level * 6 else 0 end;
  crit := 0.03 + least(1, agi * 0.005) + case c.class when 'ranger' then 0.05 else 0 end + least(1, g.crit);
  dodge := least(1, agi * 0.003) + least(1, g.dodge);

  atk    := greatest(0, least(100000,     round(n_atk * (1 + public.perk_bonus(cid, 'atk_pct')))));
  def    := greatest(0, least(100000,     round(n_def * (1 + public.perk_bonus(cid, 'def_pct')))));
  max_hp := greatest(1, least(1000000000, round(n_hp  * greatest(0, 1 + public.perk_bonus(cid, 'hp_pct') + g.hp_pct))));
  crit   := least(0.50, crit  + public.perk_bonus(cid, 'crit'));
  dodge  := least(0.35, dodge + public.perk_bonus(cid, 'dodge'));
  speed  := least(3.0, round(1 + least(10, agi * 0.02) + least(10, g.speed)
                       + least(0.50, public.perk_bonus(cid, 'double_strike')), 2));
  -- Chance that a basic attack lands twice: 2% + 0.25% per Agility + gear, max 35%.
  double := least(0.35, round(0.02 + least(1, agi * 0.0025) + least(1, g.dbl), 4));
  gear_lifesteal := least(1, g.lifesteal);

  -- Resistances (fractions, max 75%). Physical resistance now comes from armor (gear armor,
  -- Vitality, a Warden's Strength and armor perks, all already in def), see phys_res().
  res := '{}'::jsonb;
  foreach t in array public.dmg_types() loop
    r := least(10, greatest(-10, coalesce((gres ->> t)::numeric, 0)));
    if t = 'physical' then
      r := r + public.phys_res(def, c.level);
    elsif t = 'poison' then
      r := r + public.res_from(n_vit);
    elsif t <> 'physical' then
      r := r + public.res_from(n_int) + least(10, greatest(-10, g.res_magic));
    end if;
    res := res || jsonb_build_object(t, round(least(0.75, greatest(-1, r)), 3));
  end loop;
  return next;
end $$;

create or replace function public.battle_monster_strike(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare raw numeric; taken int; refl int; heavy boolean; absorbed int := 0; r numeric; dt text;
        tgt int; p jsonb; php int;
begin
  heavy := b.monster_heavy is not null and b.turn > 0 and b.turn % b.monster_heavy = 0;
  dt := coalesce(b.m_dmg_type, 'physical');
  if not b.stunned and not heavy then
    tgt := public.pet_alive(b);
    if tgt is not null and random() >= public.pet_target_chance() then tgt := null; end if;
  end if;
  if b.stunned then
    b.stunned := false;
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s is stunned and cannot strike.', public.mthe(b)));
  elsif tgt is not null then
    p := b.pets -> tgt;
    raw := b.monster_atk * (0.85 + random() * 0.3);
    if b.m_weak_turns > 0 then raw := raw * (1 - b.m_weak_pct); end if;
    if dt = 'physical' then
      taken := greatest(1, round(least(1e9, raw - coalesce((p ->> 'def')::numeric, 0) / 2.0)))::int;
    else
      taken := greatest(1, round(least(1e9, raw - coalesce((p ->> 'def')::numeric, 0) / 4.0)))::int;
    end if;
    php := greatest(0, (p ->> 'hp')::numeric - taken)::int;
    b.pets := jsonb_set(b.pets, array[tgt::text, 'hp'], to_jsonb(php));
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s turns on your %s and hits it for %s%s.',
      public.mthe(b), p ->> 'name', taken, public.dmg_word(dt)));
    if php <= 0 then
      b.log := b.log || public.log_entry(b.turn, 'pet', format('Your %s falls. It will be back for the next fight.', p ->> 'name'));
    end if;
  elsif random() < public.hn(b, 'dodge') then
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s attacks. You dodge.', public.mthe(b)));
  else
    raw := b.monster_atk * (0.85 + random() * 0.3) * case when heavy then 2 else 1 end;
    if b.m_weak_turns > 0 then raw := raw * (1 - b.m_weak_pct); end if;
    r := public.h_res(b, dt);
    if dt = 'physical' then
      -- Armor now works through Physical Resistance (in r), so it is not subtracted again.
      taken := greatest(1, round(raw * (1 - r)))::int;
    else
      taken := greatest(1, round(raw * (1 - r) - public.hn(b, 'def') / 4.0))::int;
    end if;
    if b.guarding then taken := greatest(1, round(taken * 0.5))::int; end if;
    if b.shield > 0 then
      absorbed := least(b.shield, taken);
      b.shield := b.shield - absorbed;
      taken := taken - absorbed;
    end if;
    b.hero_hp := greatest(0, b.hero_hp - taken);
    b.dmg_taken := least(2000000000, b.dmg_taken::bigint + taken)::int;
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s %s you for %s%s%s%s%s.',
      public.mthe(b), case when heavy then 'crushes' else 'hits' end, taken, public.dmg_word(dt),
      case when b.guarding then ' (defended, half)' else '' end,
      case when absorbed > 0 then format(', your shield absorbs %s', absorbed) else '' end,
      case when dt <> 'physical' and r >= 0.3 then ', you resist much of it' else '' end));
    if b.hero_hp <= 0 then
      b.status := 'lost';
      b.log := b.log || public.log_entry(b.turn, 'info', 'You fall.');
      return b;
    end if;
    -- Crown of Thorns: reflect from the full blow, before armor and resistance. Without it,
    -- thorns reflect only what got through.
    refl := round(least(1e9, case when public.has_crown_of_thorns(b.character_id) then raw else taken end
                   * public.hn(b, 'thorns') * (1 - public.m_res(b, 'physical'))))::int;
    if refl > 0 then
      b.dmg_dealt := least(2000000000, b.dmg_dealt::bigint + least(refl, b.monster_hp))::int;
      b.monster_hp := greatest(0, b.monster_hp - refl);
      b.log := b.log || public.log_entry(b.turn, 'pet', format('Your thorns tear it for %s.', refl));
      if b.monster_hp <= 0 then
        b.status := 'won';
        b.log := b.log || public.log_entry(b.turn, 'info', format('%s falls.', public.mthe(b)));
      end if;
    end if;
  end if;
  if b.m_weak_turns > 0 then b.m_weak_turns := b.m_weak_turns - 1; end if;
  return b;
end $$;

CREATE OR REPLACE FUNCTION public.attack_boss()
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.characters; st record; pk record; b public.world_boss; my_hp int;
  dmg int; crit boolean; taken int := 0; killed boolean := false;
  r record; share numeric; xp_r int; gold_r int; top uuid; drop_item text;
  cooldown constant interval := interval '30 seconds';
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.level < 3 then raise exception 'Reach level 3 before facing the Briar King'; end if;
  if c.last_boss_hit is not null and now() - c.last_boss_hit < cooldown then
    raise exception 'Catch your breath (% s)', ceil(extract(epoch from cooldown - (now() - c.last_boss_hit)));
  end if;
  my_hp := public.current_hp(c.id);
  if my_hp < 1 then raise exception 'You are too wounded. Rest a moment.'; end if;

  select * into b from public.world_boss where id = 1 for update;
  select * into st from public.char_stats(c.id);
  select * into pk from public.perk_set(c.id);
  dmg := greatest(1, round(st.atk * 3 * (1 + pk.boss_pct) * (0.85 + random() * 0.3)))::int;
  crit := random() < st.crit;
  if crit then dmg := round(dmg * (2 + pk.crit_dmg)); end if;
  dmg := least(dmg, b.hp)::int;

  if random() >= st.dodge then
    taken := greatest(1, round(b.level * 4 * (1 - pk.weaken) * (0.85 + random() * 0.3)
                                * (1 - least(0.75, greatest(-1, coalesce((st.res ->> 'physical')::numeric, 0))))))::int;
    taken := least(taken, my_hp - 1);
  end if;
  perform public.set_hp(c.id, my_hp - taken);
  update public.characters set last_boss_hit = now() where id = c.id;

  insert into public.boss_damage (generation, character_id, name, damage, hits)
  values (b.generation, c.id, c.name, dmg, 1)
  on conflict (generation, character_id)
  do update set damage = boss_damage.damage + excluded.damage, hits = boss_damage.hits + 1;

  update public.world_boss w set hp = w.hp - dmg where w.id = 1;

  if b.hp - dmg <= 0 then
    killed := true;
    select character_id into top from public.boss_damage
     where generation = b.generation order by damage desc limit 1;
    for r in select * from public.boss_damage where generation = b.generation loop
      share := r.damage::numeric / b.max_hp;
      xp_r := 40 + round(share * 2000)::int;
      gold_r := 20 + round(share * 800)::int;
      update public.characters set gold = gold + gold_r where id = r.character_id;
      perform public.write_log(r.character_id, 'boss',
        format('The %s has fallen! Your share: %s XP, %s gold.', b.name, xp_r, gold_r));
      perform public.give_xp(r.character_id, xp_r);
      if r.character_id = top or random() < 0.25 then
        select id into drop_item from public.item_templates
         where id in ('briar_crown','kingsthorn_blade','heartwood_charm') order by random() limit 1;
        insert into public.inventory (character_id, item_id) values (r.character_id, drop_item);
        perform public.write_log(r.character_id, 'loot', 'Loot from the Briar King: '
          || (select name from public.item_templates where id = drop_item) || '!');
      end if;
    end loop;
    perform public.system_chat(format('%s landed the final blow on the %s! It will regrow stronger.', c.name, b.name));
    update public.world_boss w
       set generation = w.generation + 1,
           max_hp = round(w.max_hp * 1.15),
           hp = round(w.max_hp * 1.15),
           spawned_at = now()
     where w.id = 1;
  end if;

  return json_build_object('damage', dmg, 'crit', crit, 'taken', taken, 'killed', killed);
end $function$;

CREATE OR REPLACE FUNCTION public.learn_perk_core(p_perk text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c public.characters; p public.perks; spent int; cur int; sub_name text;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  select * into p from public.perks where id = p_perk;
  if p.id is null then raise exception 'Unknown perk'; end if;
  if p.class <> c.class then raise exception 'That perk is not in your tree'; end if;
  select coalesce(sum(rank),0) into spent from public.character_perks where character_id = c.id;
  if spent >= public.perk_points_total(c.level) then raise exception 'No passive points left'; end if;
  select coalesce(max(rank),0) into cur from public.character_perks where character_id = c.id and perk_id = p.id;
  if cur >= p.max_rank then raise exception 'Already at max rank'; end if;
  if c.level < p.req_level then raise exception '% needs level %', p.name, p.req_level; end if;
  if p.req_subclass is not null and c.subclass is distinct from p.req_subclass then
    select name into sub_name from public.subclasses where id = p.req_subclass;
    raise exception '% needs the % specialization', p.name, sub_name;
  end if;
  -- It must touch a node the hero owns (in either direction). The root needs nothing.
  if cur = 0 and p.kind <> 'root' and not exists (
    select 1 from public.character_perks cp join public.perks o on o.id = cp.perk_id
     where cp.character_id = c.id and (o.id = any(p.links) or p.id = any(o.links))
  ) then
    raise exception 'Connect % to a node you already own first', p.name;
  end if;
  perform public.set_hp(c.id, public.current_hp(c.id));
  insert into public.character_perks (character_id, perk_id, rank) values (c.id, p.id, 1)
  on conflict (character_id, perk_id) do update set rank = character_perks.rank + 1;
end $function$;

create or replace function public.choose_subclass_core(p_subclass text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; s public.subclasses;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.level < 5 then raise exception 'Specializations unlock at level 5'; end if;
  if c.subclass is not null then raise exception 'You already have a specialization. Your class trainer can reset it.'; end if;
  select * into s from public.subclasses where id = p_subclass;
  if s.id is null or s.class <> c.class then raise exception 'That specialization is not for your class'; end if;
  update public.characters set subclass = s.id where id = c.id;
  perform public.write_log(c.id, 'level', format('You chose to specialize in %s skills.', s.name));
end $$;

insert into public.adventure_log (character_id, kind, body)
select id, 'info', 'Physical Resistance now comes from your armor and is shown on the Hero tab. Crown of Thorns now grants reflect from the full blow.'
  from public.characters;

revoke execute on function public.phys_res(numeric, int), public.has_crown_of_thorns(uuid),
  public.learn_perk_core(text), public.choose_subclass_core(text), public.char_stats(uuid),
  public.battle_monster_strike(public.battles)
  from public, anon, authenticated;
