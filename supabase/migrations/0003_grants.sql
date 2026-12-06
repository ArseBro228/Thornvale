-- Newer Supabase projects no longer grant table access to the API roles by
-- default. Row level security (0001) still decides which rows each player sees;
-- these grants only let the API roles read the tables at all. Nobody gets
-- insert/update/delete: every write goes through the game functions.
grant usage on schema public to anon, authenticated;
grant select on public.zones, public.monsters, public.item_templates, public.zone_loot
  to anon, authenticated;
grant select on public.characters, public.inventory, public.adventure_log,
  public.chat_messages, public.world_boss, public.boss_damage
  to authenticated;
