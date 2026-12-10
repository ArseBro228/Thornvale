-- v0.11.8: brass knuckles and spiked gauntlets, and the Unarmed combat proficiency (Arsen's update 7,
-- point 8). Numbers are guesses. Safe to run again.
-- * Two new one-handed weapon types, both "unarmed": Brass knuckles (+3% crit, +3% double strike,
--   5% faster) and Spiked gauntlets (5% stun, ignore 10% of physical resistance, a little armor).
-- * A Monk wearing only these (one or two, or nothing) still fights bare-handed: the Monk's fist
--   damage (3 + 1.5 per level) and every "unarmed" bonus from the tree still count, and the
--   weapon's attack comes on top.
-- * 7 tiers of each at the Weaponsmith and the Melee Workshop (Smithing).
-- * New weapon proficiency: Unarmed combat (fists, knuckles, gauntlets). It gates the tiers like the
--   other weapon proficiencies and rises by fighting bare-handed or with these weapons. Monks start
--   with the proficiency their level would have earned.

insert into public.weapon_types (id, name, family, hands, offensive, magic, crit, dbl, dodge, pierce, stun, speed_mult, reach, blurb, sort) values
  ('knuckles', 'Brass knuckles', 'unarmed', 1, true, false, 0.03, 0.03, 0, 0, 0, 1.05, 1,
   'Unarmed: a Monk keeps fighting bare-handed. Quick and sharp: +3% crit, +3% double strike, 5% faster.', 14),
  ('gauntlet', 'Spiked gauntlets', 'unarmed', 1, true, false, 0, 0, 0, 0.10, 0.05, 1.00, 1,
   'Unarmed: a Monk keeps fighting bare-handed. Heavy fists: 5% stun, ignore 10% of physical resistance.', 15)
on conflict (id) do update set name = excluded.name, family = excluded.family, hands = excluded.hands, offensive = excluded.offensive,
  crit = excluded.crit, dbl = excluded.dbl, pierce = excluded.pierce, stun = excluded.stun, speed_mult = excluded.speed_mult,
  reach = excluded.reach, blurb = excluded.blurb, sort = excluded.sort;

insert into public.proficiencies (id, name, kind, blurb, sort) values
  ('unarmed', 'Unarmed combat', 'weapon', 'Fists, brass knuckles and spiked gauntlets.', 28)
on conflict (id) do update set name = excluded.name, kind = excluded.kind, blurb = excluded.blurb, sort = excluded.sort;

with tier(n, lvl, metal) as (values (1, 1, 'Bronze'), (2, 5, 'Iron'), (3, 10, 'Steel'), (4, 15, 'Fenforged'),
  (5, 20, 'Ashsteel'), (6, 25, 'Stormsteel'), (7, 30, 'Thornsteel')),
kind(w, noun, mult, ka, ks, armor) as (values
  ('knuckles', 'Knuckles', 0.62, 1.0, 0.0, 0.0),
  ('gauntlet', 'Spiked Gauntlets', 0.70, 0.7, 0.4, 0.35))
insert into public.item_templates (id, name, slot, wtype, rarity, min_level, atk, def, value, req_agi, req_str, prof, prof_level, flavor)
select 'shop_' || k.w || '_' || t.n, t.metal || ' ' || k.noun, 'weapon', k.w, 'common', t.lvl,
       greatest(1, round((2 + 2.2 * t.lvl) * k.mult)), round((1.5 * t.lvl + 2) * 0.5 * k.armor),
       round(0.9 * t.lvl * t.lvl + 3 * t.lvl + 2)::int, floor(k.ka * t.lvl), floor(k.ks * t.lvl),
       'unarmed', public.prof_need(t.n),
       case k.w when 'knuckles' then 'Market-made. Fits any hand that means it.' else 'Market-made. Every knuckle ends in a point.' end
  from tier t cross join kind k
on conflict (id) do update set name = excluded.name, wtype = excluded.wtype, min_level = excluded.min_level, atk = excluded.atk,
  def = excluded.def, value = excluded.value, req_agi = excluded.req_agi, req_str = excluded.req_str, prof = excluded.prof,
  prof_level = excluded.prof_level, flavor = excluded.flavor;

insert into public.shop_stock (npc, item_id, price, sort)
select 'weaponsmith', t.id, public.shop_price(t), t.min_level * 100 + (select w.sort from public.weapon_types w where w.id = t.wtype)
  from public.item_templates t where t.id like 'shop\_knuckles\_%' or t.id like 'shop\_gauntlet\_%'
on conflict (npc, item_id) do update set price = excluded.price, sort = excluded.sort;

insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || t.id, t.name, 'weapon', 'item', t.id, 1,
       case when t.wtype = 'knuckles' then jsonb_build_object('ingot_' || n.n, 2)
            else jsonb_build_object('ingot_' || n.n, 3, 'leather_' || n.n, 1) end,
       round(48 * power(n.n, 1.9))::int, n.n, 900 + n.n * 10 + case when t.wtype = 'knuckles' then 0 else 1 end,
       'smithing', public.prof_need(n.n), 'melee'
  from public.item_templates t cross join lateral (select public.level_tier(t.min_level) n) n
 where t.id like 'shop\_knuckles\_%' or t.id like 'shop\_gauntlet\_%'
on conflict (id) do update set name = excluded.name, inputs = excluded.inputs, gold = excluded.gold, tier = excluded.tier,
  prof = excluded.prof, prof_level = excluded.prof_level, station = excluded.station;

-- Monks start with what their level would have taught their fists.
insert into public.character_proficiencies (character_id, prof_id, xp)
select c.id, 'unarmed', public.prof_xp_for(public.prof_need(public.level_tier(c.level)))
  from public.characters c where c.class = 'monk'
on conflict (character_id, prof_id) do nothing;

-- gear_info tells whether the hands hold only unarmed weapons (or nothing).
do $$
begin
  if to_regproc('public.gear_info_v0110') is null then
    alter function public.gear_info(uuid) rename to gear_info_v0110;
  end if;
end $$;
create or replace function public.gear_info(cid uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare g jsonb := public.gear_info_v0110(cid); n_hand int; n_unarmed int;
begin
  select count(*), count(*) filter (where t.wtype in ('knuckles', 'gauntlet'))
    into n_hand, n_unarmed
    from public.inventory i join public.item_templates t on t.id = i.item_id
   where i.character_id = cid and i.equip_slot in ('hand1', 'hand2') and coalesce(i.durability, 1) > 0;
  return g || jsonb_build_object('unarmed', n_hand = n_unarmed, 'fist_weapons', n_unarmed);
end $$;
revoke execute on function public.gear_info_v0110(uuid) from public, anon, authenticated;

-- char_stats: knuckles and gauntlets keep a Monk's fists.
do $$
declare src text;
begin
  src := pg_get_functiondef('public.char_stats'::regproc);
  if position('''unarmed''' in src) = 0 or position('hi ->> ''unarmed''' in src) = 0 then
    if position('fists := (hi ->> ''grip'') = ''none'';' in src) = 0 then
      raise exception 'char_stats changed: patch fists by hand';
    end if;
    src := replace(src, 'fists := (hi ->> ''grip'') = ''none'';',
                        'fists := (hi ->> ''grip'') = ''none'' or coalesce((hi ->> ''unarmed'')::boolean, false);');
    execute src;
  end if;
end $$;

create or replace function public.attack_label(b public.battles) returns text language sql immutable as $$
  select case
    when coalesce((b.hero -> 'gear' ->> 'unarmed')::boolean, false) and coalesce((b.hero -> 'gear' ->> 'fist_weapons')::int, 0) = 2 then 'Both fists strike'
    when coalesce((b.hero -> 'gear' ->> 'unarmed')::boolean, false) and coalesce((b.hero -> 'gear' ->> 'fist_weapons')::int, 0) = 1 then 'Your armored fist strikes'
    when b.hero -> 'gear' ->> 'grip' = 'none' then 'You strike with your bare hands'
    else case b.hero -> 'gear' ->> 'grip'
    when 'dual' then case when b.hero -> 'gear' ->> 'atk_type' = 'arcane' then 'Both wands flare' else 'You strike with both weapons' end
    when 'titan' then 'You swing both great weapons'
    when 'bow' then 'You loose an arrow'
    when 'bow_empty' then 'Out of arrows, you jab with your bow'
    else case when b.hero -> 'gear' ->> 'atk_type' = 'arcane' then 'Your arcane bolt strikes' else 'You strike' end end end
$$;

-- Fighting bare-handed trains Unarmed combat too (knuckles and gauntlets train it like any weapon).
create or replace function public.battle_unarmed_xp() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if old.status <> 'active' or new.status <> 'won' then return new; end if;
  if not exists (select 1 from public.inventory i where i.character_id = new.character_id and i.equip_slot in ('hand1', 'hand2')) then
    perform public.prof_gain(new.character_id, 'unarmed', 2 * public.level_tier(coalesce(new.monster_level, 1)));
  end if;
  return new;
end $$;
drop trigger if exists battle_unarmed_xp on public.battles;
create trigger battle_unarmed_xp after update of status on public.battles
  for each row execute function public.battle_unarmed_xp();
revoke execute on function public.battle_unarmed_xp() from public, anon, authenticated;
