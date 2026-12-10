-- v0.11.9: weapon and armor proficiencies give combat bonuses per level (Arsen's update 7, point 9).
-- Numbers are guesses. Safe to run again.
-- * Weapon proficiency: +0.5% attack per level of the proficiency of what you hold (two weapons:
--   the average of the two), up to +50% at 100. Bare hands or only knuckles/gauntlets: Unarmed combat.
--   Wands, magic staves and grimoires also add +0.5% spell damage per level.
-- * Armor proficiency: +0.4% armor per level, weighted by how much armor each worn piece gives
--   (all heavy plate at Heavy armor 100 = +40% armor). Shields count with Heavy armor.
-- The bonuses join the skill tree's atk_pct, spell_pct and def_pct, so they show in your stats and
-- count in every fight.

create or replace function public.prof_combat_bonus(cid uuid, eff text) returns numeric
language plpgsql stable security definer set search_path = public as $$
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
     where i.character_id = cid and i.equip_slot in ('hand1', 'hand2') and t.wtype in ('wand', 'staff', 'grimoire')
       and t.prof is not null and coalesce(i.durability, 1) > 0;
  elsif eff = 'def_pct' then
    select coalesce(sum(greatest(1, t.def * i.quality_mult) * public.prof_level(cid, case when t.slot = 'shield' then 'heavy_armor' else t.prof end))
                    / nullif(sum(greatest(1, t.def * i.quality_mult)), 0), 0) * 0.004 into v
      from public.inventory i join public.item_templates t on t.id = i.item_id
     where i.character_id = cid and i.equip_slot is not null and ((t.armor_type is not null and t.prof is not null) or t.slot = 'shield')
       and coalesce(i.durability, 1) > 0;
  end if;
  return coalesce(v, 0);
end $$;

do $$
begin
  if to_regproc('public.perk_bonus_v0110') is null then
    alter function public.perk_bonus(uuid, text) rename to perk_bonus_v0110;
  end if;
end $$;
create or replace function public.perk_bonus(cid uuid, eff text) returns numeric
language sql stable security definer set search_path = public as $$
  select public.perk_bonus_v0110(cid, eff)
       + case when eff in ('atk_pct', 'spell_pct', 'def_pct') then public.prof_combat_bonus(cid, eff) else 0 end
$$;
revoke execute on function public.perk_bonus_v0110(uuid, text), public.prof_combat_bonus(uuid, text) from public, anon, authenticated;

-- get_my_state: show the bonuses (prof_combat) next to the hero's stats.
create or replace function public.get_my_state() returns json
language plpgsql stable security definer set search_path = public as $$
declare s jsonb; cid uuid;
begin
  s := public.get_my_state_v0110()::jsonb;
  if s is null then return null; end if;
  cid := (s -> 'character' ->> 'id')::uuid;
  if jsonb_typeof(s -> 'inventory') = 'array' then
    s := jsonb_set(s, '{inventory}', (
      select coalesce(jsonb_agg(case when i.id is not null and not i.equipped
                                     then e || jsonb_build_object('salvage', public.dismantle_yield(i, t))
                                     else e end order by x.ord), '[]'::jsonb)
        from jsonb_array_elements(s -> 'inventory') with ordinality x(e, ord)
        left join public.inventory i on i.id = (x.e ->> 'id')::bigint
        left join public.item_templates t on t.id = i.item_id));
  end if;
  s := s || jsonb_build_object('auto_salvage', (select auto_salvage from public.characters where id = cid),
    'prof_combat', jsonb_build_object('atk_pct', round(public.prof_combat_bonus(cid, 'atk_pct'), 4),
                                      'spell_pct', round(public.prof_combat_bonus(cid, 'spell_pct'), 4),
                                      'def_pct', round(public.prof_combat_bonus(cid, 'def_pct'), 4)));
  return s::json;
end $$;
