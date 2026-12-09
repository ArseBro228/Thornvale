-- v0.7.3: Magical Essence (stage 7 of the second update).
-- * 7 tiers of essence, a new material in the Resource Bag.
-- * Every magical creature (arcane, fire, frost, lightning or shadow damage) always drops essence of its tier when
--   beaten: 1 from normal ones, 2 from aggressive ones, 5 from bosses. Other creatures drop 1 now and then (15%).
-- * New proficiency Enchanting (the enchanting workshop itself comes in the next update). Its first recipes
--   fuse essence: 3 of a tier make 1 of the next, and 1 can be split back into 2 of the tier below.
-- * Wands, staves and grimoires made at the workshop now also take essence of their tier.
-- Numbers are guesses to tune.

alter table public.resources drop constraint if exists resources_kind_check;
alter table public.resources add constraint resources_kind_check
  check (kind in ('ore', 'gem', 'wood', 'herb', 'hide', 'ingot', 'cutgem', 'plank', 'leather', 'essence'));

insert into public.resources (id, name, kind, tier, value, sort) values
  ('essence_1', 'Faint Mote',          'essence', 1, 6,   101),
  ('essence_2', 'Glimmer Dust',        'essence', 2, 12,  102),
  ('essence_3', 'Arcane Dust',         'essence', 3, 24,  103),
  ('essence_4', 'Shimmering Essence',  'essence', 4, 48,  104),
  ('essence_5', 'Radiant Essence',     'essence', 5, 96,  105),
  ('essence_6', 'Astral Essence',      'essence', 6, 192, 106),
  ('essence_7', 'Primal Essence',      'essence', 7, 384, 107)
on conflict (id) do update set name = excluded.name, kind = excluded.kind, tier = excluded.tier, value = excluded.value, sort = excluded.sort;

insert into public.proficiencies (id, name, kind, blurb, sort) values
  ('enchanting', 'Enchanting', 'crafting', 'Fuse magical essence, and soon enchant gear.', 16)
on conflict (id) do nothing;

-- Fusion: 3 -> 1 up a tier; split: 1 -> 2 down a tier. Enchanting levels follow the material ladder.
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level)
select 'r_essence_up_' || t, 'Fuse ' || (select name from public.resources where id = 'essence_' || t), 'material', 'resource',
       'essence_' || t, 1, jsonb_build_object('essence_' || (t - 1), 3), 2 * t, t, 140 + t, 'enchanting',
       (array[0, 3, 6, 12, 18, 24, 30])[t]
  from generate_series(2, 7) t
on conflict (id) do update set inputs = excluded.inputs, gold = excluded.gold, prof = excluded.prof, prof_level = excluded.prof_level;
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level)
select 'r_essence_down_' || t, 'Split ' || (select name from public.resources where id = 'essence_' || (t + 1)), 'material', 'resource',
       'essence_' || t, 2, jsonb_build_object('essence_' || (t + 1), 1), t, t, 150 + t, 'enchanting', 0
  from generate_series(1, 6) t
on conflict (id) do update set inputs = excluded.inputs, gold = excluded.gold, prof = excluded.prof, prof_level = excluded.prof_level;

-- Magic gear takes 1 essence of its tier.
update public.recipes r set inputs = r.inputs || jsonb_build_object('essence_' || r.tier, 1)
  from public.item_templates t
 where t.id = r.out_id and r.out_kind = 'item' and coalesce(t.spell_power, 0) > 0 and not (r.inputs ? ('essence_' || r.tier));

-- The drop.
create or replace function public.monster_is_magical(p_type text) returns boolean language sql immutable as $$
  select coalesce(p_type, 'physical') in ('arcane', 'fire', 'frost', 'lightning', 'shadow')
$$;

create or replace function public.battle_essence_drop() returns trigger
language plpgsql security definer set search_path = public as $$
declare tier int; n int := 0; mk text; rid text; got int;
begin
  if old.status <> 'active' or new.status <> 'won' or new.settlement_id is not null then return new; end if;
  tier := public.level_tier(coalesce(new.monster_level, 1));
  select kind into mk from public.monsters where id = new.monster_id;
  if public.monster_is_magical(new.m_dmg_type) then
    n := case mk when 'boss' then 5 when 'aggressive' then 2 else 1 end;
  elsif random() < 0.15 then
    n := 1;
  end if;
  if n = 0 then return new; end if;
  rid := 'essence_' || tier;
  got := public.res_add(new.character_id, rid, n);
  if got > 0 then
    perform public.prof_gain(new.character_id, 'enchanting', tier);
    if new.mode <> 'auto' then
      perform public.write_log(new.character_id, 'loot', format('You gather %s %s from the %s.', got,
        (select name from public.resources where id = rid), new.monster_name));
    end if;
  end if;
  return new;
end $$;

drop trigger if exists battle_essence_drop on public.battles;
create trigger battle_essence_drop after update of status on public.battles
  for each row execute function public.battle_essence_drop();

revoke execute on function public.battle_essence_drop() from public, anon, authenticated;

select public.system_chat('Magical creatures now always leave Magical Essence behind. Fuse it at the workshop with the new Enchanting craft.');
