-- v0.22.10: dungeons. Re-runnable.
--
-- * Dungeons are scattered over the whole world (about one land in nine, every kingdom and continent, and
--   one under the old quarry on Hearthmoor Isle). Each is a stair of 3 to 7 floors going down.
-- * A floor is a place like any other (public.zones with dungeon + floor set), so fights, Auto-Battle, parties,
--   Call for help, the ground and "Here now" all work down there with no new rules.
-- * Each floor has three ordinary monsters and one guardian (a boss). The way down opens for a hero once that
--   hero has beaten the guardian of the floor above; it stays open for good.
-- * Deeper is harder: two levels per floor, and on top of that every floor adds health and attack.
--   Deeper pays better: XP, gold and drop chances grow with every floor, each floor's first clear gives a chest,
--   and the last guardian of every dungeon guards a relic that drops nowhere else.
-- * A hero beaten in a dungeon is carried back up to the entrance.
--
-- Where the dungeons are and what things are called comes from scripts/dungeongen.mjs (the data block below).
-- The monsters, their strength and the loot are worked out here from what already lives at each floor's level.
-- All numbers are first guesses.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.dungeons (
  id          text primary key,
  name        text not null,
  kind        text not null check (kind in ('crypt', 'mine', 'ruin', 'sunken', 'warren', 'forge', 'ice')),
  region      text not null references public.regions(id),
  entry       text not null references public.zones(id),
  min_level   int not null,
  floors      int not null check (floors between 1 and 12),
  description text not null,
  floor_names text[] not null,
  relic       text references public.item_templates(id),
  sort        int not null default 0
);
alter table public.dungeons enable row level security;
drop policy if exists "content is public" on public.dungeons;
create policy "content is public" on public.dungeons for select using (true);
grant select on public.dungeons to anon, authenticated;

alter table public.zones add column if not exists dungeon text references public.dungeons(id);
alter table public.zones add column if not exists floor int;
create index if not exists zones_dungeon_idx on public.zones (dungeon) where dungeon is not null;

-- The client keeps this table on the device (v0.22.4), so its changes are noted like the other content tables.
do $$
begin
  if to_regprocedure('public.content_note_ins()') is null then return; end if;
  drop trigger if exists content_note_ins on public.dungeons;
  drop trigger if exists content_note_upd on public.dungeons;
  drop trigger if exists content_note_del on public.dungeons;
  drop trigger if exists content_note_trunc on public.dungeons;
  create trigger content_note_ins after insert on public.dungeons referencing new table as n for each statement execute function public.content_note_ins();
  create trigger content_note_upd after update on public.dungeons referencing old table as o new table as n for each statement execute function public.content_note_upd();
  create trigger content_note_del after delete on public.dungeons referencing old table as o for each statement execute function public.content_note_del();
  create trigger content_note_trunc after truncate on public.dungeons for each statement execute function public.content_note_trunc();
  insert into public.content_changes (name) values ('dungeons');
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- The dials
-- ---------------------------------------------------------------------------------------------------------------
-- How much more a dungeon monster pays (XP, gold, drop chance) than the same monster outside: +10% per floor.
create or replace function public.dungeon_mult(p_monster text) returns numeric
language sql stable security definer set search_path = public as $$
  select coalesce((select 1 + 0.10 * z.floor from public.monsters m join public.zones z on z.id = m.zone_id
                    where m.id = p_monster and z.dungeon is not null), 1)::numeric
$$;
-- The guardian whose defeat opens the way to this place (null: the way is always open).
create or replace function public.dungeon_gate(p_zone text) returns text
language sql stable security definer set search_path = public as $$
  select m.id from public.zones z
    join public.zones up on up.dungeon = z.dungeon and up.floor = z.floor - 1
    join public.monsters m on m.zone_id = up.id and m.kind = 'boss'
   where z.id = p_zone and z.dungeon is not null and z.floor > 1
   order by m.id limit 1
$$;
-- May this hero walk to that place? Outside dungeons and on first floors: always.
create or replace function public.dungeon_way_open(cid uuid, p_zone text) returns boolean
language sql stable security definer set search_path = public as $$
  select public.dungeon_gate(p_zone) is null
      or exists (select 1 from public.monster_records r
                  where r.character_id = cid and r.monster_id = public.dungeon_gate(p_zone) and r.kills > 0)
