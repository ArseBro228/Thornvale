-- v0.7.5: Alchemy as a real profession, tied to Herbalism (stage 9 of the second update).
-- * The Workshop's Medicine tab becomes Alchemy, with every potion, salve, oil, charm and flask in the game:
--   the 7 combat items from the Apothecary can now be brewed too.
-- * 8 new brews that only alchemists make (not sold anywhere): stronger salves and draughts, a mana draught
--   for the deep lands, tougher wards and nastier flasks. Magical brews take essence.
-- * Transmuting: 3 herbs of a tier into 1 of the next.
-- * Tied to Herbalism: every brew has a chance of an extra one, +0.5% per Herbalism level and +0.25% per Alchemy
--   level (max 60%). Gathering herbs teaches a little Alchemy too.
-- Numbers are guesses to tune.

alter table public.consumables add column if not exists brewed_only boolean not null default false;

insert into public.consumables (id, name, heal_pct, mana_pct, price, min_level, flavor, sort, slot, category,
  atk_pct, ward_pct, crit_pct, buff_turns, bomb_mult, bomb_type, brewed_only) values
  ('thornmend_wrap',  'Thornmend Wrap',          0.55, 0,    90,  18, 'Bloodmoss and thornsap, bound tight. Stings, then holds.',             28, 'heal',  'medical', 0,    0,    0,    0, 0,   null,        true),
  ('greater_draught', 'Greater Healing Draught', 0.60, 0,    140, 24, 'Thick, red and bitter. Wounds knit as you swallow.',                   29, 'heal',  'potion',  0,    0,    0,    0, 0,   null,        true),
  ('phoenix_draught', 'Phoenix Draught',         0.85, 0.60, 420, 38, 'Warm as embers. The old alchemists swore it could wake the dead.',      30, 'heal',  'potion',  0,    0,    0,    0, 0,   null,        true),
  ('primal_draught',  'Primal Draught',          0,    0.95, 400, 40, 'Essence and starlight, shaken till it glows.',                          31, 'mana',  'mana',    0,    0,    0,    0, 0,   null,        true),
  ('ironbark_tonic',  'Ironbark Tonic',          0,    0,    150, 22, 'Tastes of bark. Your skin feels thicker for a while.',                  32, 'other', 'other',   0,    0.30, 0,    5, 0,   null,        true),
  ('venom_phial',     'Venom Phial',             0,    0,    150, 22, 'Thrown, it bursts into a cloud that eats at flesh.',                    33, 'other', 'other',   0,    0,    0,    0, 2.0, 'poison',    true),
  ('shadowflask',     'Shadowflask',             0,    0,    260, 34, 'Black glass full of night. Shatters into cold darkness.',               34, 'other', 'other',   0,    0,    0,    0, 2.6, 'shadow',    true),
  ('elixir_of_might', 'Elixir of Might',         0,    0,    320, 38, 'For a few heartbeats, you are the strongest thing in the valley.',      35, 'other', 'other',   0.60, 0,    0.10, 4, 0,   null,        true)
on conflict (id) do update set name = excluded.name, heal_pct = excluded.heal_pct, mana_pct = excluded.mana_pct, price = excluded.price,
  min_level = excluded.min_level, flavor = excluded.flavor, slot = excluded.slot, category = excluded.category, atk_pct = excluded.atk_pct,
  ward_pct = excluded.ward_pct, crit_pct = excluded.crit_pct, buff_turns = excluded.buff_turns, bomb_mult = excluded.bomb_mult,
  bomb_type = excluded.bomb_type, brewed_only = excluded.brewed_only;

