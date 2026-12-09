-- v0.7.0: a Consumables bag in combat (Arsen's ask). All numbers are guesses to tune.
--
-- * Every consumable has a category: medical (bandages, poultices, salves), potion (healing
--   draughts and tonics), mana, or other (oils, charms, drops and throwing flasks).
-- * In a fight, an Items panel lists everything you carry, by category. Use any of them: it ends
--   your turn, like the old Belt and mana buttons. The belt decides how many you may use per
--   fight: its "uses per fight" apply to each of three pools: healing (medical + potions), mana
--   and other.
-- * The belt's two slots stay as quick slots (keys B and M, and what auto-combat uses).
-- * "Other" consumables: buffs that last a few turns (attack, all resistances, crit chance) and
--   flasks you throw for elemental damage. Sold by the Apothecary.
-- * Using an item now takes it from your pouch at once (the old end-of-fight belt triggers are gone).

alter table public.consumables drop constraint if exists consumables_slot_check;
alter table public.consumables add constraint consumables_slot_check check (slot in ('heal', 'mana', 'other'));
alter table public.consumables
  add column category text not null default 'medical' check (category in ('medical', 'potion', 'mana', 'other')),
  add column atk_pct numeric not null default 0,
  add column ward_pct numeric not null default 0,
  add column crit_pct numeric not null default 0,
  add column buff_turns int not null default 0,
  add column bomb_mult numeric not null default 0,
  add column bomb_type text;

update public.consumables set category = case
  when slot = 'mana' then 'mana'
  when id in ('healing_draught', 'briarblood_tonic', 'kings_elixir') then 'potion'
  else 'medical' end;

insert into public.consumables (id, name, heal_pct, mana_pct, price, min_level, sort, slot, category,
                                atk_pct, ward_pct, crit_pct, buff_turns, bomb_mult, bomb_type, flavor) values
('whetstone_oil',  'Whetstone Oil',   0, 0,  20,  1, 21, 'other', 'other', 0.20, 0,    0,    3, 0,   null,        'Rub it on the edge and the edge remembers what it is for.'),
('firepot',        'Firepot',         0, 0,  30,  5, 22, 'other', 'other', 0,    0,    0,    0, 1.4, 'fire',      'A clay pot of pitch and fen-gas. Light it, throw it, step back.'),
('warding_charm',  'Warding Charm',   0, 0,  55,  8, 23, 'other', 'other', 0,    0.15, 0,    3, 0,   null,        'Knotted rowan and a hawk feather. Old Mag swears by it.'),
('hawkeye_drops',  'Hawkeye Drops',   0, 0,  70, 12, 24, 'other', 'other', 0,    0,    0.12, 3, 0,   null,        'Two drops and the world goes sharp at the edges.'),
('frost_flask',    'Frost Flask',     0, 0, 110, 18, 25, 'other', 'other', 0,    0,    0,    0, 1.8, 'frost',     'Rimefang meltwater, sealed before it remembered it was ice.'),
('stormglass',     'Stormglass',      0, 0, 180, 26, 26, 'other', 'other', 0,    0,    0,    0, 2.2, 'lightning', 'A glass bead with a storm caught in it. It wants out.'),
('berserker_brew', 'Berserker Brew',  0, 0, 240, 30, 27, 'other', 'other', 0.40, 0,    0.05, 3, 0,   null,        'Bitter, black and loud. You will not remember the fight.')
on conflict (id) do nothing;

-- Belt pouches: the old triggers took charges away at the end; now each use takes one at once.
drop trigger if exists battle_belt_on_update on public.battles;
drop trigger if exists battle_potion_on_update on public.battles;

-- Everything the hero carries, for the Items panel (kept inside battles.hero).
create or replace function public.battle_kit(cid uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', k.id, 'name', k.name, 'category', k.category, 'qty', cc.qty,
           'heal_pct', k.heal_pct, 'mana_pct', k.mana_pct, 'atk_pct', k.atk_pct, 'ward_pct', k.ward_pct,
           'crit_pct', k.crit_pct, 'buff_turns', k.buff_turns, 'bomb_mult', k.bomb_mult, 'bomb_type', k.bomb_type)
         order by k.sort), '[]'::jsonb)
    from public.character_consumables cc join public.consumables k on k.id = cc.consumable_id
   where cc.character_id = cid and cc.qty > 0
$$;

create or replace function public.battle_kit_on_insert() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.hero := coalesce(new.hero, '{}'::jsonb)
           || jsonb_build_object('kit', public.battle_kit(new.character_id), 'used', '{}'::jsonb, 'buffs', '[]'::jsonb);
  return new;
end $$;
drop trigger if exists battle_kit_on_insert on public.battles;
-- Named after battle_belt_on_insert, so it runs after it (BEFORE triggers fire by name).
create trigger battle_kit_on_insert before insert on public.battles
  for each row execute function public.battle_kit_on_insert();

create or replace function public.consumable_pool(cat text) returns text
language sql immutable as $$ select case cat when 'mana' then 'mana' when 'other' then 'other' else 'heal' end $$;

