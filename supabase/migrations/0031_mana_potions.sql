-- v0.4.7: mana potions and a second belt slot.
--   * The belt now has two slots: Medicine (bandages, salves, tonics: what the Belt button has
--     always used) and Mana (new mana potions). Each slot has its own uses per fight, equal to
--     the belt's uses (3 with the Worn Belt).
--   * Six mana potions, from level 1 to 35, sold by the Apothecary in Hearthmoor.
--   * In a fight the new Potion button drinks one and ends your turn, like a bandage.
--     Auto-combat drinks one when skills are on and mana is under 30%.
--   * Every hero gets 10 Dewdrop Vials on the mana slot (new heroes too).
--
-- How it hooks in (no big battle function is copied):
--   * battles.potions holds the charges, filled by the existing belt insert trigger.
--   * battle_act and battle_save are renamed to *_core and wrapped: the wrapper handles the
--     'potion' action, and battle_save also saves potions.
--   * get_city_state is wrapped the same way and gains belt_mana.

-- ---------------------------------------------------------------------------
-- 1. Content
-- ---------------------------------------------------------------------------

alter table public.consumables add column slot text not null default 'heal'
  check (slot in ('heal', 'mana'));

insert into public.consumables (id, name, heal_pct, mana_pct, price, min_level, sort, slot, flavor) values
('dewdrop_vial',      'Dewdrop Vial',       0, 0.25, 5,   1,  11, 'mana', 'Morning dew from the moss of the Vale, stoppered before the sun could steal it.'),
('moonwort_tincture', 'Moonwort Tincture',  0, 0.35, 16,  6,  12, 'mana', 'Picked by moonlight, as Old Mag insists. It tastes faintly of silver.'),
('blue_thistle',      'Blue Thistle Draught', 0, 0.45, 42, 12, 13, 'mana', 'The one thistle in the valley that gives instead of takes.'),
('starwater_flask',   'Starwater Flask',    0, 0.55, 85,  20, 14, 'mana', 'Drawn from a well so deep the stars are said to drink from it too.'),
('ember_of_lore',     'Ember of Lore',      0, 0.65, 160, 28, 15, 'mana', 'A warm blue liquor that hums when you hold it near a spellbook.'),
('wellspring_essence','Wellspring Essence', 0, 0.80, 320, 35, 16, 'mana', 'Distilled from the source of every river in the valley. A mouthful is a flood.');

-- ---------------------------------------------------------------------------
-- 2. The mana slot
-- ---------------------------------------------------------------------------

alter table public.character_belt add column mana_id text references public.consumables(id);
alter table public.battles add column potions int not null default 0;

-- Every hero starts with 10 Dewdrop Vials on the mana slot (existing heroes too).
create or replace function public.starter_mana_belt() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.character_consumables (character_id, consumable_id, qty) values (new.id, 'dewdrop_vial', 10)
    on conflict do nothing;
  insert into public.character_belt (character_id, mana_id) values (new.id, 'dewdrop_vial')
    on conflict (character_id) do update set mana_id = coalesce(character_belt.mana_id, excluded.mana_id);
  return new;
end $$;
create trigger starter_mana_belt after insert on public.characters
  for each row execute function public.starter_mana_belt();

insert into public.character_consumables (character_id, consumable_id, qty)
  select id, 'dewdrop_vial', 10 from public.characters on conflict do nothing;
insert into public.character_belt (character_id, mana_id)
  select id, 'dewdrop_vial' from public.characters
  on conflict (character_id) do update set mana_id = coalesce(character_belt.mana_id, excluded.mana_id);