-- Recipes: the Apothecary's combat items and the new brews. tier = level tier; Alchemy need follows the ladder.
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level) values
  ('r_whetstone_oil',   'Whetstone Oil',           'medicine', 'consumable', 'whetstone_oil',   3, '{"herb_1": 2, "ore_1": 1}',                         6,   1, 321, 'alchemy', 0),
  ('r_firepot',         'Firepot',                 'medicine', 'consumable', 'firepot',         3, '{"herb_2": 2, "essence_2": 1}',                     10,  2, 322, 'alchemy', 5),
  ('r_warding_charm',   'Warding Charm',           'medicine', 'consumable', 'warding_charm',   2, '{"herb_2": 2, "cutgem_2": 1}',                      18,  2, 323, 'alchemy', 5),
  ('r_hawkeye_drops',   'Hawkeye Drops',           'medicine', 'consumable', 'hawkeye_drops',   2, '{"herb_3": 3}',                                     24,  3, 324, 'alchemy', 10),
  ('r_frost_flask',     'Frost Flask',             'medicine', 'consumable', 'frost_flask',     2, '{"herb_4": 2, "essence_4": 1}',                     36,  4, 325, 'alchemy', 20),
  ('r_stormglass',      'Stormglass',              'medicine', 'consumable', 'stormglass',      2, '{"herb_5": 2, "essence_5": 1, "gem_5": 1}',         60,  5, 326, 'alchemy', 30),
  ('r_berserker_brew',  'Berserker Brew',          'medicine', 'consumable', 'berserker_brew',  2, '{"herb_6": 3, "hide_6": 1}',                        80,  6, 327, 'alchemy', 40),
  ('r_thornmend_wrap',  'Thornmend Wrap',          'medicine', 'consumable', 'thornmend_wrap',  2, '{"herb_4": 3, "leather_4": 1}',                     30,  4, 331, 'alchemy', 20),
  ('r_greater_draught', 'Greater Healing Draught', 'medicine', 'consumable', 'greater_draught', 2, '{"herb_5": 3, "essence_5": 1}',                     45,  5, 332, 'alchemy', 30),
  ('r_phoenix_draught', 'Phoenix Draught',         'medicine', 'consumable', 'phoenix_draught', 1, '{"herb_7": 4, "essence_7": 2, "cutgem_7": 1}',      140, 7, 333, 'alchemy', 55),
  ('r_primal_draught',  'Primal Draught',          'medicine', 'consumable', 'primal_draught',  1, '{"herb_7": 3, "essence_7": 3}',                     130, 7, 334, 'alchemy', 55),
  ('r_ironbark_tonic',  'Ironbark Tonic',          'medicine', 'consumable', 'ironbark_tonic',  2, '{"herb_5": 3, "wood_5": 2}',                        50,  5, 335, 'alchemy', 30),
  ('r_venom_phial',     'Venom Phial',             'medicine', 'consumable', 'venom_phial',     2, '{"herb_5": 3, "essence_5": 1}',                     50,  5, 336, 'alchemy', 30),
  ('r_shadowflask',     'Shadowflask',             'medicine', 'consumable', 'shadowflask',     2, '{"herb_7": 2, "essence_7": 2}',                     90,  7, 337, 'alchemy', 50),
  ('r_elixir_of_might', 'Elixir of Might',         'medicine', 'consumable', 'elixir_of_might', 1, '{"herb_7": 3, "essence_7": 2, "cutgem_7": 1}',      120, 7, 338, 'alchemy', 55)
on conflict (id) do update set inputs = excluded.inputs, out_qty = excluded.out_qty, gold = excluded.gold, tier = excluded.tier,
  prof = excluded.prof, prof_level = excluded.prof_level;

-- Transmuting herbs up a tier.
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level)
select 'r_transmute_herb_' || t, 'Transmute ' || (select name from public.resources where id = 'herb_' || t), 'material', 'resource',
       'herb_' || t, 1, jsonb_build_object('herb_' || (t - 1), 3), 2 * t, t, 160 + t, 'alchemy', (array[0, 3, 6, 12, 18, 24, 30])[t]
  from generate_series(2, 7) t
on conflict (id) do update set inputs = excluded.inputs, gold = excluded.gold, prof = excluded.prof, prof_level = excluded.prof_level;

