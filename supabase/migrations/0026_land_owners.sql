-- v0.4.2: every land on the world map has an owner, and its own terrain.
--
-- Arsen decided (2026-12-08): rulers from the lore now, guilds contest lands later. For now the owners are rulers from the lore: the Hearthmoor Watch holds the Vale, and the other lands
-- are held by their great bosses. The columns are made so that later updates can hand a land to a guild
-- or a hero after a contest battle (owner_kind 'guild' / 'hero' with owner_ref, contestable = true),
-- without another schema change. Nothing can change an owner yet: there is no RPC for it.
--
-- terrain picks the background the client paints inside the land's borders.

alter table public.regions
  add column terrain       text not null default 'meadow'
    check (terrain in ('meadow', 'fen', 'highland', 'ash', 'wither', 'mountain', 'fog')),
  add column owner_kind    text not null default 'none'
    check (owner_kind in ('none', 'faction', 'monster', 'guild', 'hero')),
  add column owner_name    text,
  add column owner_ref     text,            -- monster id, later a guild id or character id
  add column owner_note    text,            -- one line of lore about how they hold it
  add column owner_color   text not null default '#c9a14a',
  add column owner_since   timestamptz,
  add column contestable   boolean not null default false;

update public.regions r set
  terrain = v.terrain, owner_kind = v.kind, owner_name = v.name, owner_ref = v.ref, owner_note = v.note,
  owner_color = v.color, owner_since = now()
from (values
  ('hearthmoor_vale', 'meadow', 'faction', 'The Hearthmoor Watch', null,
   'Captain Brannoc''s Watch keeps the walls, the roads to Mossy Hollow and the Mill, and not much further.', '#c9a14a'),
  ('lisle_fens', 'fen', 'monster', 'Morwen the Fen Hag', 'morwen',
   'Fenwick drowned and Morwen stayed. The reeds bend toward her hut, and so does the water.', '#5fa39a'),
  ('thornspire_heights', 'highland', 'monster', 'The Thornwarden', 'thornwarden',
   'Ser Aldous would not fall back with the other Wardens. He still holds Thornspire, for something that is no longer the valley.', '#7f9a4a'),
  ('ashen_marches', 'ash', 'monster', 'The Charred Khan', 'the_charred_khan',
   'His horde burned in the Burning. He rides the steppe anyway, and the barrow kings bow to him.', '#d0644f'),
  ('withered_reach', 'wither', 'monster', 'The Thornfather', 'the_thornfather',
   'The root under the Briar Throne. Every thorn in the valley grows from what he wants.', '#b07cd8'),
  ('southern_pass', 'mountain', 'none', null, null,
   'Thorns that point outward hold the pass. Whoever set them there has not shown themselves.', '#8a8174'),
  ('beyond_throne', 'fog', 'none', null, null,
   'Nobody knows who rules past the Throne, or whether anything does.', '#8a8174')
) as v(id, terrain, kind, name, ref, note, color)
where r.id = v.id;
