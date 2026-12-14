-- v0.22.7: the first levels keep their pace (follow-up to 0160, longer fights).
--
-- 0160 doubled the health of every normal monster and made it hit 25% harder. The simulator behind those
-- numbers builds heroes with a class and gear of their level, from level 10 up. Heroes below that have no
-- class band yet and little gear, and on the live game a new hero's first fights went from about 10 turns
-- to 21-25, and classless heroes of levels 3-6 lost most fights against monsters of their own level
-- (26 of 32 won before 0160, 7 of 32 after; measured with starter heroes, Auto-Battle).
--
-- So the bigger bars now arrive gradually for normal and aggressive monsters below level 15:
--   health   x1.3 at level 1 rising in a straight line to the full x2.0 at level 15,
--   attack   unchanged at level 1 rising to the full +25% at level 15.
-- With that the same starter heroes win 25 of 32 again and fights are about a third longer than before
-- 0160 instead of twice as long. Bosses and guards (x1.4 health, +10% attack) stay as 0160 left them.
-- One-time, guarded by a flag; monsters added later are not touched.

do $$
begin
  if exists (select 1 from public.migration_flags where id = 'v0227_early_ease') then return; end if;
  if not exists (select 1 from public.migration_flags where id = 'v0225_bars') then
    raise exception '0162 needs 0160 (flag v0225_bars)';
  end if;
  update public.monsters
     set hp  = greatest(1, round(hp  * (1.3 + 0.7  * (level - 1) / 14.0) / 2.0))::int,
         atk = greatest(1, round(atk * (1.0 + 0.25 * (level - 1) / 14.0) / 1.25))::int
   where kind in ('normal', 'aggressive') and level < 15;
  insert into public.migration_flags (id) values ('v0227_early_ease');
end $$;