-- Only alchemists brew these: the Apothecary won't sell them.
create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;
select pg_temp.patch('public.buy_consumable_core(text, integer)'::regprocedure,
  $a$if k.id is null then raise exception 'Unknown item'; end if;$a$,
  $b$if k.id is null then raise exception 'Unknown item'; end if;
  if k.brewed_only then raise exception 'Only alchemists brew %. Try the Workshop', k.name; end if;$b$);

-- Herbalism + Alchemy: a chance of extra brews.
create or replace function public.alchemy_extra_chance(cid uuid) returns numeric language sql stable security definer set search_path = public as $$
  select least(0.60, 0.005 * public.prof_level(cid, 'herbalism') + 0.0025 * public.prof_level(cid, 'alchemy'))
$$;

create or replace function public.alchemy_bonus(cid uuid, p_recipe text, p_n int) returns int
language plpgsql security definer set search_path = public as $$
declare r public.recipes; ch numeric; extra int := 0; i int; cap int; held int;
begin
  select * into r from public.recipes where id = p_recipe;
  if r.id is null or r.prof is distinct from 'alchemy' then return 0; end if;
  ch := public.alchemy_extra_chance(cid);
  for i in 1 .. greatest(1, least(20, p_n)) loop
    if random() < ch then extra := extra + 1; end if;
  end loop;
  if extra = 0 then return 0; end if;
  extra := extra * r.out_qty;
  if r.out_kind = 'consumable' then
    select carry into cap from public.belt_stats(cid);
    if exists (select 1 from public.admins a join public.characters c on c.user_id = a.user_id where c.id = cid) then cap := public.pouch_max(); end if;
    select coalesce(sum(qty), 0) into held from public.character_consumables where character_id = cid and consumable_id = r.out_id;
    extra := least(extra, greatest(0, cap - held));
    if extra = 0 then return 0; end if;
    insert into public.character_consumables (character_id, consumable_id, qty) values (cid, r.out_id, extra)
    on conflict (character_id, consumable_id) do update set qty = public.character_consumables.qty + excluded.qty;
  elsif r.out_kind = 'resource' then
    extra := public.res_add(cid, r.out_id, extra);
    if extra = 0 then return 0; end if;
  else
    return 0;
  end if;
  perform public.write_log(cid, 'info', format('Your herb-lore pays off: %s extra %s.', extra, r.name));
  return extra;
end $$;

select pg_temp.patch('public.craft(text, integer)'::regprocedure,
  $a$  return r;
end$a$,
  $b$  perform public.alchemy_bonus(c.id, p_recipe, n);
  return r;
end$b$);

-- Gathering herbs teaches a little Alchemy.
create or replace function public.herb_alchemy_xp() returns trigger
language plpgsql security definer set search_path = public as $$
declare r public.resources;
begin
  if new.qty <= coalesce(old.qty, 0) then return new; end if;
  select * into r from public.resources where id = new.resource_id;
  if r.kind = 'herb' then
    perform public.prof_gain(new.character_id, 'alchemy', greatest(1, r.tier * (new.qty - coalesce(old.qty, 0)) / 2));
  end if;
  return new;
end $$;
drop trigger if exists herb_alchemy_xp on public.character_resources;
create trigger herb_alchemy_xp after insert or update of qty on public.character_resources
  for each row execute function public.herb_alchemy_xp();

update public.proficiencies set blurb = 'Brew salves, draughts, oils, charms and flasks. Herbalism gives extra brews.' where id = 'alchemy';

revoke execute on function public.alchemy_bonus(uuid, text, int), public.herb_alchemy_xp() from public, anon, authenticated;
grant execute on function public.alchemy_extra_chance(uuid) to authenticated;

select public.system_chat('Alchemy is a full craft now: brew every potion and flask at the Workshop, plus 8 brews no shop sells. Herbalists brew extra.');
