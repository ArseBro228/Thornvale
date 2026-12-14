-- v0.22.9: full mana at the start of a fight, and an easier start for new heroes.
--
-- 1. Ready mana is gone. 0160 let a fight start with at most 40% of the mana bar and kept the rest in a
--    reserve. Players disliked it, and the simulator shows it is not what paces a fight: with the whole
--    bar ready every class still needs 7.6-10.5 turns for a normal monster of its level (levels 10-70,
--    all 16 subclasses), because big damage skills start half cooled down. The dial tempo_start goes to 1,
--    so a fight starts with all the mana you carry and the reserve stays empty. Nothing else changes:
--    opening cooldowns, +4% mana when hurt and stun fatigue stay.
--
-- 2. Softer monsters for the first levels. Measured with fresh starter heroes (no class, starter weapon,
--    Auto-Battle) against normal monsters of their own level, after 0162:
--      level 1-6: 13-20 turns a fight, 47-86% of health lost, 24 of 32 fights won.
--    Now normal and aggressive monsters of levels 1-5 have 0.8x the health and 0.6x the attack they had
--    before 0160, rising in a straight line to the full 0160 numbers (x2.0 health, +25% attack) at level 15:
--      level 1-6: 8-12 turns a fight, 21-56% of health lost, 30 of 32 fights won.
--    Bosses, guards and everything from level 15 up stay as they are.
--    The update starts from what 0162 left: health x(1.3 + 0.7(L-1)/14)/2, attack x(1 + 0.25(L-1)/14)/1.25.
-- One-time, guarded by a flag.

update public.combat_tune
   set val = 1, note = 'Share of the mana bar ready when a fight starts (1 = all of it, no reserve)'
 where key = 'tempo_start';

do $$
begin
  if exists (select 1 from public.migration_flags where id = 'v0229_easy_start') then return; end if;
  if not exists (select 1 from public.migration_flags where id = 'v0227_early_ease') then
    raise exception '0164 needs 0162 (flag v0227_early_ease)';
  end if;
  update public.monsters m
     set hp  = greatest(1, round(m.hp  * (0.8 + 1.2  * g.ramp) / (1.3 + 0.7  * (m.level - 1) / 14.0)))::int,
         atk = greatest(1, round(m.atk * (0.6 + 0.65 * g.ramp) / (1.0 + 0.25 * (m.level - 1) / 14.0)))::int
    from (select id, greatest(0, least(1, (level - 5) / 10.0)) as ramp from public.monsters) g
   where g.id = m.id and m.kind in ('normal', 'aggressive') and m.level < 15;
  insert into public.migration_flags (id) values ('v0229_easy_start');
end $$;