-- Undo buffs that have run out.
create or replace function public.battle_expire_buffs(b public.battles) returns public.battles
language plpgsql as $$
declare x jsonb; keep jsonb := '[]'::jsonb; t text;
begin
  for x in select * from jsonb_array_elements(coalesce(b.hero -> 'buffs', '[]'::jsonb)) loop
    if (x ->> 'until')::int > b.turn then keep := keep || x; continue; end if;
    if x ->> 'k' = 'atk' then
      b.hero := jsonb_set(b.hero, '{atk}', to_jsonb(public.hn(b, 'atk') - (x ->> 'add')::numeric));
    elsif x ->> 'k' = 'crit' then
      b.hero := jsonb_set(b.hero, '{crit}', to_jsonb(public.hn(b, 'crit') - (x ->> 'add')::numeric));
    elsif x ->> 'k' = 'ward' and b.hero ? 'res' then
      for t in select jsonb_object_keys(b.hero -> 'res') loop
        b.hero := jsonb_set(b.hero, array['res', t], to_jsonb(coalesce((b.hero -> 'res' ->> t)::numeric, 0) - (x ->> 'add')::numeric));
      end loop;
    end if;
    b.log := b.log || public.log_entry(b.turn, 'info', format('Your %s wears off.', x ->> 'name'));
  end loop;
  b.hero := jsonb_set(b.hero, '{buffs}', keep);
  return b;
end $$;

create or replace function public.battle_add_buff(b public.battles, k text, add numeric, turns int, nm text) returns public.battles
language plpgsql as $$
declare t text; old jsonb;
begin
  -- The same kind of buff does not stack: the new one replaces the old.
  select x into old from jsonb_array_elements(coalesce(b.hero -> 'buffs', '[]'::jsonb)) x where x ->> 'k' = k limit 1;
  if old is not null then
    b.hero := jsonb_set(b.hero, '{buffs}', jsonb_build_array(old || jsonb_build_object('until', -1))
                         || coalesce((select jsonb_agg(x) from jsonb_array_elements(b.hero -> 'buffs') x where x ->> 'k' <> k), '[]'::jsonb));
    b := public.battle_expire_buffs(b);
  end if;
  if k = 'atk' then
    add := round(public.hn(b, 'atk') * add, 2);
    b.hero := jsonb_set(b.hero, '{atk}', to_jsonb(public.hn(b, 'atk') + add));
  elsif k = 'crit' then
    b.hero := jsonb_set(b.hero, '{crit}', to_jsonb(public.hn(b, 'crit') + add));
  elsif k = 'ward' and b.hero ? 'res' then
    for t in select jsonb_object_keys(b.hero -> 'res') loop
      b.hero := jsonb_set(b.hero, array['res', t], to_jsonb(coalesce((b.hero -> 'res' ->> t)::numeric, 0) + add));
    end loop;
  end if;
  b.hero := jsonb_set(b.hero, '{buffs}', coalesce(b.hero -> 'buffs', '[]'::jsonb)
                       || jsonb_build_object('k', k, 'add', add, 'until', b.turn + turns, 'name', nm));
  return b;
end $$;