$$;
revoke all on function public.dungeon_mult(text), public.dungeon_gate(text), public.dungeon_way_open(uuid, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- Where they are and what they are called
-- ---------------------------------------------------------------------------------------------------------------
create temp table tv_dungeons (
  id text primary key, name text, kind text, region text, blurb text, floor_names text[], guards text[], pre text[],
  relic text, relic_name text, relic_slot text, relic_rarity text, relic_seed jsonb
) on commit drop;

-- @@data start
-- 60 dungeons. Written by scripts/dungeongen.mjs: do not edit by hand.
insert into tv_dungeons (id, name, kind, region, blurb, floor_names, guards, pre, relic, relic_name, relic_slot, relic_rarity, relic_seed) values
  ('gnawed_deep', 'The Gnawed Deep', 'warren', 'quarry_road', 'Nobody built this. It was chewed, clawed and grown, and it is still getting bigger.', array['The Mouth', 'The Spore Galleries', 'The Brood Heart'], array['The Mouth Guard', 'The Root Coil', 'The Brood Mother'], array['Burrow', 'Spore-Ridden', 'Heart-Brood'], 'dg_relic_gnawed_deep', 'Brood Mother''s Fang Ring', 'ring', 'epic', '{"str":3,"vit":2}'::jsonb),
  ('rootmaw_warren', 'Rootmaw Warren', 'warren', 'lanternglade', 'Nobody built this. It was chewed, clawed and grown, and it is still getting bigger.', array['The Mouth', 'The Larder', 'The Hatchery', 'The Brood Heart'], array['The Mouth Guard', 'The Spore Tender', 'The Root Coil', 'Old Gnaw'], array['Burrow', 'Larder', 'Brood', 'Heart-Brood'], 'dg_relic_rootmaw_warren', 'Old Gnaw''s Incisor', 'artifact', 'epic', '{"dex":3,"agi":2}'::jsonb),
  ('thousand_burrows', 'The Thousand Burrows', 'warren', 'kl_ivy_glimmerwood', 'Nobody built this. It was chewed, clawed and grown, and it is still getting bigger.', array['The Mouth', 'The Larder', 'The Hatchery', 'The Brood Heart'], array['The Mouth Guard', 'The Spore Tender', 'The Root Coil', 'The Rootmaw'], array['Burrow', 'Larder', 'Brood', 'Heart-Brood'], 'dg_relic_thousand_burrows', 'Rootmaw Seed', 'artifact', 'epic', '{"str":3,"vit":2}'::jsonb),
  ('drowned_stair', 'The Drowned Stair', 'sunken', 'kl_palestrand', 'Half of it belongs to the tide. The other half belongs to what the tide brought in.', array['The Tide Door', 'The Brine Gallery', 'The Kelp Nave', 'The Fathom Chamber'], array['The Tide Warden', 'The Wreck Hoarder', 'The Pool Dweller', 'The Drowned Captain'], array['Tide', 'Barnacled', 'Kelp-Hung', 'Fathom'], 'dg_relic_drowned_stair', 'Drowned Captain''s Ring', 'ring', 'epic', '{"vit":2,"resolve":2,"spirit":1}'::jsonb),
  ('gullet_of_the_tide', 'Gullet of the Tide', 'sunken', 'kl_harrowfirth', 'Half of it belongs to the tide. The other half belongs to what the tide brought in.', array['The Tide Door', 'The Brine Gallery', 'The Kelp Nave', 'The Fathom Chamber'], array['The Tide Warden', 'The Wreck Hoarder', 'The Pool Dweller', 'Mother Brine'], array['Tide', 'Barnacled', 'Kelp-Hung', 'Fathom'], 'dg_relic_gullet_of_the_tide', 'Mother Brine''s Pearl', 'necklace', 'epic', '{"intellect":3,"spirit":2}'::jsonb),
  ('hollow_stair', 'The Hollow Stair', 'crypt', 'kl_saintheath', 'Stairs worn hollow by mourners, then by nobody. The dead here were buried deep for a reason.', array['The Lych Gate', 'The Ossuary', 'The Drowned Crypt', 'The Sealed Tomb'], array['The Lych Warden', 'The Candle Mother', 'The Crownless King', 'Ossric the Unburied'], array['Gravebound', 'Bone-Pale', 'Shrouded', 'Deathless'], 'dg_relic_hollow_stair', 'Signet of the Unburied', 'ring', 'epic', '{"dex":3,"agi":2}'::jsonb),
  ('buried_archive', 'The Buried Archive', 'ruin', 'kl_dunewell', 'Vael built downward as proudly as it built up. The Empire is gone. Its cellars did not notice.', array['The Broken Gate', 'The Archive', 'The Cistern', 'The Sealed Vault'], array['The Gate Sentinel', 'The Brass Proctor', 'The Oathkeeper', 'Proctor Varian the Unrelieved'], array['Vault', 'Brass-Bound', 'Cistern', 'Sealed'], 'dg_relic_buried_archive', 'Proctor''s Seal Ring', 'ring', 'epic', '{"dex":3,"agi":2}'::jsonb),
  ('cinder_stair', 'The Cinder Stair', 'forge', 'cinder_plain', 'Somebody lit these fires on purpose, a long time ago. Nobody has been able to put them out.', array['The Ash Door', 'The Bellows Room', 'The Magma Walk', 'The Heart Furnace'], array['The Ash Doorman', 'The Master Caster', 'The Crucible Tender', 'The Emberwright'], array['Cinder', 'Soot-Blind', 'Magma', 'Furnace-Born'], 'dg_relic_cinder_stair', 'Emberwright''s Signet', 'ring', 'epic', '{"str":3,"vit":2}'::jsonb),
  ('deepvein_delve', 'Deepvein Delve', 'mine', 'kl_stagtower', 'The miners dug until something answered. The lamps are still hanging where they dropped them.', array['The Adit', 'The Flooded Level', 'The Crystal Seam', 'The Lode Heart'], array['The Shift Boss', 'The Hoist Breaker', 'The Deep Foreman', 'The Thing in the Lode'], array['Tunnel', 'Sump', 'Ore-Scaled', 'Lode-Mad'], 'dg_relic_deepvein_delve', 'Lodeheart Ring', 'ring', 'epic', '{"str":3,"vit":2}'::jsonb),
  ('brine_vaults', 'The Brine Vaults', 'sunken', 'kl_weep_shallows', 'Half of it belongs to the tide. The other half belongs to what the tide brought in.', array['The Tide Door', 'The Brine Gallery', 'The Kelp Nave', 'The Fathom Chamber'], array['The Tide Warden', 'The Wreck Hoarder', 'The Pool Dweller', 'The Tide That Stayed'], array['Tide', 'Barnacled', 'Kelp-Hung', 'Fathom'], 'dg_relic_brine_vaults', 'Tide-Stayed Charm', 'necklace', 'epic', '{"vit":2,"resolve":2,"spirit":1}'::jsonb),
  ('vault_of_the_ninth_legion', 'Vault of the Ninth Legion', 'ruin', 'caravan_rest', 'Vael built downward as proudly as it built up. The Empire is gone. Its cellars did not notice.', array['The Broken Gate', 'The Archive', 'The Brass Halls', 'The Oath Chamber', 'The Sealed Vault'], array['The Gate Sentinel', 'The Archivist', 'The Brass Proctor', 'The Oathkeeper', 'The Ninth Standard'], array['Vault', 'Brass-Bound', 'Oathsworn', 'Imperial', 'Sealed'], 'dg_relic_vault_of_the_ninth_legion', 'Ninth Legion Phalera', 'necklace', 'epic', '{"vit":2,"resolve":2,"spirit":1}'::jsonb),
  ('rime_stair', 'The Rime Stair', 'ice', 'kl_skaldhaug', 'The cold goes down further than the stairs do. What froze here did not die of it.', array['The Snow Door', 'The Icicle Gallery', 'The Frozen Lake', 'The Crevasse', 'The Heart of Winter'], array['The Snow Sentinel', 'The Icicle Warden', 'The Lake Sleeper', 'The Crevasse Horror', 'The Winter Jarl'], array['Rime', 'Icicle', 'Lake-Frozen', 'Crevasse', 'Winterheart'], 'dg_relic_rime_stair', 'Winter Jarl''s Arm Ring', 'ring', 'epic', '{"str":3,"vit":2}'::jsonb),
  ('sporefall_hollows', 'Sporefall Hollows', 'warren', 'kl_sorrelroot', 'Nobody built this. It was chewed, clawed and grown, and it is still getting bigger.', array['The Mouth', 'The Larder', 'The Spore Galleries', 'The Root Vault', 'The Brood Heart'], array['The Mouth Guard', 'The Larder Keeper', 'The Spore Tender', 'The Root Coil', 'King of a Thousand Burrows'], array['Burrow', 'Larder', 'Spore-Ridden', 'Pale', 'Heart-Brood'], 'dg_relic_sporefall_hollows', 'Burrow King''s Collar', 'necklace', 'epic', '{"vit":2,"resolve":2,"spirit":1}'::jsonb),
  ('barrow_of_the_nine_lamps', 'Barrow of the Nine Lamps', 'crypt', 'kl_hart_battlefields', 'Stairs worn hollow by mourners, then by nobody. The dead here were buried deep for a reason.', array['The Lych Gate', 'The Ossuary', 'The Hall of Candles', 'The Kings'' Row', 'The Sealed Tomb'], array['The Lych Warden', 'The Bone Warden', 'The Candle Mother', 'The Crownless King', 'Lady Maren of the Long Sleep'], array['Gravebound', 'Bone-Pale', 'Tallow-Eyed', 'Crypt-Fed', 'Deathless'], 'dg_relic_barrow_of_the_nine_lamps', 'Pall-Thread Amulet', 'necklace', 'epic', '{"dex":3,"agi":2}'::jsonb),
  ('ashmaw_foundry', 'Ashmaw Foundry', 'forge', 'warbanner_hill', 'Somebody lit these fires on purpose, a long time ago. Nobody has been able to put them out.', array['The Ash Door', 'The Bellows Room', 'The Casting Floor', 'The Crucible', 'The Heart Furnace'], array['The Ash Doorman', 'The Bellows Keeper', 'The Master Caster', 'The Crucible Tender', 'Slagfather Dorn'], array['Cinder', 'Soot-Blind', 'Cast-Iron', 'Crucible', 'Furnace-Born'], 'dg_relic_ashmaw_foundry', 'Slagfather''s Bead', 'necklace', 'epic', '{"vit":2,"resolve":2,"spirit":1}'::jsonb),
  ('wreckers_grotto', 'Wreckers'' Grotto', 'sunken', 'kl_greymere', 'Half of it belongs to the tide. The other half belongs to what the tide brought in.', array['The Tide Door', 'The Brine Gallery', 'The Wreck Hall', 'The Black Pools', 'The Fathom Chamber'], array['The Tide Warden', 'The Brine Hag', 'The Wreck Hoarder', 'The Pool Dweller', 'Old Saltmaw'], array['Tide', 'Barnacled', 'Wreck', 'Blackwater', 'Fathom'], 'dg_relic_wreckers_grotto', 'Saltmaw Tooth Pendant', 'necklace', 'epic', '{"vit":2,"resolve":2,"spirit":1}'::jsonb),
  ('forsaken_lode', 'The Forsaken Lode', 'mine', 'kl_goldshard', 'The miners dug until something answered. The lamps are still hanging where they dropped them.', array['The Adit', 'The Flooded Level', 'The Great Hoist', 'The Deep Workings', 'The Lode Heart'], array['The Shift Boss', 'The Sump Horror', 'The Hoist Breaker', 'The Deep Foreman', 'Foreman Brask the Buried'], array['Tunnel', 'Sump', 'Lampless', 'Deep-Bred', 'Lode-Mad'], 'dg_relic_forsaken_lode', 'Knocker''s Lucky Nugget', 'artifact', 'epic', '{"dex":3,"agi":2}'::jsonb),
  ('quiet_vaults', 'The Quiet Vaults', 'crypt', 'kl_sorrel_blightwood', 'Stairs worn hollow by mourners, then by nobody. The dead here were buried deep for a reason.', array['The Lych Gate', 'The Ossuary', 'The Hall of Candles', 'The Kings'' Row', 'The Sealed Tomb'], array['The Lych Warden', 'The Bone Warden', 'The Candle Mother', 'The Crownless King', 'The Pale Sexton'], array['Gravebound', 'Bone-Pale', 'Tallow-Eyed', 'Crypt-Fed', 'Deathless'], 'dg_relic_quiet_vaults', 'The Sexton''s Key', 'artifact', 'epic', '{"vit":2,"resolve":2,"spirit":1}'::jsonb),
  ('blackdamp_workings', 'Blackdamp Workings', 'mine', 'kl_wardchapel', 'The miners dug until something answered. The lamps are still hanging where they dropped them.', array['The Adit', 'The Flooded Level', 'The Great Hoist', 'The Deep Workings', 'The Lode Heart'], array['The Shift Boss', 'The Sump Horror', 'The Hoist Breaker', 'The Deep Foreman', 'The Ore-Eater'], array['Tunnel', 'Sump', 'Lampless', 'Deep-Bred', 'Lode-Mad'], 'dg_relic_blackdamp_workings', 'Foreman''s Whistle', 'artifact', 'epic', '{"str":3,"vit":2}'::jsonb),
  ('sunken_colonnade', 'The Sunken Colonnade', 'ruin', 'stormcrag_peaks', 'Vael built downward as proudly as it built up. The Empire is gone. Its cellars did not notice.', array['The Broken Gate', 'The Archive', 'The Brass Halls', 'The Oath Chamber', 'The Sealed Vault'], array['The Gate Sentinel', 'The Archivist', 'The Brass Proctor', 'The Oathkeeper', 'Archivist Sel'], array['Vault', 'Brass-Bound', 'Oathsworn', 'Imperial', 'Sealed'], 'dg_relic_sunken_colonnade', 'The Archivist''s Lens', 'artifact', 'epic', '{"str":3,"vit":2}'::jsonb),
  ('brood_tunnels', 'The Brood Tunnels', 'warren', 'kl_weep_rotfens', 'Nobody built this. It was chewed, clawed and grown, and it is still getting bigger.', array['The Mouth', 'The Larder', 'The Spore Galleries', 'The Root Vault', 'The Brood Heart'], array['The Mouth Guard', 'The Larder Keeper', 'The Spore Tender', 'The Root Coil', 'The Sporefather'], array['Burrow', 'Larder', 'Spore-Ridden', 'Pale', 'Heart-Brood'], 'dg_relic_brood_tunnels', 'Sporefather''s Cap', 'artifact', 'epic', '{"str":3,"vit":2}'::jsonb),
  ('saint_odrans_undercroft', 'Saint Odran''s Undercroft', 'crypt', 'black_orchard', 'Stairs worn hollow by mourners, then by nobody. The dead here were buried deep for a reason.', array['The Lych Gate', 'The Ossuary', 'The Hall of Candles', 'The Kings'' Row', 'The Sealed Tomb'], array['The Lych Warden', 'The Bone Warden', 'The Candle Mother', 'The Crownless King', 'Abbot Thessaly the Hollow'], array['Gravebound', 'Bone-Pale', 'Tallow-Eyed', 'Crypt-Fed', 'Deathless'], 'dg_relic_saint_odrans_undercroft', 'Reliquary of the Long Sleep', 'artifact', 'epic', '{"str":3,"vit":2}'::jsonb),
  ('weeping_catacombs', 'The Weeping Catacombs', 'crypt', 'kl_reed_withered_groves', 'Stairs worn hollow by mourners, then by nobody. The dead here were buried deep for a reason.', array['The Lych Gate', 'The Ossuary', 'The Hall of Candles', 'The Kings'' Row', 'The Sealed Tomb'], array['The Lych Warden', 'The Bone Warden', 'The Candle Mother', 'The Crownless King', 'The Mourner Without a Face'], array['Gravebound', 'Bone-Pale', 'Tallow-Eyed', 'Crypt-Fed', 'Deathless'], 'dg_relic_weeping_catacombs', 'Mourner''s Black Band', 'ring', 'epic', '{"dex":3,"agi":2}'::jsonb),
  ('lychfield_barrow', 'Lychfield Barrow', 'crypt', 'kl_ruin_thornwastes', 'Stairs worn hollow by mourners, then by nobody. The dead here were buried deep for a reason.', array['The Lych Gate', 'The Ossuary', 'The Hall of Candles', 'The Kings'' Row', 'The Sealed Tomb'], array['The Lych Warden', 'The Bone Warden', 'The Candle Mother', 'The Crownless King', 'Old King Halwyn'], array['Gravebound', 'Bone-Pale', 'Tallow-Eyed', 'Crypt-Fed', 'Deathless'], 'dg_relic_lychfield_barrow', 'Crown-Shard Pendant', 'necklace', 'epic', '{"str":3,"vit":2}'::jsonb),
  ('sea_kings_cellar', 'The Sea King''s Cellar', 'sunken', 'kl_greytrench', 'Half of it belongs to the tide. The other half belongs to what the tide brought in.', array['The Tide Door', 'The Brine Gallery', 'The Wreck Hall', 'The Black Pools', 'The Fathom Chamber'], array['The Tide Warden', 'The Brine Hag', 'The Wreck Hoarder', 'The Pool Dweller', 'The Bell Ringer Below'], array['Tide', 'Barnacled', 'Wreck', 'Blackwater', 'Fathom'], 'dg_relic_sea_kings_cellar', 'Clapper of the Sunken Bell', 'artifact', 'epic', '{"intellect":3,"spirit":2}'::jsonb),
  ('glaciers_gullet', 'Glacier''s Gullet', 'ice', 'kl_greywyrm', 'The cold goes down further than the stairs do. What froze here did not die of it.', array['The Snow Door', 'The Icicle Gallery', 'The Frozen Lake', 'The Crevasse', 'The Heart of Winter'], array['The Snow Sentinel', 'The Icicle Warden', 'The Lake Sleeper', 'The Crevasse Horror', 'Old Frostmaw'], array['Rime', 'Icicle', 'Lake-Frozen', 'Crevasse', 'Winterheart'], 'dg_relic_glaciers_gullet', 'Frostmaw Fang', 'artifact', 'epic', '{"vit":2,"resolve":2,"spirit":1}'::jsonb),
  ('halls_of_the_brass_oath', 'Halls of the Brass Oath', 'ruin', 'kl_mantle_eyries', 'Vael built downward as proudly as it built up. The Empire is gone. Its cellars did not notice.', array['The Broken Gate', 'The Archive', 'The Brass Halls', 'The Oath Chamber', 'The Sealed Vault'], array['The Gate Sentinel', 'The Archivist', 'The Brass Proctor', 'The Oathkeeper', 'The Brass Magistrate'], array['Vault', 'Brass-Bound', 'Oathsworn', 'Imperial', 'Sealed'], 'dg_relic_halls_of_the_brass_oath', 'Brass Oath Token', 'artifact', 'epic', '{"intellect":3,"spirit":2}'::jsonb),
  ('slag_deeps', 'The Slag Deeps', 'forge', 'kl_smelt_wyrmrest', 'Somebody lit these fires on purpose, a long time ago. Nobody has been able to put them out.', array['The Ash Door', 'The Bellows Room', 'The Casting Floor', 'The Crucible', 'The Heart Furnace'], array['The Ash Doorman', 'The Bellows Keeper', 'The Master Caster', 'The Crucible Tender', 'The Unquenched'], array['Cinder', 'Soot-Blind', 'Cast-Iron', 'Crucible', 'Furnace-Born'], 'dg_relic_slag_deeps', 'The Unquenched Coal', 'artifact', 'epic', '{"dex":3,"agi":2}'::jsonb),
  ('mothers_larder', 'Mother''s Larder', 'warren', 'kl_rotruin', 'Nobody built this. It was chewed, clawed and grown, and it is still getting bigger.', array['The Mouth', 'The Larder', 'The Spore Galleries', 'The Root Vault', 'The Brood Heart'], array['The Mouth Guard', 'The Larder Keeper', 'The Spore Tender', 'The Root Coil', 'She Who Moults'], array['Burrow', 'Larder', 'Spore-Ridden', 'Pale', 'Heart-Brood'], 'dg_relic_mothers_larder', 'Moult-Shell Amulet', 'necklace', 'epic', '{"intellect":3,"spirit":2}'::jsonb),
  ('singing_shafts', 'The Singing Shafts', 'mine', 'kl_glimrim', 'The miners dug until something answered. The lamps are still hanging where they dropped them.', array['The Adit', 'The Flooded Level', 'The Great Hoist', 'The Deep Workings', 'The Lode Heart'], array['The Shift Boss', 'The Sump Horror', 'The Hoist Breaker', 'The Deep Foreman', 'Old Knocker'], array['Tunnel', 'Sump', 'Lampless', 'Deep-Bred', 'Lode-Mad'], 'dg_relic_singing_shafts', 'Ore-Eater''s Tooth', 'artifact', 'epic', '{"intellect":3,"spirit":2}'::jsonb),
  ('imperial_undercourt', 'The Imperial Undercourt', 'ruin', 'mirror_dunes', 'Vael built downward as proudly as it built up. The Empire is gone. Its cellars did not notice.', array['The Broken Gate', 'The Archive', 'The Brass Halls', 'The Oath Chamber', 'The Sealed Vault'], array['The Gate Sentinel', 'The Archivist', 'The Brass Proctor', 'The Oathkeeper', 'Tallymaster Ghoul'], array['Vault', 'Brass-Bound', 'Oathsworn', 'Imperial', 'Sealed'], 'dg_relic_imperial_undercourt', 'Tallymaster''s Abacus Bead', 'necklace', 'epic', '{"vit":2,"resolve":2,"spirit":1}'::jsonb),
  ('hammerfall_deeps', 'Hammerfall Deeps', 'mine', 'kl_bleak_wildlands', 'The miners dug until something answered. The lamps are still hanging where they dropped them.', array['The Adit', 'The Flooded Level', 'The Great Hoist', 'The Deep Workings', 'The Lode Heart'], array['The Shift Boss', 'The Sump Horror', 'The Hoist Breaker', 'The Deep Foreman', 'The Blackdamp Queen'], array['Tunnel', 'Sump', 'Lampless', 'Deep-Bred', 'Lode-Mad'], 'dg_relic_hammerfall_deeps', 'Blackdamp Canary Charm', 'necklace', 'epic', '{"intellect":3,"spirit":2}'::jsonb),
  ('cistern_of_a_thousand_steps', 'Cistern of a Thousand Steps', 'ruin', 'kl_voidveil', 'Vael built downward as proudly as it built up. The Empire is gone. Its cellars did not notice.', array['The Broken Gate', 'The Archive', 'The Brass Halls', 'The Oath Chamber', 'The Sealed Vault'], array['The Gate Sentinel', 'The Archivist', 'The Brass Proctor', 'The Oathkeeper', 'The Emperor''s Last Clerk'], array['Vault', 'Brass-Bound', 'Oathsworn', 'Imperial', 'Sealed'], 'dg_relic_cistern_of_a_thousand_steps', 'Imperial Clerk''s Signet', 'ring', 'epic', '{"dex":3,"agi":2}'::jsonb),
  ('shuttered_treasury', 'The Shuttered Treasury', 'ruin', 'kl_starmist', 'Vael built downward as proudly as it built up. The Empire is gone. Its cellars did not notice.', array['The Broken Gate', 'The Archive', 'The Brass Halls', 'The Oath Chamber', 'The Sealed Vault'], array['The Gate Sentinel', 'The Archivist', 'The Brass Proctor', 'The Oathkeeper', 'Legate Corvane'], array['Vault', 'Brass-Bound', 'Oathsworn', 'Imperial', 'Sealed'], 'dg_relic_shuttered_treasury', 'Legate''s Laurel Pin', 'necklace', 'epic', '{"str":3,"vit":2}'::jsonb),
  ('saltmaw_caves', 'Saltmaw Caves', 'sunken', 'cl_giant_sinks', 'Half of it belongs to the tide. The other half belongs to what the tide brought in.', array['The Tide Door', 'The Wet Stair', 'The Brine Gallery', 'The Kelp Nave', 'The Black Pools', 'The Fathom Chamber'], array['The Tide Warden', 'The Stair Eel', 'The Wreck Hoarder', 'The Kelp Shepherd', 'The Pool Dweller', 'Queen of the Lowtide'], array['Tide', 'Brine-Soaked', 'Barnacled', 'Kelp-Hung', 'Blackwater', 'Fathom'], 'dg_relic_saltmaw_caves', 'Lowtide Crown Shard', 'artifact', 'epic', '{"intellect":3,"spirit":2}'::jsonb),
  ('lampless_galleries', 'The Lampless Galleries', 'mine', 'cl_pale_barrows', 'The miners dug until something answered. The lamps are still hanging where they dropped them.', array['The Adit', 'The Upper Galleries', 'The Flooded Level', 'The Crystal Seam', 'The Deep Workings', 'The Lode Heart'], array['The Shift Boss', 'The Gallery Stalker', 'The Hoist Breaker', 'The Seam Mother', 'The Deep Foreman', 'Korrin Goldblind'], array['Tunnel', 'Dust-Blind', 'Sump', 'Ore-Scaled', 'Deep-Bred', 'Lode-Mad'], 'dg_relic_lampless_galleries', 'Goldblind''s Loupe', 'artifact', 'epic', '{"intellect":3,"spirit":2}'::jsonb),
  ('candleless_crypt', 'The Candleless Crypt', 'crypt', 'cl_oldglen', 'Stairs worn hollow by mourners, then by nobody. The dead here were buried deep for a reason.', array['The Lych Gate', 'The Upper Vaults', 'The Ossuary', 'The Drowned Crypt', 'The Kings'' Row', 'The Sealed Tomb'], array['The Lych Warden', 'The Vault Keeper', 'The Candle Mother', 'The Drowned Abbot', 'The Crownless King', 'Sister Veil'], array['Gravebound', 'Mouldering', 'Bone-Pale', 'Shrouded', 'Crypt-Fed', 'Deathless'], 'dg_relic_candleless_crypt', 'Veil Pin of the Quiet Sister', 'necklace', 'epic', '{"str":3,"vit":2}'::jsonb),
  ('greeds_end_mine', 'Greed''s End Mine', 'mine', 'cl_wyrmeyrie', 'The miners dug until something answered. The lamps are still hanging where they dropped them.', array['The Adit', 'The Upper Galleries', 'The Flooded Level', 'The Crystal Seam', 'The Deep Workings', 'The Lode Heart'], array['The Shift Boss', 'The Gallery Stalker', 'The Hoist Breaker', 'The Seam Mother', 'The Deep Foreman', 'The Tunnel King'], array['Tunnel', 'Dust-Blind', 'Sump', 'Ore-Scaled', 'Deep-Bred', 'Lode-Mad'], 'dg_relic_greeds_end_mine', 'Tunnel King''s Torc', 'necklace', 'epic', '{"str":3,"vit":2}'::jsonb),
  ('sundered_seam', 'The Sundered Seam', 'mine', 'cl_brack_cliffs', 'The miners dug until something answered. The lamps are still hanging where they dropped them.', array['The Adit', 'The Upper Galleries', 'The Flooded Level', 'The Crystal Seam', 'The Deep Workings', 'The Lode Heart'], array['The Shift Boss', 'The Gallery Stalker', 'The Hoist Breaker', 'The Seam Mother', 'The Deep Foreman', 'The Weight of the Mountain'], array['Tunnel', 'Dust-Blind', 'Sump', 'Ore-Scaled', 'Deep-Bred', 'Lode-Mad'], 'dg_relic_sundered_seam', 'Mountainweight Band', 'ring', 'epic', '{"vit":2,"resolve":2,"spirit":1}'::jsonb),
  ('kelp_cathedral', 'The Kelp Cathedral', 'sunken', 'cl_gravecove', 'Half of it belongs to the tide. The other half belongs to what the tide brought in.', array['The Tide Door', 'The Wet Stair', 'The Brine Gallery', 'The Kelp Nave', 'The Black Pools', 'The Fathom Chamber'], array['The Tide Warden', 'The Stair Eel', 'The Wreck Hoarder', 'The Kelp Shepherd', 'The Pool Dweller', 'The Pearl Eater'], array['Tide', 'Brine-Soaked', 'Barnacled', 'Kelp-Hung', 'Blackwater', 'Fathom'], 'dg_relic_kelp_cathedral', 'The Uneaten Pearl', 'necklace', 'epic', '{"intellect":3,"spirit":2}'::jsonb),
  ('vaults_of_the_last_vigil', 'Vaults of the Last Vigil', 'crypt', 'cl_cairnvia', 'Stairs worn hollow by mourners, then by nobody. The dead here were buried deep for a reason.', array['The Lych Gate', 'The Upper Vaults', 'The Ossuary', 'The Drowned Crypt', 'The Kings'' Row', 'The Sealed Tomb'], array['The Lych Warden', 'The Vault Keeper', 'The Candle Mother', 'The Drowned Abbot', 'The Crownless King', 'The Gravewright'], array['Gravebound', 'Mouldering', 'Bone-Pale', 'Shrouded', 'Crypt-Fed', 'Deathless'], 'dg_relic_vaults_of_the_last_vigil', 'Gravewright''s Thimble', 'artifact', 'epic', '{"intellect":3,"spirit":2}'::jsonb),
  ('korrins_folly', 'Korrin''s Folly', 'mine', 'cl_gravecrag', 'The miners dug until something answered. The lamps are still hanging where they dropped them.', array['The Adit', 'The Upper Galleries', 'The Flooded Level', 'The Crystal Seam', 'The Deep Workings', 'The Lode Heart'], array['The Shift Boss', 'The Gallery Stalker', 'The Hoist Breaker', 'The Seam Mother', 'The Deep Foreman', 'Gallows Pick Yorn'], array['Tunnel', 'Dust-Blind', 'Sump', 'Ore-Scaled', 'Deep-Bred', 'Lode-Mad'], 'dg_relic_korrins_folly', 'Yorn''s Tally Stone', 'artifact', 'epic', '{"intellect":3,"spirit":2}'::jsonb),
  ('crawling_dark', 'The Crawling Dark', 'warren', 'cl_pale_standing_stones', 'Nobody built this. It was chewed, clawed and grown, and it is still getting bigger.', array['The Mouth', 'The Upper Runs', 'The Larder', 'The Hatchery', 'The Root Vault', 'The Brood Heart'], array['The Mouth Guard', 'The Run Stalker', 'The Spore Tender', 'The Hatch Mother', 'The Root Coil', 'The Larder Lord'], array['Burrow', 'Root-Fed', 'Larder', 'Brood', 'Pale', 'Heart-Brood'], 'dg_relic_crawling_dark', 'Larder Lord''s Hook', 'artifact', 'epic', '{"intellect":3,"spirit":2}'::jsonb),
  ('emberwrights_descent', 'Emberwright''s Descent', 'forge', 'cl_scorchcamp', 'Somebody lit these fires on purpose, a long time ago. Nobody has been able to put them out.', array['The Ash Door', 'The Slag Halls', 'The Bellows Room', 'The Magma Walk', 'The Crucible', 'The Heart Furnace'], array['The Ash Doorman', 'The Slag Brute', 'The Master Caster', 'The Magma Walker', 'The Crucible Tender', 'Mistress of Bellows'], array['Cinder', 'Slag', 'Soot-Blind', 'Magma', 'Crucible', 'Furnace-Born'], 'dg_relic_emberwrights_descent', 'Bellows Mistress'' Ring', 'ring', 'epic', '{"str":3,"vit":2}'::jsonb),
  ('wardens_deep', 'Wardens'' Deep', 'ruin', 'cl_sear_singing_flats', 'Vael built downward as proudly as it built up. The Empire is gone. Its cellars did not notice.', array['The Broken Gate', 'The Colonnade', 'The Archive', 'The Cistern', 'The Oath Chamber', 'The Sealed Vault'], array['The Gate Sentinel', 'The Colonnade Watcher', 'The Brass Proctor', 'The Cistern Lurker', 'The Oathkeeper', 'The Vault That Thinks'], array['Vault', 'Dust-Wrapped', 'Brass-Bound', 'Cistern', 'Imperial', 'Sealed'], 'dg_relic_wardens_deep', 'Thinking Vault Key', 'artifact', 'epic', '{"str":3,"vit":2}'::jsonb),
  ('hall_of_tally', 'The Hall of Tally', 'ruin', 'cl_brasspeak', 'Vael built downward as proudly as it built up. The Empire is gone. Its cellars did not notice.', array['The Broken Gate', 'The Colonnade', 'The Archive', 'The Cistern', 'The Oath Chamber', 'The Sealed Vault'], array['The Gate Sentinel', 'The Colonnade Watcher', 'The Brass Proctor', 'The Cistern Lurker', 'The Oathkeeper', 'Warden-Engine Seven'], array['Vault', 'Dust-Wrapped', 'Brass-Bound', 'Cistern', 'Imperial', 'Sealed'], 'dg_relic_hall_of_tally', 'Warden-Engine Cog', 'artifact', 'epic', '{"intellect":3,"spirit":2}'::jsonb),
  ('thornroot_warren', 'Thornroot Warren', 'warren', 'cl_cinderdeep', 'Nobody built this. It was chewed, clawed and grown, and it is still getting bigger.', array['The Mouth', 'The Upper Runs', 'The Larder', 'The Hatchery', 'The Root Vault', 'The Brood Heart'], array['The Mouth Guard', 'The Run Stalker', 'The Spore Tender', 'The Hatch Mother', 'The Root Coil', 'The Crawling Queen'], array['Burrow', 'Root-Fed', 'Larder', 'Brood', 'Pale', 'Heart-Brood'], 'dg_relic_thornroot_warren', 'Crawling Queen''s Jelly Stone', 'artifact', 'epic', '{"intellect":3,"spirit":2}'::jsonb),
  ('lost_mint', 'The Lost Mint', 'ruin', 'cl_glass_salt_pans', 'Vael built downward as proudly as it built up. The Empire is gone. Its cellars did not notice.', array['The Broken Gate', 'The Colonnade', 'The Archive', 'The Brass Halls', 'The Cistern', 'The Oath Chamber', 'The Sealed Vault'], array['The Gate Sentinel', 'The Colonnade Watcher', 'The Archivist', 'The Brass Proctor', 'The Cistern Lurker', 'The Oathkeeper', 'The Coiner'], array['Vault', 'Dust-Wrapped', 'Brass-Bound', 'Oathsworn', 'Cistern', 'Imperial', 'Sealed'], 'dg_relic_lost_mint', 'First Strike Coin', 'artifact', 'epic', '{"vit":2,"resolve":2,"spirit":1}'::jsonb),
  ('silent_hoist', 'The Silent Hoist', 'mine', 'cl_mirage_singing_flats', 'The miners dug until something answered. The lamps are still hanging where they dropped them.', array['The Adit', 'The Upper Galleries', 'The Flooded Level', 'The Great Hoist', 'The Crystal Seam', 'The Deep Workings', 'The Lode Heart'], array['The Shift Boss', 'The Gallery Stalker', 'The Sump Horror', 'The Hoist Breaker', 'The Seam Mother', 'The Deep Foreman', 'The Glimmer Maw'], array['Tunnel', 'Dust-Blind', 'Sump', 'Lampless', 'Ore-Scaled', 'Deep-Bred', 'Lode-Mad'], 'dg_relic_silent_hoist', 'Glimmer Maw Shard', 'artifact', 'epic', '{"intellect":3,"spirit":2}'::jsonb),
  ('proctors_descent', 'Proctor''s Descent', 'ruin', 'cl_sear_thunder_mesas', 'Vael built downward as proudly as it built up. The Empire is gone. Its cellars did not notice.', array['The Broken Gate', 'The Colonnade', 'The Archive', 'The Brass Halls', 'The Cistern', 'The Oath Chamber', 'The Sealed Vault'], array['The Gate Sentinel', 'The Colonnade Watcher', 'The Archivist', 'The Brass Proctor', 'The Cistern Lurker', 'The Oathkeeper', 'Quaestor Imhal'], array['Vault', 'Dust-Wrapped', 'Brass-Bound', 'Oathsworn', 'Cistern', 'Imperial', 'Sealed'], 'dg_relic_proctors_descent', 'Quaestor''s Chain', 'necklace', 'epic', '{"str":3,"vit":2}'::jsonb),
  ('mycelial_stair', 'The Mycelial Stair', 'warren', 'cl_khar_dark_halls', 'Nobody built this. It was chewed, clawed and grown, and it is still getting bigger.', array['The Mouth', 'The Upper Runs', 'The Larder', 'The Spore Galleries', 'The Hatchery', 'The Root Vault', 'The Brood Heart'], array['The Mouth Guard', 'The Run Stalker', 'The Larder Keeper', 'The Spore Tender', 'The Hatch Mother', 'The Root Coil', 'Grandfather Mycel'], array['Burrow', 'Root-Fed', 'Larder', 'Spore-Ridden', 'Brood', 'Pale', 'Heart-Brood'], 'dg_relic_mycelial_stair', 'Mycel Thread Band', 'ring', 'epic', '{"vit":2,"resolve":2,"spirit":1}'::jsonb),
  ('oathbound_cellars', 'The Oathbound Cellars', 'ruin', 'cl_cinderpeak', 'Vael built downward as proudly as it built up. The Empire is gone. Its cellars did not notice.', array['The Broken Gate', 'The Colonnade', 'The Archive', 'The Brass Halls', 'The Cistern', 'The Oath Chamber', 'The Sealed Vault'], array['The Gate Sentinel', 'The Colonnade Watcher', 'The Archivist', 'The Brass Proctor', 'The Cistern Lurker', 'The Oathkeeper', 'The Oath Unbroken'], array['Vault', 'Dust-Wrapped', 'Brass-Bound', 'Oathsworn', 'Cistern', 'Imperial', 'Sealed'], 'dg_relic_oathbound_cellars', 'Band of the Unbroken Oath', 'ring', 'legendary', '{"dex":3,"agi":2}'::jsonb),
  ('chittering_pits', 'The Chittering Pits', 'warren', 'cl_thornmould', 'Nobody built this. It was chewed, clawed and grown, and it is still getting bigger.', array['The Mouth', 'The Upper Runs', 'The Larder', 'The Spore Galleries', 'The Hatchery', 'The Root Vault', 'The Brood Heart'], array['The Mouth Guard', 'The Run Stalker', 'The Larder Keeper', 'The Spore Tender', 'The Hatch Mother', 'The Root Coil', 'The Chitter Choir'], array['Burrow', 'Root-Fed', 'Larder', 'Spore-Ridden', 'Brood', 'Pale', 'Heart-Brood'], 'dg_relic_chittering_pits', 'Choir Husk Charm', 'necklace', 'legendary', '{"str":3,"vit":2}'::jsonb),
  ('mourners_descent', 'The Mourners'' Descent', 'crypt', 'cl_bleakgore', 'Stairs worn hollow by mourners, then by nobody. The dead here were buried deep for a reason.', array['The Lych Gate', 'The Upper Vaults', 'The Ossuary', 'The Hall of Candles', 'The Drowned Crypt', 'The Kings'' Row', 'The Sealed Tomb'], array['The Lych Warden', 'The Vault Keeper', 'The Bone Warden', 'The Candle Mother', 'The Drowned Abbot', 'The Crownless King', 'Lord Edrec the Twice-Buried'], array['Gravebound', 'Mouldering', 'Bone-Pale', 'Tallow-Eyed', 'Shrouded', 'Crypt-Fed', 'Deathless'], 'dg_relic_mourners_descent', 'Twice-Buried Seal', 'artifact', 'legendary', '{"intellect":3,"spirit":2}'::jsonb),
  ('greywick_ossuary', 'Greywick Ossuary', 'crypt', 'cl_elder_thorn_sea', 'Stairs worn hollow by mourners, then by nobody. The dead here were buried deep for a reason.', array['The Lych Gate', 'The Upper Vaults', 'The Ossuary', 'The Hall of Candles', 'The Drowned Crypt', 'The Kings'' Row', 'The Sealed Tomb'], array['The Lych Warden', 'The Vault Keeper', 'The Bone Warden', 'The Candle Mother', 'The Drowned Abbot', 'The Crownless King', 'The Vigil That Never Ended'], array['Gravebound', 'Mouldering', 'Bone-Pale', 'Tallow-Eyed', 'Shrouded', 'Crypt-Fed', 'Deathless'], 'dg_relic_greywick_ossuary', 'Lamp of the Last Vigil', 'artifact', 'legendary', '{"dex":3,"agi":2}'::jsonb),
  ('burrowdeep', 'Burrowdeep', 'warren', 'cl_rimetangle', 'Nobody built this. It was chewed, clawed and grown, and it is still getting bigger.', array['The Mouth', 'The Upper Runs', 'The Larder', 'The Spore Galleries', 'The Hatchery', 'The Root Vault', 'The Brood Heart'], array['The Mouth Guard', 'The Run Stalker', 'The Larder Keeper', 'The Spore Tender', 'The Hatch Mother', 'The Root Coil', 'The First of the Litter'], array['Burrow', 'Root-Fed', 'Larder', 'Spore-Ridden', 'Brood', 'Pale', 'Heart-Brood'], 'dg_relic_burrowdeep', 'First Litter Tooth', 'artifact', 'legendary', '{"vit":2,"resolve":2,"spirit":1}'::jsonb),
  ('unsung_tombs', 'The Unsung Tombs', 'crypt', 'cl_first_grey_halls', 'Stairs worn hollow by mourners, then by nobody. The dead here were buried deep for a reason.', array['The Lych Gate', 'The Upper Vaults', 'The Ossuary', 'The Hall of Candles', 'The Drowned Crypt', 'The Kings'' Row', 'The Sealed Tomb'], array['The Lych Warden', 'The Vault Keeper', 'The Bone Warden', 'The Candle Mother', 'The Drowned Abbot', 'The Crownless King', 'Mother Tallow'], array['Gravebound', 'Mouldering', 'Bone-Pale', 'Tallow-Eyed', 'Shrouded', 'Crypt-Fed', 'Deathless'], 'dg_relic_unsung_tombs', 'Tallow Saint''s Token', 'artifact', 'legendary', '{"vit":2,"resolve":2,"spirit":1}'::jsonb),
  ('barrow_of_cold_hands', 'Barrow of Cold Hands', 'crypt', 'cl_hollow_grey_halls', 'Stairs worn hollow by mourners, then by nobody. The dead here were buried deep for a reason.', array['The Lych Gate', 'The Upper Vaults', 'The Ossuary', 'The Hall of Candles', 'The Drowned Crypt', 'The Kings'' Row', 'The Sealed Tomb'], array['The Lych Warden', 'The Vault Keeper', 'The Bone Warden', 'The Candle Mother', 'The Drowned Abbot', 'The Crownless King', 'The Last Pallbearer'], array['Gravebound', 'Mouldering', 'Bone-Pale', 'Tallow-Eyed', 'Shrouded', 'Crypt-Fed', 'Deathless'], 'dg_relic_barrow_of_cold_hands', 'Pallbearer''s Knot', 'necklace', 'legendary', '{"str":3,"vit":2}'::jsonb),
  ('underpick_warrens', 'Underpick Warrens', 'mine', 'cl_motherpulse', 'The miners dug until something answered. The lamps are still hanging where they dropped them.', array['The Adit', 'The Upper Galleries', 'The Flooded Level', 'The Great Hoist', 'The Crystal Seam', 'The Deep Workings', 'The Lode Heart'], array['The Shift Boss', 'The Gallery Stalker', 'The Sump Horror', 'The Hoist Breaker', 'The Seam Mother', 'The Deep Foreman', 'The Last Shift'], array['Tunnel', 'Dust-Blind', 'Sump', 'Lampless', 'Ore-Scaled', 'Deep-Bred', 'Lode-Mad'], 'dg_relic_underpick_warrens', 'Last Shift Lamp', 'artifact', 'legendary', '{"intellect":3,"spirit":2}'::jsonb),
  ('glimmer_pits', 'The Glimmer Pits', 'mine', 'cl_elder_first_wilds', 'The miners dug until something answered. The lamps are still hanging where they dropped them.', array['The Adit', 'The Upper Galleries', 'The Flooded Level', 'The Great Hoist', 'The Crystal Seam', 'The Deep Workings', 'The Lode Heart'], array['The Shift Boss', 'The Gallery Stalker', 'The Sump Horror', 'The Hoist Breaker', 'The Seam Mother', 'The Deep Foreman', 'Mother of Seams'], array['Tunnel', 'Dust-Blind', 'Sump', 'Lampless', 'Ore-Scaled', 'Deep-Bred', 'Lode-Mad'], 'dg_relic_glimmer_pits', 'Seam Mother''s Geode', 'artifact', 'legendary', '{"str":3,"vit":2}'::jsonb);
-- @@data end

-- ---------------------------------------------------------------------------------------------------------------
-- Build them
-- ---------------------------------------------------------------------------------------------------------------
do $$
declare
  d record; ent public.zones; r public.regions; n int; nf int; lvl int; mlvl int; zid text; prev text; fname text;
  t public.monsters; used text[]; i int; hp_m numeric; atk_m numeric; last boolean; ord int := 0; it public.item_templates;
begin
  for d in select * from tv_dungeons td where not exists (select 1 from public.dungeons x where x.id = td.id) order by td.id loop
    select * into r from public.regions where id = d.region;
    continue when r.id is null;
    -- The entrance opens from the land's first hunting place.
    select z.* into ent from public.zones z
     where z.region = r.id and not z.city and z.gather is null and z.settlement is null and z.dungeon is null
       and exists (select 1 from public.monsters m where m.zone_id = z.id and m.kind = 'normal')
     order by z.min_level, z.sort, z.id limit 1;
    continue when ent.id is null;
    nf := cardinality(d.floor_names);
    ord := ord + 1;
    insert into public.dungeons (id, name, kind, region, entry, min_level, floors, description, floor_names, sort)
    values (d.id, d.name, d.kind, r.id, ent.id, greatest(r.min_level, ent.min_level), nf, d.blurb, d.floor_names, ord);
    used := '{}'; prev := ent.id;
    for n in 1 .. nf loop
      last := n = nf;
      lvl := greatest(r.min_level, ent.min_level) + 2 * (n - 1);   -- what the floor asks of a hero
      mlvl := least(lvl, 72);                                      -- monsters stop at 72; past that only their strength grows
      zid := 'dg_' || d.id || '_' || n;
      fname := d.floor_names[n];
      insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, dungeon, floor)
      values (zid, d.name || ': ' || fname,
              case when n = 1 then d.blurb else format('Floor %s of %s. %s', n, nf, d.blurb) end,
              least(lvl, 70), ent.hunt_seconds, 20000 + ord * 10 + n, false, r.id, d.id, n)
      on conflict (id) do nothing;
      insert into public.zone_paths (a, b, seconds) values (prev, zid, case when n = 1 then 60 else 45 end)
      on conflict do nothing;

      -- Three ordinary monsters: the nearest in level that live outside, of this land's kind of country first.
      for i in 1 .. 3 loop
        select m.* into t from public.monsters m
          join public.zones z on z.id = m.zone_id join public.regions mr on mr.id = z.region
         where m.kind = 'normal' and z.dungeon is null and m.name not like 'The %' and m.id <> all (used)
           and not exists (select 1 from public.monsters u where u.id = any (used) and u.name = m.name)
         order by (abs(m.level - mlvl) > 1), (mr.terrain = r.terrain) desc, abs(m.level - mlvl), md5(m.id || d.id)
         limit 1;
        used := used || t.id::text;
        hp_m := 1.06 ^ (lvl - t.level) * (1 + 0.08 * n);
        atk_m := 1.045 ^ (lvl - t.level) * (1 + 0.04 * n);
        insert into public.monsters
        select (jsonb_populate_record(t, jsonb_build_object('id', zid || '_' || i, 'zone_id', zid, 'level', mlvl,
                  'name', d.pre[n] || ' ' || t.name,
                  'hp', least(2000000000, round(t.hp * hp_m)), 'atk', least(2000000000, round(t.atk * atk_m))))).*
        on conflict (id) do nothing;
        -- What its cousin's home drops, a little more often.
        insert into public.zone_loot (zone_id, item_id, chance)
        select zid, zl.item_id, least(0.2, zl.chance * 1.25) from public.zone_loot zl
         where zl.zone_id = t.zone_id and zl.item_id not like 'loc\_%'
        on conflict do nothing;
      end loop;
      -- Better than the floor's level deserves: a few pieces from places up to four levels on.
      insert into public.zone_loot (zone_id, item_id, chance)
      select zid, x.item_id, 0.01 from (
        select distinct zl.item_id from public.zone_loot zl
          join public.zones z on z.id = zl.zone_id join public.item_templates i2 on i2.id = zl.item_id
         where z.dungeon is null and z.min_level between least(lvl, 66) + 1 and least(lvl, 66) + 4
           and zl.item_id not like 'loc\_%' and i2.slot <> 'tome') x
       order by md5(x.item_id || zid) limit 3
      on conflict do nothing;

      -- The guardian: the nearest boss in level, by another name.
      select m.* into t from public.monsters m join public.zones z on z.id = m.zone_id
       where m.kind = 'boss' and z.dungeon is null and m.id <> all (used)
         and exists (select 1 from public.monster_loot ml where ml.monster_id = m.id and ml.chance is null)
       order by abs(m.level - mlvl), md5(m.id || d.id) limit 1;
      used := used || t.id::text;
      hp_m := 1.06 ^ (lvl - t.level) * (1 + 0.08 * n) * (case when last then 1.2 else 1 end);
      atk_m := 1.045 ^ (lvl - t.level) * (1 + 0.04 * n);
      insert into public.monsters
      select (jsonb_populate_record(t, jsonb_build_object('id', zid || '_g', 'zone_id', zid, 'level', mlvl,
                'name', d.guards[n], 'pack', null, 'pack_max', 0, 'pack_chance', 0,
                'flavor', case when last then format('Whatever %s was dug for, this is what sits at the bottom of it.', d.name)
                               else format('Nothing goes below %s without its leave.', fname) end,
                'hp', least(2000000000, round(t.hp * hp_m)), 'atk', least(2000000000, round(t.atk * atk_m))))).*
      on conflict (id) do nothing;
      insert into public.monster_loot (monster_id, item_id, chance)
      select zid || '_g', ml.item_id, null from public.monster_loot ml where ml.monster_id = t.id and ml.chance is null
      on conflict do nothing;
      prev := zid;
    end loop;

    -- The relic at the bottom: a named piece with the same stat curve as every other named drop (v0.18.3).
    lvl := least(70, greatest(r.min_level, ent.min_level) + 2 * (nf - 1));
    it := jsonb_populate_record(null::public.item_templates,
      jsonb_build_object('id', d.relic, 'name', d.relic_name, 'slot', d.relic_slot, 'rarity', d.relic_rarity, 'min_level', lvl,
        'flavor', format('Taken from the last floor of %s. It drops nowhere else.', d.name),
        'atk', 0, 'def', 0, 'str', 0, 'dex', 0, 'agi', 0, 'intellect', 0, 'spirit', 0, 'vit', 0, 'resolve', 0, 'value', 1,
        'speed', 0, 'capacity', 0, 'belt_uses', 0, 'belt_carry', 0, 'mount_speed', 0, 'req_str', 0, 'req_agi', 0, 'req_int', 0,
        'req_dex', 0, 'spell_power', 0, 'ammo', 0, 'prof_level', 0, 'spikes', 0, 'res_capacity', 0, 'mods', '{}'::jsonb)
      || (select coalesce(jsonb_object_agg(key, value::int), '{}'::jsonb) from jsonb_each_text(d.relic_seed)));
    insert into public.item_templates select it.* on conflict (id) do nothing;
    perform public.named_item_fit(d.relic);
    update public.dungeons set relic = d.relic where id = d.id;
    insert into public.monster_loot (monster_id, item_id, chance) values ('dg_' || d.id || '_' || nf || '_g', d.relic, null)
    on conflict do nothing;
  end loop;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- The way down
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.travel(text)'::regprocedure,
  $a$  ends := now() + make_interval(secs => greatest(10, secs$a$,
  $b$  if not public.dungeon_way_open(c.id, z.id) then   /* v02210 dungeons */
    raise exception 'The stair down is barred. Beat % on the floor above first.', (select name from public.monsters where id = public.dungeon_gate(z.id))
      using detail = public.err_ev('e_dungeon_stair_barred', jsonb_build_array((select name from public.monsters where id = public.dungeon_gate(z.id))));
  end if;
  ends := now() + make_interval(secs => greatest(10, secs$b$);

select pg_temp.patch('public.plan_walk(text[])'::regprocedure,
  $a$    total := total + secs;$a$,
  $b$    if not public.dungeon_way_open(c.id, nxt) then   /* v02210 dungeons */
      raise exception 'The stair down is barred. Beat % on the floor above first.', (select name from public.monsters where id = public.dungeon_gate(nxt))
        using detail = public.err_ev('e_dungeon_stair_barred', jsonb_build_array((select name from public.monsters where id = public.dungeon_gate(nxt))));
    end if;
    total := total + secs;$b$);

-- A planned walk simply ends at a barred stair (it is checked again at every stop).
select pg_temp.patch('public.walk_next(uuid,timestamp with time zone)'::regprocedure,
  $a$<= 0 or secs is null
$a$,
  $b$<= 0 or secs is null or not public.dungeon_way_open(c.id, nxt)   /* v02210 dungeons */
$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- Rewards and defeat
-- ---------------------------------------------------------------------------------------------------------------
-- The first time a hero beats a floor's guardian: the stair opens, and there is a chest.
create or replace function public.dungeon_floor_cleared(cid uuid, p_monster text) returns void
language plpgsql security definer set search_path = public as $$
declare z public.zones; d public.dungeons; m public.monsters; c public.characters; g bigint; item text; inv_id bigint; inv public.inventory;
        t public.item_templates;
begin
  select * into m from public.monsters where id = p_monster;
  if m.id is null or m.kind <> 'boss' then return; end if;
  select * into z from public.zones where id = m.zone_id;
  if z.dungeon is null then return; end if;
  select * into d from public.dungeons where id = z.dungeon;
  select * into c from public.characters where id = cid;
  g := round(m.level * 60 * (1 + 0.5 * z.floor));
  update public.characters set gold = gold + g where id = cid;
  if z.floor >= d.floors then
    item := d.relic;
  else
    select zl.item_id into item from public.zone_loot zl join public.item_templates i on i.id = zl.item_id
     where zl.zone_id = z.id order by i.min_level desc, public.rarity_rank(i.rarity) desc, random() limit 1;
  end if;
  if item is not null and public.bag_used(cid) < public.bag_capacity(cid) then
    inv_id := public.roll_item(cid, item);
    select * into inv from public.inventory where id = inv_id;
    select * into t from public.item_templates where id = item;
  end if;
  if z.floor >= d.floors then
    if inv.id is not null then
      perform public.write_log(cid, 'loot', format('You have reached the bottom of %s. In the last chest: %s gold and %s.', d.name, g, public.inv_name(inv, t)));
    else
      perform public.write_log(cid, 'loot', format('You have reached the bottom of %s. In the last chest: %s gold. Your bag was too full for the rest.', d.name, g));
    end if;
    perform public.system_chat(format('%s reached the bottom of %s and beat %s!', c.name, d.name, m.name));
  elsif inv.id is not null then
    perform public.write_log(cid, 'loot', format('%s falls, and the stair down to floor %s of %s stands open. In its chest: %s gold and %s.', m.name, z.floor + 1, d.name, g, public.inv_name(inv, t)));
  else
    perform public.write_log(cid, 'loot', format('%s falls, and the stair down to floor %s of %s stands open. In its chest: %s gold. Your bag was too full for the rest.', m.name, z.floor + 1, d.name, g));
  end if;
end $$;

-- A hero beaten in a dungeon wakes at its entrance, and any Auto-Battle down there is over.
create or replace function public.dungeon_carried_out(cid uuid, p_monster text) returns void
language plpgsql security definer set search_path = public as $$
declare d public.dungeons;
begin
  select dg.* into d from public.monsters m join public.zones z on z.id = m.zone_id join public.dungeons dg on dg.id = z.dungeon
   where m.id = p_monster;
  if d.id is null then return; end if;
  update public.characters set location = d.entry, auto_monster = null, walk_route = '{}'
   where id = cid and location in (select id from public.zones where dungeon = d.id);
  if found then
    perform public.write_log(cid, 'loss', format('You are dragged back up the stairs and wake at the mouth of %s.', d.name));
  end if;
end $$;
revoke all on function public.dungeon_floor_cleared(uuid, text), public.dungeon_carried_out(uuid, text) from public, anon, authenticated;

select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
  $a$mult numeric := public.reward_mult(b.kind) * case$a$,
  $b$mult numeric := public.reward_mult(b.kind) * public.dungeon_mult(b.monster_id) /* v02210 dungeons */ * case$b$);
select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
  $a$                                   * (1 + public.hn(b, 'loot_pct')))$a$,
  $b$                                   * (1 + public.hn(b, 'loot_pct')) * public.dungeon_mult(b.monster_id))$b$);
select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
  $a$    perform public.set_hp(c.id, 0);
$a$,
  $b$    perform public.set_hp(c.id, 0);
    perform public.dungeon_carried_out(c.id, b.monster_id);   /* v02210 dungeons */
$b$);
select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
  $a$  returning * into rec;
$a$,
  $b$  returning * into rec;
  if b.status = 'won' and b.kind = 'boss' and rec.kills = 1 then   /* v02210 dungeons */
    perform public.dungeon_floor_cleared(c.id, b.monster_id);
  end if;
$b$);

notify pgrst, 'reload schema';