-- New battle: the medicine slot as before (0018), plus the mana slot.
create or replace function public.battle_belt_on_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare k public.consumables; p public.consumables; q int; u int;
begin
  select uses into u from public.belt_stats(new.character_id);
  select cs.* into k from public.character_belt b join public.consumables cs on cs.id = b.consumable_id
   where b.character_id = new.character_id;
  select cs.* into p from public.character_belt b join public.consumables cs on cs.id = b.mana_id
   where b.character_id = new.character_id;
  if k.id is null then
    new.bandages := 0;
  else
    select coalesce(qty, 0) into q from public.character_consumables
     where character_id = new.character_id and consumable_id = k.id;
    new.bandages := least(u, coalesce(q, 0));
    new.hero := coalesce(new.hero, '{}'::jsonb) || jsonb_build_object(
      'belt_id', k.id, 'belt_name', k.name, 'belt_heal', k.heal_pct, 'belt_mana', k.mana_pct);
  end if;
  if p.id is null then
    new.potions := 0;
  else
    select coalesce(qty, 0) into q from public.character_consumables
     where character_id = new.character_id and consumable_id = p.id;
    new.potions := least(u, coalesce(q, 0));
    new.hero := coalesce(new.hero, '{}'::jsonb) || jsonb_build_object(
      'potion_id', p.id, 'potion_name', p.name, 'potion_mana', p.mana_pct);
  end if;
  new.hero := coalesce(new.hero, '{}'::jsonb) || jsonb_build_object('belt_uses', u);
  return new;
end $$;

-- Potions drunk in the fight come out of the pouch.
create or replace function public.battle_potion_on_update() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.potions < old.potions and new.hero ->> 'potion_id' is not null then
    update public.character_consumables
       set qty = greatest(0, qty - (old.potions - new.potions))
     where character_id = new.character_id and consumable_id = new.hero ->> 'potion_id';
  end if;
  return new;
end $$;
create trigger battle_potion_on_update after update of potions on public.battles
  for each row execute function public.battle_potion_on_update();

-- ---------------------------------------------------------------------------
-- 3. Combat: the 'potion' action, and saving potions
-- ---------------------------------------------------------------------------

alter function public.battle_save(public.battles) rename to battle_save_core;
create function public.battle_save(b public.battles) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.battle_save_core(b);
  update public.battles set potions = b.potions where id = b.id and potions is distinct from b.potions;
end $$;

alter function public.battle_act(public.battles, text) rename to battle_act_core;
create function public.battle_act(b public.battles, act text) returns public.battles
language plpgsql security definer set search_path = public as $$
declare gain int;
begin
  if act is distinct from 'potion' then
    return public.battle_act_core(b, act);
  end if;
  if b.status <> 'active' then raise exception 'This fight is over'; end if;
  if b.group_id is not null and b.swings_left <= 0 then raise exception 'Wait for your party to finish the turn'; end if;
  if b.potions < 1 then raise exception 'No mana potions left on your belt for this fight'; end if;
  gain := greatest(0, least(b.max_mana - b.mana,
                            round(b.max_mana * coalesce((b.hero ->> 'potion_mana')::numeric, 0))::int));
  b.mana := b.mana + gain;
  b.potions := b.potions - 1;
  b.swings_left := 0;
  b.log := b.log || public.log_entry(b.turn, 'hero',
    format('You drink a %s (+%s mana).', coalesce(b.hero ->> 'potion_name', 'mana potion'), gain));
  if b.status = 'active' and b.group_id is null then
    b := public.battle_monster_turn(b);
  end if;
  return b;
end $$;

-- Same as 0007, plus: with skills on, drink a mana potion when mana is under 30%.
create or replace function public.battle_autoplay(b public.battles, s jsonb) returns public.battles
language plpgsql security definer set search_path = public as $$
declare pct numeric; act text; steps int := 0; sid text;
begin
  while b.status = 'active' and steps < 300 loop
    steps := steps + 1;
    pct := b.hero_hp * 100.0 / b.hero_max_hp;
    sid := case when (s ->> 'skill')::boolean then public.pick_skill(b) end;
    if (s ->> 'flee_below')::int > 0 and pct < (s ->> 'flee_below')::int then act := 'flee';
    elsif (s ->> 'heal_below')::int > 0 and pct < (s ->> 'heal_below')::int and b.bandages > 0 then act := 'bandage';
    elsif (s ->> 'skill')::boolean and b.potions > 0 and b.max_mana > 0
          and b.mana * 100.0 / b.max_mana < 30 then act := 'potion';
    elsif sid is not null then act := 'skill:' || sid;
    else act := 'attack';
    end if;
    b := public.battle_act(b, act);
  end loop;
  return b;