-- Use one consumable from the pouch in a fight.
create or replace function public.battle_use(b public.battles, p_id text) returns public.battles
language plpgsql security definer set search_path = public as $$
declare k public.consumables; q int; pool text; u int; used int; gain int; mg int; txt text; parts text[] := '{}';
begin
  if b.status <> 'active' then raise exception 'This fight is over'; end if;
  if b.group_id is not null and b.swings_left <= 0 then raise exception 'Wait for your party to finish the turn'; end if;
  select * into k from public.consumables where id = p_id;
  if k.id is null then raise exception 'You have nothing like that'; end if;
  select qty into q from public.character_consumables where character_id = b.character_id and consumable_id = k.id for update;
  if coalesce(q, 0) < 1 then raise exception 'You have no % left', k.name; end if;
  pool := public.consumable_pool(k.category);
  u := coalesce((b.hero ->> 'belt_uses')::int, 1);
  used := coalesce((b.hero -> 'used' ->> pool)::int, 0);
  if used >= u then
    raise exception 'Your belt allows % % item% per fight, and you have used them', u,
      case pool when 'heal' then 'healing' when 'mana' then 'mana' else 'other' end, case when u = 1 then '' else 's' end;
  end if;
  update public.character_consumables set qty = qty - 1 where character_id = b.character_id and consumable_id = k.id;
  b.hero := jsonb_set(b.hero, '{used}', coalesce(b.hero -> 'used', '{}'::jsonb) || jsonb_build_object(pool, used + 1));
  b.swings_left := 0;

  if k.heal_pct > 0 then
    gain := greatest(0, least(b.hero_max_hp - b.hero_hp, round(b.hero_max_hp * k.heal_pct)::int));
    b.hero_hp := b.hero_hp + gain;
    parts := parts || format('+%s HP', gain);
  end if;
  if k.mana_pct > 0 and b.max_mana > 0 then
    mg := greatest(0, least(b.max_mana - b.mana, round(b.max_mana * k.mana_pct)::int));
    b.mana := b.mana + mg;
    parts := parts || format('+%s mana', mg);
  end if;
  if k.atk_pct > 0 then
    b := public.battle_add_buff(b, 'atk', k.atk_pct, k.buff_turns, k.name);
    parts := parts || format('+%s%% attack for %s turns', round(k.atk_pct * 100), k.buff_turns);
  end if;
  if k.ward_pct > 0 then
    b := public.battle_add_buff(b, 'ward', k.ward_pct, k.buff_turns, k.name);
    parts := parts || format('+%s%% to all resistances for %s turns', round(k.ward_pct * 100), k.buff_turns);
  end if;
  if k.crit_pct > 0 then
    b := public.battle_add_buff(b, 'crit', k.crit_pct, k.buff_turns, k.name);
    parts := parts || format('+%s%% crit chance for %s turns', round(k.crit_pct * 100), k.buff_turns);
  end if;
  txt := format('You %s %s%s.', case k.category when 'medical' then 'use' when 'other' then (case when k.bomb_mult > 0 then 'throw' else 'use' end) else 'drink' end,
                case when k.bomb_mult > 0 then 'a ' || k.name else 'a ' || k.name end,
                case when array_length(parts, 1) > 0 then ' (' || array_to_string(parts, ', ') || ')' else '' end);
  b.log := b.log || public.log_entry(b.turn, 'hero', txt);
  if k.bomb_mult > 0 then
    b := public.battle_hit(b, k.bomb_mult, false, coalesce(k.bomb_type, 'fire'), format('Your %s bursts', k.name));
  end if;

  -- Refresh the pouch and the quick-slot counters the Belt and mana buttons show.
  b.hero := jsonb_set(b.hero, '{kit}', public.battle_kit(b.character_id));
  b.bandages := case when b.hero ->> 'belt_id' is null then 0 else
    greatest(0, least(u - coalesce((b.hero -> 'used' ->> 'heal')::int, 0),
      coalesce((select qty from public.character_consumables where character_id = b.character_id and consumable_id = b.hero ->> 'belt_id'), 0))) end;
  b.potions := case when b.hero ->> 'potion_id' is null then 0 else
    greatest(0, least(u - coalesce((b.hero -> 'used' ->> 'mana')::int, 0),
      coalesce((select qty from public.character_consumables where character_id = b.character_id and consumable_id = b.hero ->> 'potion_id'), 0))) end;

  if b.status = 'active' and b.group_id is null then
    b := public.battle_monster_turn(b);
  end if;
  return b;
end $$;

-- Every action: let buffs run out first; Belt, mana potion and use:<id> go through battle_use.
create or replace function public.battle_act(b public.battles, act text) returns public.battles
language plpgsql security definer set search_path = public as $$
begin
  if b.status = 'active' and jsonb_array_length(coalesce(b.hero -> 'buffs', '[]'::jsonb)) > 0 then
    b := public.battle_expire_buffs(b);
  end if;
  if act = 'bandage' then
    if b.bandages < 1 then raise exception 'Nothing left on your belt for this fight'; end if;
    return public.battle_use(b, coalesce(b.hero ->> 'belt_id', 'bandage'));
  elsif act = 'potion' then
    if b.potions < 1 or b.hero ->> 'potion_id' is null then raise exception 'No mana potions left on your belt for this fight'; end if;
    return public.battle_use(b, b.hero ->> 'potion_id');
  elsif act like 'use:%' then
    return public.battle_use(b, substr(act, 5));
  end if;
  return public.battle_act_core(b, act);
end $$;

-- battle_save keeps hero changes too (buffs, uses, the pouch list).
create or replace function public.battle_save(b public.battles) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.battle_save_core(b);
  update public.battles set potions = b.potions where id = b.id and potions is distinct from b.potions;
  update public.battles set hero = b.hero where id = b.id and hero is distinct from b.hero;
end $$;

-- The quick slots only take what fits them.
create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

select pg_temp.patch('public.buy_consumable_core(text,integer)'::regprocedure,
  $a$  else
    insert into public.character_belt (character_id, consumable_id) values (c.id, k.id)
      on conflict (character_id) do update set consumable_id = coalesce(character_belt.consumable_id, excluded.consumable_id);$a$,
  $b$  elsif k.slot = 'heal' then
    insert into public.character_belt (character_id, consumable_id) values (c.id, k.id)
      on conflict (character_id) do update set consumable_id = coalesce(character_belt.consumable_id, excluded.consumable_id);$b$);

select pg_temp.patch('public.equip_belt(text,text)'::regprocedure,
  $a$    p_slot := k.slot;$a$,
  $b$    p_slot := k.slot;
    if p_slot = 'other' then raise exception '% is used from the Items panel in a fight, not from a belt slot', k.name; end if;$b$);

revoke execute on function public.battle_use(public.battles, text), public.battle_kit(uuid),
  public.battle_expire_buffs(public.battles), public.battle_add_buff(public.battles, text, numeric, int, text)
  from public, anon, authenticated;
