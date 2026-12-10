-- v0.9.7: shields in both hands, and Spikes (Arsen's update 6, point 2). Numbers are guesses to tune.
--
-- * Two shields: either hand already takes a shield (0039). The client now offers both hands for a
--   shield, so a hero can carry a shield in each. Their armor and spikes both count.
-- * Spikes: a new shield attribute. Every point of spikes adds to the share of damage reflected back
--   at whoever hits you, on top of thorns from the skill tree and masteries, and it follows the same
--   rules: with the Crown of Thorns it reflects from the full blow, without it from what got through.
--   - Spiked shields (7 tiers) at the Armorer and the Workshop: spikes 6% (tier 1) to 12% (tier 7),
--     about 15% less armor than a plain shield of the tier.
--   - Any rolled shield (loot, crafting, shops) has a 20% chance to roll a Spikes bonus of 2-6%,
--     more on rarer shields.
--   - Enchanting can put Spikes on shields (up to 6%, more with Enchanting skill).
-- * Battles snapshot the spikes of the shields you hold into your thorns when the fight starts.

alter table public.item_templates add column if not exists spikes numeric not null default 0;

-- ---------------------------------------------------------------------------
-- Spiked shields
-- ---------------------------------------------------------------------------
with tier(n, lvl, metal) as (values (1, 1, 'Wooden'), (2, 5, 'Iron'), (3, 10, 'Steel'), (4, 15, 'Fenforged'),
  (5, 20, 'Ashsteel'), (6, 25, 'Stormsteel'), (7, 30, 'Thornsteel'))
insert into public.item_templates (id, name, slot, rarity, min_level, def, vit, value, spikes, req_str, req_agi, req_int, flavor)
select 'shop_spiked_' || t.n, 'Spiked ' || t.metal || ' Shield', 'shield', s.rarity, t.lvl,
       greatest(1, round(s.def * 0.85)), s.vit, round(s.value * 1.3), round(0.05 + 0.01 * t.n, 3),
       s.req_str, s.req_agi, s.req_int,
       'Studded with nails that face outward. Whoever hits it pays for it.'
  from tier t join public.item_templates s on s.id = 'shop_shield_' || t.n
on conflict (id) do nothing;

insert into public.shop_stock (npc, item_id, price, sort)
select 'armorer', t.id, t.value * 3, t.min_level * 100 + 60 from public.item_templates t where t.id like 'shop\_spiked\_%'
on conflict do nothing;

insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level)
select 'r_shop_spiked_' || split_part(r.out_id, '_', 3), 'Spiked ' || r.name, r.kind, r.out_kind,
       'shop_spiked_' || split_part(r.out_id, '_', 3), 1,
       r.inputs || jsonb_build_object('ingot_' || r.tier, coalesce((r.inputs ->> ('ingot_' || r.tier))::int, 0) + 2),
       round(r.gold * 1.3), r.tier, r.sort + 1, r.prof, r.prof_level
  from public.recipes r where r.out_id like 'shop\_shield\_%'
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Rolled Spikes on shields
-- ---------------------------------------------------------------------------
create or replace function public.inventory_spikes() returns trigger
language plpgsql as $$
declare sl text;
begin
  if new.rarity is null or new.rarity = 'trash' then return new; end if;
  if jsonb_typeof(new.bonus) = 'object' and new.bonus ? 'spikes' then return new; end if;
  select slot into sl from public.item_templates where id = new.item_id;
  if sl is distinct from 'shield' or random() >= 0.20 then return new; end if;
  new.bonus := coalesce(case when jsonb_typeof(new.bonus) = 'object' then new.bonus end, '{}'::jsonb)
    || jsonb_build_object('spikes', round((0.02 + random()::numeric * 0.04) * (1 + 0.15 * greatest(0, public.rarity_rank(new.rarity) - 1)), 3));
  return new;
end $$;
drop trigger if exists inventory_zz_spikes on public.inventory;
create trigger inventory_zz_spikes before insert on public.inventory
  for each row execute function public.inventory_spikes();

-- ---------------------------------------------------------------------------
-- Enchanting can add Spikes to shields
-- ---------------------------------------------------------------------------
create or replace function public.ench_pool(p_slot text) returns text[] language sql immutable as $$
  select array['str', 'agi', 'intellect', 'vit', 'hp_pct', 'crit', 'dodge', 'speed', 'double', 'lifesteal',
               'res_fire', 'res_frost', 'res_lightning', 'res_poison', 'res_shadow', 'res_arcane']
    || case when p_slot = 'weapon' then array['atk'] else array['def'] end
    || case when p_slot = 'shield' then array['spikes'] else '{}'::text[] end
$$;

create or replace function public.ench_max(p_stat text, p_lvl int, p_prof int) returns numeric language sql immutable as $$
  select (case
      when p_stat in ('atk', 'def') then 1 + p_lvl / 3.0
      when p_stat in ('str', 'agi', 'intellect', 'vit') then 1 + p_lvl / 4.0
      when p_stat = 'hp_pct' then 0.05
      when p_stat = 'crit' then 0.03
      when p_stat = 'dodge' then 0.02
      when p_stat = 'speed' then 0.10
      when p_stat = 'double' then 0.04
      when p_stat = 'lifesteal' then 0.03
      when p_stat = 'spikes' then 0.06
      when p_stat like 'res\_%' then 0.03 + 0.0015 * p_lvl
      else 0 end) * (1 + least(100, p_prof) / 100.0)
$$;

-- ---------------------------------------------------------------------------
-- Spikes in fights
-- ---------------------------------------------------------------------------
-- Total spikes of the shields a hero holds (unbroken), as a fraction.
create or replace function public.gear_spikes(cid uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select coalesce(sum(t.spikes * i.quality_mult
                      + coalesce(case when jsonb_typeof(i.bonus) = 'object' then (i.bonus ->> 'spikes')::numeric end, 0)), 0)
    from public.inventory i join public.item_templates t on t.id = i.item_id
   where i.character_id = cid and i.equip_slot in ('hand1', 'hand2') and t.slot = 'shield'
     and coalesce(i.durability, 1) > 0
$$;

create or replace function public.battle_spikes_on_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare s numeric;
begin
  if new.character_id is null or new.hero is null or jsonb_typeof(new.hero) <> 'object' then return new; end if;
  s := least(5, round(public.gear_spikes(new.character_id), 3));
  if s > 0 then
    new.hero := new.hero || jsonb_build_object('spikes', s,
      'thorns', round(coalesce((new.hero ->> 'thorns')::numeric, 0) + s, 3));
  end if;
  return new;
end $$;
drop trigger if exists battle_spikes_on_insert on public.battles;
create trigger battle_spikes_on_insert before insert on public.battles
  for each row execute function public.battle_spikes_on_insert();

revoke execute on function public.gear_spikes(uuid), public.battle_spikes_on_insert(), public.inventory_spikes() from public, anon, authenticated;

-- Admins can give Spikes as a bonus too.
do $$
declare src text;
begin
  src := pg_get_functiondef('public.admin_give_item'::regproc);
  if position('''spikes''' in src) = 0 then
    src := replace(src, '''double'',''lifesteal''];', '''double'',''lifesteal'',''spikes''];');
    execute src;
  end if;
end $$;
