-- v0.19.3: more of the game's data is translatable: tree node rules and branch names, sigil "fits" lines,
-- summon names, class role lines and the System channel's game announcements join the Localization tab's content list.

-- Every translatable text from the game's data tables: [category, English text, where it is used].
create or replace function public.admin_tr_content() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare who text := public.admin_check();
begin
  return (
    with src(cat, txt, place) as (
      select 'Items', name, 'Item: ' || id from public.item_templates
      union all select 'Items', flavor, 'Item flavor: ' || name from public.item_templates
      union all select 'Items', name, 'Consumable: ' || id from public.consumables
      union all select 'Items', flavor, 'Consumable flavor: ' || name from public.consumables
      union all select 'Items', name, 'Resource: ' || id from public.resources
      union all select 'Items', name, 'Horse: ' || id from public.mounts
      union all select 'Items', flavor, 'Horse flavor: ' || name from public.mounts
      union all select 'Items', name, 'Recipe' from public.recipes
      union all select 'Items', name, 'Rune: ' || id from public.rune_kinds
      union all select 'Items', blurb, 'Rune: ' || name from public.rune_kinds
      union all select 'Items', name, 'Curse: ' || id from public.curses
      union all select 'Items', blurb, 'Curse: ' || name from public.curses
      union all select 'Items', name, 'Weapon type: ' || id from public.weapon_types
      union all select 'Items', blurb, 'Weapon type: ' || name from public.weapon_types
      union all select 'Skills', name, 'Skill: ' || id from public.skills
      union all select 'Skills', description, 'Skill: ' || name from public.skills
      union all select 'Skills', summon, 'Summon of skill: ' || name from public.skills
      union all select 'Skills', name, 'Sigil: ' || id from public.sigils
      union all select 'Skills', fits, 'Sigil fits: ' || name from public.sigils
      union all select 'Skills', description, 'Sigil: ' || name from public.sigils
      union all select 'Skill tree', name, 'Tree node: ' || id from public.perks
      union all select 'Skill tree', flavor, 'Tree node: ' || name from public.perks
      union all select 'Skill tree', rule, 'Tree node rule: ' || name from public.perks
      union all select 'Skill tree', branch, 'Tree branch' from public.perks
      union all select 'Skill tree', name, 'Mastery: ' || id from public.masteries
      union all select 'Skill tree', flavor, 'Mastery: ' || name from public.masteries
      union all select 'Skill tree', name, 'Subclass: ' || id from public.subclasses
      union all select 'Skill tree', description, 'Subclass: ' || name from public.subclasses
      union all select 'Skill tree', name, 'Class role' from public.class_roles
      union all select 'Skill tree', role, 'Class role: ' || name from public.class_roles
      union all select 'Skill tree', blurb, 'Class role: ' || name from public.class_roles
      union all select 'Skill tree', name, 'Training' from public.trainings
      union all select 'Skill tree', blurb, 'Training: ' || name from public.trainings
      union all select 'Skill tree', name, 'Proficiency: ' || id from public.proficiencies
      union all select 'Skill tree', blurb, 'Proficiency: ' || name from public.proficiencies
      union all select 'Monsters', name, 'Monster: ' || id from public.monsters
      union all select 'Monsters', flavor, 'Monster flavor: ' || name from public.monsters
      union all select 'Monsters', name, 'Monster move' from public.monster_moves
      union all select 'Monsters', blurb, 'Monster move: ' || name from public.monster_moves
      union all select 'Monsters', name, 'Monster trait' from public.monster_traits
      union all select 'Monsters', blurb, 'Monster trait: ' || name from public.monster_traits
      union all select 'Monsters', name, 'World boss' from public.world_boss
      union all select 'Places', name, 'Land: ' || id from public.regions
      union all select 'Places', description, 'Land: ' || name from public.regions
      union all select 'Places', ruler_name, 'Land ruler: ' || name from public.regions
      union all select 'Places', ruler_note, 'Land ruler: ' || name from public.regions
      union all select 'Places', owner_name, 'Land owner: ' || name from public.regions
      union all select 'Places', owner_note, 'Land owner: ' || name from public.regions
      union all select 'Places', name, 'Place: ' || id from public.zones
      union all select 'Places', description, 'Place: ' || name from public.zones
      union all select 'Places', name, 'City spot: ' || id from public.city_spots
      union all select 'Places', blurb, 'City spot: ' || name from public.city_spots
      union all select 'Places', name, 'City building' from public.city_facilities
      union all select 'Places', blurb, 'City building: ' || name from public.city_facilities
      union all select 'Places', name, 'Settlement type: ' || id from public.settlement_types
      union all select 'Places', blurb, 'Settlement type: ' || name from public.settlement_types
      union all select 'NPCs & quests', title, 'Quest: ' || id from public.quests
      union all select 'NPCs & quests', intro, 'Quest: ' || title from public.quests
      union all select 'NPCs & quests', name, 'Tavern companion' from public.mercenaries
      union all select 'NPCs & quests', blurb, 'Tavern companion: ' || name from public.mercenaries
      union all select 'Announcements', body, 'System channel message' from public.chat_messages where kind = 'system' and character_id is null
    ), clean as (
      select cat, txt, min(place) as place, min(ord) as ord
        from (select s.*, array_position(array['Items','Skills','Skill tree','Monsters','Places','NPCs & quests'], cat) as ord
                from src s) x
       where txt is not null and txt ~ '[A-Za-z]{2}'
       group by cat, txt
    ), one as (
      -- A text used in several categories is listed once, under its first.
      select distinct on (txt) cat, txt, place from clean order by txt, ord
    )
    select coalesce(jsonb_agg(jsonb_build_array(cat, txt, place) order by cat, txt), '[]'::jsonb) from one);
end $$;

revoke execute on function public.admin_tr_content() from public, anon;
grant execute on function public.admin_tr_content() to authenticated;
