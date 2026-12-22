-- v0.34.4: fair fights at levels 11 to 26 (found by playing every class through them, 8 classes x 9 levels x 3 kits).
-- Won Auto-Battles were 95-100% at levels 10-12, then 84% at 14 (rangers and necromancers 56%, bards 69%), 88% at 18
-- (rangers 50%), and a fight there took 17-20 turns against 7 at level 10. Three causes, three changes:
-- 1. Monsters grow into their full strength between levels 5 and 22 instead of 5 and 15 (0162/0164 ended the gentle part
--    at 15, exactly where a hero's gear and skills fall behind): health and attack of the ordinary monsters of levels 11
--    to 21 follow the longer slope. Levels 1-10 and 22+ keep their numbers, bosses and guardians too.
-- 2. The noise of a fight brings help only during its first 8 turns. A fight that ran long drew a second and a third
--    monster, which made it longer still. The chance a turn is 12% instead of 15%.
-- 3. A bow at point blank hits for 10% less instead of 25%: Auto-Battle never steps back, so an archer who hunts with it
--    fought most of the fight at that penalty.
-- Re-runnable.

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- 1. The slope. The marker keeps a second run from softening them twice.
do $$ begin
  if exists (select 1 from public.combat_tune where key = 'mid_slope_to') then return; end if;
  insert into public.combat_tune (key, val, note) values ('mid_slope_to', 22, 'level at which ordinary monsters reach their full strength (v0.34.4; 15 before, the numbers are in monsters)');
  update public.monsters set
      hp  = round(hp * (0.8 + 1.2 * (level - 5) / 17.0) / least(2.0, 0.8 + 1.2 * (level - 5) / 10.0)),
      atk = round(atk * (0.925 + 0.325 * (level - 10) / 12.0) / least(1.25, 0.6 + 0.65 * (level - 5) / 10.0))
   where kind in ('normal', 'aggressive') and level between 11 and 21;
end $$;

-- 2. Help comes early or not at all.
insert into public.combat_tune (key, val, note) values ('aid_to_turn', 8, 'Last turn on which a monster can come to help')
on conflict (key) do nothing;
update public.combat_tune set val = 0.12 where key = 'aid_chance' and val = 0.15;
select pg_temp.patch('public.battle_aid(public.battles)', 'or b.turn < public.ct(''aid_from_turn'')::int',
  'or b.turn < public.ct(''aid_from_turn'')::int or b.turn > public.ct(''aid_to_turn'')::int /* v0344 */');

-- 3. Bows up close.
update public.weapon_types set near = 0.10, blurb = replace(blurb, 'Point blank: 25% less', 'Point blank: 10% less') where id = 'bow';