end $$;

-- ---------------------------------------------------------------------------
-- 4. Apothecary and belt
-- ---------------------------------------------------------------------------

-- Same as 0018, except a new purchase fills the matching empty slot.
create or replace function public.buy_consumable_core(p_id text, p_qty int) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; k public.consumables; have int; cost bigint; cap int; adm boolean;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  select * into k from public.consumables where id = p_id;
  if k.id is null then raise exception 'Unknown item'; end if;
  if c.level < k.min_level then raise exception 'You need level % for that', k.min_level; end if;
  adm := exists (select 1 from public.admins a where a.user_id = c.user_id);
  select carry into cap from public.belt_stats(c.id);
  if adm then cap := public.pouch_max(); end if;
  if p_qty is null or p_qty < 1 or p_qty > public.pouch_max() then raise exception 'Pick an amount'; end if;
  select coalesce(qty, 0) into have from public.character_consumables where character_id = c.id and consumable_id = k.id;
  if coalesce(have, 0) + p_qty > cap then
    raise exception 'Your belt carries at most % of each (you have %). A better belt carries more', cap, coalesce(have, 0);
  end if;
  cost := k.price::bigint * p_qty;
  if c.gold < cost then raise exception 'That costs % gold', cost; end if;
  update public.characters set gold = gold - cost where id = c.id;
  insert into public.character_consumables (character_id, consumable_id, qty) values (c.id, k.id, p_qty)
    on conflict (character_id, consumable_id) do update set qty = character_consumables.qty + p_qty;
  if k.slot = 'mana' then
    insert into public.character_belt (character_id, mana_id) values (c.id, k.id)
      on conflict (character_id) do update set mana_id = coalesce(character_belt.mana_id, excluded.mana_id);
  else
    insert into public.character_belt (character_id, consumable_id) values (c.id, k.id)
      on conflict (character_id) do update set consumable_id = coalesce(character_belt.consumable_id, excluded.consumable_id);
  end if;
  perform public.write_log(c.id, 'info', format('Bought %s %s for %s gold.', p_qty, k.name, cost));
end $$;

-- Put a consumable on its slot (medicine or mana, by kind). p_slot clears that slot when p_id is null.
drop function public.equip_belt(text);
create function public.equip_belt(p_id text, p_slot text default 'heal') returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; k public.consumables;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if p_id is not null then
    select * into k from public.consumables where id = p_id;
    if k.id is null then raise exception 'Unknown item'; end if;
    p_slot := k.slot;
  end if;
  if p_slot = 'mana' then
    insert into public.character_belt (character_id, mana_id) values (c.id, p_id)
      on conflict (character_id) do update set mana_id = excluded.mana_id;
  else
    insert into public.character_belt (character_id, consumable_id) values (c.id, p_id)
      on conflict (character_id) do update set consumable_id = excluded.consumable_id;
  end if;
end $$;

alter function public.get_city_state() rename to get_city_state_core;
create function public.get_city_state() returns json
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; j jsonb;
begin
  j := public.get_city_state_core()::jsonb;
  if j is null then return null; end if;
  c := public.my_character();
  return (j || jsonb_build_object('belt_mana',
    (select mana_id from public.character_belt where character_id = c.id)))::json;
end $$;

-- ---------------------------------------------------------------------------
-- Permissions
-- ---------------------------------------------------------------------------

revoke execute on function public.starter_mana_belt(), public.battle_potion_on_update(),
  public.battle_save(public.battles), public.battle_save_core(public.battles),
  public.battle_act(public.battles, text), public.battle_act_core(public.battles, text),
  public.battle_autoplay(public.battles, jsonb), public.buy_consumable_core(text, int),
  public.get_city_state_core()
  from public, anon, authenticated;
revoke execute on function public.equip_belt(text, text), public.get_city_state() from public, anon;
grant execute on function public.equip_belt(text, text), public.get_city_state() to authenticated;
