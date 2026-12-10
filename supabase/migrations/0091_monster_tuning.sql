-- v0.13.7: monster and boss strength re-tuned for the new attribute rules (0090) and monster kits (0089).
--
-- Worked out with a fight simulator (honest builds of every class at levels 12, 20, 28 and 40, shop gear,
-- a careful player who defends announced blows and heals under 45%):
-- * Ordinary monsters and ambushers above level 10 gain 4% health and 2% attack per level past 10
--   (level 20: +40% / +20%, level 30: +80% / +40%, level 40: +120% / +60%). An even fight now takes
--   4 to 10 turns and costs a third of your health instead of one or two blows.
-- * Bosses have two bars since 0089, so each bar is smaller than the old single bar: health x (0.42 + 0.0045
--   per level), attack x (0.55 + 0.005 per level). Level 28: bars of 55% and 71% of the old bar (126% in all).
--   An even boss fight takes 20 to 40 turns and three to six doses of medicine.
-- * Garrison guards are untouched.
-- One-time (guarded by a flag), so it is safe to run again.

create table if not exists public.migration_flags (id text primary key, done_at timestamptz not null default now());

do $$
begin
  if exists (select 1 from public.migration_flags where id = 'v0137_monster_scale') then return; end if;
  update public.monsters m set
    hp  = greatest(1, round(m.hp  * (1 + greatest(0, m.level - 10) * 0.04)))::int,
    atk = greatest(1, round(m.atk * (1 + greatest(0, m.level - 10) * 0.02)))::int
   where m.kind in ('normal', 'aggressive');
  update public.monsters m set
    hp  = greatest(1, round(m.hp  * (0.42 + 0.0045 * m.level)))::int,
    atk = greatest(1, round(m.atk * (0.55 + 0.005 * m.level)))::int
   where m.kind = 'boss';
  insert into public.migration_flags (id) values ('v0137_monster_scale');
end $$;
