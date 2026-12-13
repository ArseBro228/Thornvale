-- v0.21.6: balance for levels 41-70 (level 70 plan, stage 4). Tuned with scripts/sim.mjs (npm run sim).
--
-- 1. The XP curve past 40 bends down: each level past 40 needs the level-40 amount times (level / 40)^1.3,
--    so a level takes about 830 kills at 40 and about 990 at 69 (it was about 1,900). Levels 1-40 are unchanged.
--    Level 40 to 70 now takes about 18 million XP (was 28 million).
-- 2. Monsters above level 62 grow more slowly (+4.5% health and +3.5% attack a level instead of +6% and
--    +4.5%), because the last gear tier comes at 62 and nothing new arrives for the last eight levels.
-- 3. Arrows for tiers 8-10 (Duskiron, Skyforge and Heartstone heads), at the fletcher and the Ranged Workshop.
-- Re-runnable (the monster change runs once, flag v0216_monsters_62).

create or replace function public.xp_to_next(lvl integer) returns integer language sql immutable as $$
  select case when lvl <= 40 then round(40 * power(lvl, 2.5) + 100)
              else round((40 * power(40, 2.5) + 100) * power(lvl / 40.0, 1.3)) end::int
$$;

do $$
begin
  if exists (select 1 from public.migration_flags where id = 'v0216_monsters_62') then return; end if;
  update public.monsters m
     set hp = greatest(1, round(m.hp * power(1.045 / 1.06, m.level - 62)))::int,
         atk = greatest(1, round(m.atk * power(1.035 / 1.045, m.level - 62)))::int
   where m.level > 62;
  insert into public.migration_flags (id) values ('v0216_monsters_62');
end $$;

-- Arrows: the Thornheart quiver's numbers carried on at the same pace (+6 attack a tier).
do $$
declare v record; base public.item_templates; r public.recipes;
begin
  select * into base from public.item_templates where id = 'arrows_thorn';
  select * into r from public.recipes where out_id = 'arrows_thorn' limit 1;
  for v in select * from (values
      ('arrows_dusk', 'Quiver of Duskiron Arrows', 42, 26, 8),
      ('arrows_sky', 'Quiver of Skyforge Arrows', 52, 32, 9),
      ('arrows_heart', 'Quiver of Heartstone Arrows', 62, 38, 10)) x(id, name, lvl, atk, tier) loop
    insert into public.item_templates
    select (jsonb_populate_record(base, jsonb_build_object('id', v.id, 'name', v.name, 'min_level', v.lvl, 'atk', v.atk,
             'value', round(base.value * power(v.lvl / 32.0, 1.8))))).*
    on conflict (id) do nothing;
    insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
    values ('r_' || v.id, v.name, r.kind, r.out_kind, v.id, r.out_qty,
            jsonb_build_object('ingot_' || v.tier, 1, 'plank_' || v.tier, 2), round(r.gold * power(v.lvl / 32.0, 1.8)), v.tier,
            r.sort + v.tier - 7, r.prof, public.prof_need(v.tier), r.station)
    on conflict (id) do nothing;
    insert into public.shop_stock (npc, item_id, price, sort)
    select s.npc, v.id, round(s.price * power(v.lvl / 32.0, 1.8)), s.sort + v.tier - 7 from public.shop_stock s where s.item_id = 'arrows_thorn'
    on conflict do nothing;
  end loop;
end $$;
