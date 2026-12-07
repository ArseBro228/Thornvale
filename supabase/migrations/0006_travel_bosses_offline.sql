-- v0.1.4: travel, hidden locations, more monsters, bosses, ambushes and
-- auto-combat that keeps going while you are away.
--
-- Travel: every hero is in one location. Locations are linked by paths that
-- take time to walk (60-180 s). You only see the places you have been and the
-- paths leading out of where you stand; everything else stays hidden until you
-- travel there. You fight the monsters of the location you are in.
--
-- Monsters now have a kind:
--   normal      pick them and fight them (auto-combat unlocks after 20 wins)
--   aggressive  rare; they cannot be picked, they ambush you. The weaker you are
--               compared to them, and the more wounded, the more likely.
--               Ambushes can happen when you arrive somewhere, after you win a
--               fight, and before each auto fight. They strike first.
--   boss        one per some locations; manual only, 30 min cooldown after a
--               win, every 3rd turn a telegraphed crushing blow (Guard!), and a
--               guaranteed item from the boss's own loot.
--
-- Offline auto-combat: the server replays every auto fight that was due since
-- the last time the hero was seen (up to 12 hours back) whenever the game asks
-- for the hero's state (sync()). Resting between fights uses real HP regen.
-- A defeat stops auto-combat unless the monster's style says keep going.

-- ---------------------------------------------------------------------------
-- Schema
-- ---------------------------------------------------------------------------

alter table public.monsters
  add column kind        text not null default 'normal' check (kind in ('normal', 'aggressive', 'boss')),
  add column heavy_every int,
  add column flavor      text;

create table public.zone_paths (
  a        text not null references public.zones(id),
  b        text not null references public.zones(id),
  seconds  int  not null,
  primary key (a, b)
);

create table public.monster_loot (
  monster_id text not null references public.monsters(id),
  item_id    text not null references public.item_templates(id),
  primary key (monster_id, item_id)
);

alter table public.zone_paths   enable row level security;
alter table public.monster_loot enable row level security;
create policy "content is public" on public.zone_paths   for select using (true);
create policy "content is public" on public.monster_loot for select using (true);
grant select on public.zone_paths, public.monster_loot to anon, authenticated;

alter table public.characters
  add column location          text not null default 'mossy_hollow' references public.zones(id),
  add column discovered        text[] not null default '{mossy_hollow}',
  add column action_started_at timestamptz;
alter table public.characters drop constraint characters_action_check;
alter table public.characters add constraint characters_action_check check (action in ('hunt', 'fight', 'travel'));

alter table public.monster_records add column last_win_at timestamptz;

alter table public.battles
  add column kind           text not null default 'normal',
  add column ambush         boolean not null default false,
  add column monster_heavy  int;

-- ---------------------------------------------------------------------------
-- Content (all numbers are first guesses)
-- ---------------------------------------------------------------------------

insert into public.zones (id, name, description, min_level, hunt_seconds, sort) values
('whisperwood', 'Whisperwood', 'Birches that talk when the wind is still. Most of what they say is a warning.', 3, 12, 2),
('sunken_quarry', 'The Sunken Quarry', 'A flooded pit where the old masons dug too deep and woke the stone.', 7, 18, 4),
('drowned_chapel', 'The Drowned Chapel', 'Bells still ring under the water at midnight. Nobody is left to pull them.', 11, 22, 6),
('heart_of_briars', 'Heart of the Briars', 'The thorns are older than the valley here, and they are hungry.', 16, 28, 8);

update public.zones z set sort = v.s from (values ('mossy_hollow', 1), ('old_mill_road', 3), ('weeping_fen', 5), ('thornspire', 7)) as v(id, s) where z.id = v.id;

insert into public.zone_paths (a, b, seconds) values
('mossy_hollow', 'whisperwood', 60),
('mossy_hollow', 'old_mill_road', 90),
('whisperwood', 'old_mill_road', 60),
('old_mill_road', 'sunken_quarry', 90),
('old_mill_road', 'weeping_fen', 120),
('sunken_quarry', 'weeping_fen', 90),
('weeping_fen', 'drowned_chapel', 120),
('weeping_fen', 'thornspire', 150),
('drowned_chapel', 'thornspire', 120),
('thornspire', 'heart_of_briars', 180);

insert into public.monsters (id, zone_id, name, level, hp, atk, kind, heavy_every, flavor) values
('moss_beetle', 'mossy_hollow', 'Moss Beetle', 1, 35, 4, 'normal', null, 'Slow, armored and very sure of itself.'),
('thornling', 'mossy_hollow', 'Thornling', 2, 35, 10, 'normal', null, 'A sprout that learned to bite.'),
('briarback_boar', 'mossy_hollow', 'Briarback Boar', 4, 100, 19, 'aggressive', null, 'Thorns grow through its hide. It charges anything weaker than itself.'),
('mother_bramble', 'mossy_hollow', 'Old Mother Bramble', 5, 340, 23, 'boss', 3, 'The first thorn to break the soil. She remembers every root.'),
('whispering_shade', 'whisperwood', 'Whispering Shade', 3, 45, 12, 'normal', null, null),
('birch_stag', 'whisperwood', 'Birch Stag', 4, 80, 14, 'normal', null, 'Its antlers are white bark and old blood.'),
('owlbear_cub', 'whisperwood', 'Owlbear Cub', 4, 75, 15, 'normal', null, 'Somewhere nearby is its mother.'),
('hollow_hunter', 'whisperwood', 'Hollow Hunter', 5, 75, 22, 'normal', null, null),
('mischief_sprite', 'whisperwood', 'Mischief Sprite', 5, 60, 23, 'normal', null, 'Small, fast and laughing at you.'),
('silent_lynx', 'whisperwood', 'Silent Lynx', 6, 160, 26, 'aggressive', null, 'You never hear it. You only see where it was.'),
('road_ghoul', 'old_mill_road', 'Road Ghoul', 6, 115, 20, 'normal', null, null),
('bandit_bruiser', 'old_mill_road', 'Bandit Bruiser', 7, 160, 24, 'normal', null, 'Paid by the punch.'),
('highwayman_captain', 'old_mill_road', 'Highwayman Captain', 8, 230, 34, 'aggressive', null, 'Your purse or your life. He prefers both.'),
('millers_ghast', 'old_mill_road', 'The Millers Ghast', 9, 715, 39, 'boss', 3, 'The mill still turns at night. Something inside is grinding bones.'),
('quarry_crawler', 'sunken_quarry', 'Quarry Crawler', 7, 130, 24, 'normal', null, null),
('stone_imp', 'sunken_quarry', 'Stone Imp', 8, 120, 34, 'normal', null, null),
('flooded_miner', 'sunken_quarry', 'Flooded Miner', 9, 195, 28, 'normal', null, 'He is still looking for the way up.'),
('gravel_serpent', 'sunken_quarry', 'Gravel Serpent', 9, 160, 34, 'normal', null, null),
('cave_troll', 'sunken_quarry', 'Cave Troll', 10, 270, 36, 'normal', null, 'Slow to anger. Slower to stop.'),
('rockfall_wyrm', 'sunken_quarry', 'Rockfall Wyrm', 11, 360, 45, 'aggressive', null, 'It moves through stone like a fish through water.'),
('quarry_colossus', 'sunken_quarry', 'Quarry Colossus', 12, 1090, 51, 'boss', 3, 'The masons carved a guardian. Then the guardian woke.'),
('leech_swarm', 'weeping_fen', 'Leech Swarm', 8, 120, 30, 'normal', null, null),
('reed_strangler', 'weeping_fen', 'Reed Strangler', 10, 210, 35, 'normal', null, null),
('mire_horror', 'weeping_fen', 'Mire Horror', 12, 410, 49, 'aggressive', null, 'The fen breathes, and this is what it breathes out.'),
('morwen', 'weeping_fen', 'Morwen the Fen Hag', 13, 1230, 55, 'boss', 3, 'She sells cures. You will not like the price.'),
('drowned_acolyte', 'drowned_chapel', 'Drowned Acolyte', 11, 240, 36, 'normal', null, null),
('bell_wraith', 'drowned_chapel', 'Bell Wraith', 12, 230, 47, 'normal', null, 'Every time it moves, a bell tolls under the water.'),
('chapel_gargoyle', 'drowned_chapel', 'Chapel Gargoyle', 13, 400, 38, 'normal', null, null),
('tide_priest', 'drowned_chapel', 'Tide Priest', 13, 295, 46, 'normal', null, null),
('sunken_templar', 'drowned_chapel', 'Sunken Templar', 14, 415, 47, 'normal', null, 'His oath outlived him.'),
('tolling_shadow', 'drowned_chapel', 'The Tolling Shadow', 15, 580, 60, 'aggressive', null, 'When the bells ring at noon, run.'),
('thorn_knight', 'thornspire', 'Thorn Knight', 15, 445, 48, 'normal', null, null),
('briar_witch', 'thornspire', 'Briar Witch', 15, 330, 58, 'normal', null, null),
('spireborn_ravager', 'thornspire', 'Spireborn Ravager', 17, 710, 68, 'aggressive', null, 'Bred in the spire for one purpose.'),
('thornwarden', 'thornspire', 'The Thornwarden', 18, 2075, 74, 'boss', 3, 'Once the valleys greatest Warden. The thorns took his oath and kept him.'),
('rootling_horde', 'heart_of_briars', 'Rootling Horde', 16, 385, 56, 'normal', null, null),
('elder_thornbeast', 'heart_of_briars', 'Elder Thornbeast', 17, 565, 54, 'normal', null, null),
('heartwood_treant', 'heart_of_briars', 'Heartwood Treant', 18, 700, 51, 'normal', null, 'It was a tree before the thorns. It is still angry about it.'),
('briar_seraph', 'heart_of_briars', 'Briar Seraph', 19, 510, 72, 'normal', null, null),
('thorn_wyrm', 'heart_of_briars', 'Thorn Wyrm', 20, 740, 69, 'normal', null, null),
('bloomstalker', 'heart_of_briars', 'Bloomstalker', 20, 925, 79, 'aggressive', null, 'It smells like spring. It is not spring.'),
('rootmother', 'heart_of_briars', 'The Rootmother', 21, 2685, 86, 'boss', 3, 'The heart of the thorns. Every briar in the valley grows from her.');

insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, str, agi, intellect, vit, value, speed, flavor) values
('birchbark_shield', 'Birchbark Shield', 'armor', 'uncommon', 3, 0, 4, 0, 0, 0, 1, 12, 0, null),
('whisperwood_bow', 'Whisperwood Bow', 'weapon', 'uncommon', 4, 8, 0, 0, 1, 0, 0, 16, 0.1, 'It hums before it is drawn.'),
('sprite_dust', 'Pouch of Sprite Dust', 'trinket', 'uncommon', 4, 0, 0, 0, 1, 2, 0, 14, 0, null),
('antler_charm', 'Stag Antler Charm', 'trinket', 'rare', 5, 0, 0, 2, 0, 0, 2, 35, 0, null),
('miners_pick', 'Miners Pick', 'weapon', 'uncommon', 7, 13, 0, 1, 0, 0, 0, 30, 0, null),
('granite_plate', 'Granite Plate', 'armor', 'uncommon', 8, 0, 10, 0, 0, 0, 2, 34, 0, 'Heavier than it looks, and it looks heavy.'),
('glowstone_ring', 'Glowstone Ring', 'trinket', 'rare', 9, 0, 0, 0, 2, 4, 0, 60, 0, null),
('serpent_fang', 'Serpent-fang Dagger', 'weapon', 'rare', 9, 15, 0, 0, 3, 0, 0, 65, 0.2, null),
('bell_mace', 'Chapel Bell Mace', 'weapon', 'rare', 12, 21, 0, 3, 0, 0, 0, 95, 0, 'Every hit rings.'),
('templar_hauberk', 'Templars Hauberk', 'armor', 'rare', 13, 0, 16, 1, 0, 0, 4, 100, 0, null),
('tide_rosary', 'Tide Rosary', 'trinket', 'rare', 12, 0, 0, 0, 0, 5, 2, 90, 0, null),
('wraithsilk_gloves', 'Wraithsilk Gloves', 'trinket', 'uncommon', 11, 0, 0, 0, 3, 0, 0, 55, 0.1, null),
('heartthorn_glaive', 'Heartthorn Glaive', 'weapon', 'epic', 17, 34, 0, 3, 3, 0, 0, 240, 0, null),
('seraph_mail', 'Seraph Mail', 'armor', 'epic', 18, 0, 24, 0, 0, 0, 6, 250, 0, null),
('bloom_of_ages', 'Bloom of Ages', 'trinket', 'epic', 18, 0, 0, 0, 2, 6, 4, 240, 0, 'It has never wilted.'),
('wyrmbone_longbow', 'Wyrmbone Longbow', 'weapon', 'epic', 19, 33, 0, 0, 6, 0, 0, 260, 0.2, null),
('bramble_shawl', 'Bramble Mothers Shawl', 'armor', 'rare', 4, 0, 6, 0, 0, 0, 3, 40, 0, 'Still warm, and still growing.'),
('hazel_staff', 'Twisted Hazel Staff', 'weapon', 'rare', 4, 10, 0, 0, 0, 3, 0, 40, 0, null),
('ghastly_millstone', 'Ghastly Millstone', 'trinket', 'rare', 8, 0, 2, 3, 0, 0, 3, 70, 0, null),
('pale_cleaver', 'Flour-pale Cleaver', 'weapon', 'rare', 8, 16, 0, 2, 0, 0, 0, 70, 0, null),
('colossus_knuckle', 'Colossus Knuckle', 'trinket', 'epic', 11, 3, 0, 4, 0, 0, 4, 120, 0, null),
('quarry_bulwark', 'Quarrystone Bulwark', 'armor', 'rare', 11, 0, 15, 0, 0, 0, 3, 100, 0, null),
('cauldron_charm', 'Morwens Cauldron Charm', 'trinket', 'epic', 12, 0, 0, 0, 2, 6, 0, 130, 0, 'It bubbles.'),
('hagthorn_wand', 'Hagthorn Wand', 'weapon', 'epic', 12, 22, 0, 0, 0, 5, 0, 140, 0, null),
('wardenbriar_plate', 'Wardenbriar Plate', 'armor', 'epic', 17, 0, 24, 2, 0, 0, 5, 260, 0, null),
('wardens_oath', 'Thornwardens Oath', 'weapon', 'epic', 17, 32, 0, 4, 0, 0, 0, 260, 0, 'A sword that remembers who it served.'),
('crown_of_roots', 'Crown of Roots', 'trinket', 'epic', 18, 0, 0, 4, 4, 4, 4, 300, 0, null),
('rootmother_heart', 'Rootmothers Heart', 'trinket', 'epic', 18, 0, 4, 0, 0, 0, 8, 300, 0, 'It still beats.');

insert into public.zone_loot (zone_id, item_id, chance) values
('whisperwood', 'birchbark_shield', 0.07),
('whisperwood', 'whisperwood_bow', 0.06),
('whisperwood', 'sprite_dust', 0.06),
('whisperwood', 'antler_charm', 0.03),
('sunken_quarry', 'miners_pick', 0.07),
('sunken_quarry', 'granite_plate', 0.06),
('sunken_quarry', 'glowstone_ring', 0.03),
('sunken_quarry', 'serpent_fang', 0.03),
('drowned_chapel', 'bell_mace', 0.04),
('drowned_chapel', 'templar_hauberk', 0.04),
('drowned_chapel', 'tide_rosary', 0.04),
('drowned_chapel', 'wraithsilk_gloves', 0.07),
('heart_of_briars', 'heartthorn_glaive', 0.02),
('heart_of_briars', 'seraph_mail', 0.02),
('heart_of_briars', 'bloom_of_ages', 0.02),
('heart_of_briars', 'wyrmbone_longbow', 0.02);

insert into public.monster_loot (monster_id, item_id) values
('mother_bramble', 'bramble_shawl'),
('mother_bramble', 'hazel_staff'),
('millers_ghast', 'ghastly_millstone'),
('millers_ghast', 'pale_cleaver'),
('quarry_colossus', 'colossus_knuckle'),
('quarry_colossus', 'quarry_bulwark'),
('morwen', 'cauldron_charm'),
('morwen', 'hagthorn_wand'),
('thornwarden', 'wardenbriar_plate'),
('thornwarden', 'wardens_oath'),
('rootmother', 'crown_of_roots'),
('rootmother', 'rootmother_heart');

-- Existing heroes: they know every old location their level allows and stand
-- where their auto-combat was running (or in Mossy Hollow).
update public.characters c set
  discovered = coalesce((select array_agg(z.id order by z.sort) from public.zones z
                          where z.id in ('mossy_hollow','old_mill_road','weeping_fen','thornspire')
                            and z.min_level <= c.level), '{mossy_hollow}'),
  location = coalesce((select m.zone_id from public.monsters m where m.id = c.auto_monster), 'mossy_hollow');
update public.characters c set discovered = c.discovered || c.location where not (c.location = any(c.discovered));
-- Auto-combat restarts on the new schedule.
update public.characters set action = null, action_zone = null, action_ends_at = null where action = 'hunt';


-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

-- HP at a given moment (regen: empty to full in 120 s).
create or replace function public.hp_at(cid uuid, t timestamptz) returns int
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; m int;
begin
  select * into c from public.characters where id = cid;
  select max_hp into m from public.char_stats(cid);
  return least(m, c.hp + greatest(0, floor(extract(epoch from t - c.hp_updated_at) * m / 120.0))::int);
end $$;

create or replace function public.reward_mult(k text) returns numeric
language sql immutable as $$ select case k when 'boss' then 6 when 'aggressive' then 2.5 else 1 end::numeric $$;

create or replace function public.boss_cooldown() returns interval
language sql immutable as $$ select interval '30 minutes' $$;

create or replace function public.offline_cap() returns interval
language sql immutable as $$ select interval '12 hours' $$;

-- Picks an aggressive monster that ambushes the hero, or null.
-- Base 4%; each level the monster is above you adds 35% of that, each level
-- below removes 35% (down to a fifth); being wounded raises it up to 2.5x.
-- Never above 35%. Heroes below level 3 are never ambushed.
create or replace function public.ambush_pick(cid uuid, z text, hp_frac numeric) returns text
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; m public.monsters; chance numeric;
begin
  select * into c from public.characters where id = cid;
  if c.level < 3 then return null; end if;  -- new heroes are left alone
  select * into m from public.monsters where zone_id = z and kind = 'aggressive' order by random() limit 1;
  if m.id is null then return null; end if;
  chance := 0.04 * greatest(0.2, 1 + (m.level - c.level) * 0.35)
                 * (1 + (1 - greatest(0, least(1, hp_frac))) * 1.5);
  if random() < least(0.35, chance) then return m.id; end if;
  return null;
end $$;

-- ---------------------------------------------------------------------------
-- Combat engine changes
-- ---------------------------------------------------------------------------

-- "The Bramble Wolf" but "Old Mother Bramble" / "The Thornwarden" as written.
create or replace function public.mthe(b public.battles) returns text
language sql immutable as $$
  select case when b.kind = 'boss' or b.monster_name like 'The %' then b.monster_name
              else 'The ' || b.monster_name end
$$;

-- One hit from the hero (unchanged apart from the monster's name).
create or replace function public.battle_hit(b public.battles, mult numeric, force_crit boolean, label text)
returns public.battles
language plpgsql security definer set search_path = public as $$
declare dmg int; crit boolean; heal int; txt text;
begin
  dmg := greatest(1, round(public.hn(b, 'atk') * mult * (0.85 + random() * 0.3)))::int;
  if b.hits = 0 and public.hn(b, 'first_strike') > 0 then
    dmg := round(dmg * (1 + public.hn(b, 'first_strike')))::int;
  end if;
  crit := force_crit or random() < public.hn(b, 'crit');
  if crit then
    dmg := round(dmg * (2 + public.hn(b, 'crit_dmg')))::int;
    b.crits := b.crits + 1;
  end if;
  b.hits := b.hits + 1;
  b.best_hit := greatest(b.best_hit, dmg);
  b.dmg_dealt := b.dmg_dealt + least(dmg, b.monster_hp);
  b.monster_hp := greatest(0, b.monster_hp - dmg);
  txt := format('%s for %s%s.', label, dmg, case when crit then ' (critical!)' else '' end);
  heal := least(b.hero_max_hp - b.hero_hp, floor(dmg * public.hn(b, 'lifesteal'))::int);
  if heal > 0 then
    b.hero_hp := b.hero_hp + heal;
    txt := txt || format(' You drain %s HP.', heal);
  end if;
  b.log := b.log || public.log_entry(b.turn, 'hero', txt);
  if b.monster_hp <= 0 then
    b.status := 'won';
    b.log := b.log || public.log_entry(b.turn, 'info', format('%s falls.', public.mthe(b)));
  end if;
  return b;
end $$;

create or replace function public.battle_begin_turn(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
begin
  b.turn := b.turn + 1;
  if b.turn > 40 then
    b.status := 'fled';
    b.log := b.log || public.log_entry(b.turn, 'info', format('%s loses interest and slinks away.', public.mthe(b)));
    return b;
  end if;
  b.guarding := false;
  b.skill_cd := greatest(0, b.skill_cd - 1);
  b.speed_meter := b.speed_meter + public.hn(b, 'speed');
  b.swings_left := greatest(1, floor(b.speed_meter)::int);
  b.speed_meter := greatest(0, b.speed_meter - b.swings_left);
  b.swings_total := b.swings_left;
  if b.monster_heavy is not null and b.turn % b.monster_heavy = 0 then
    b.log := b.log || public.log_entry(b.turn, 'monster',
      format('%s gathers itself for a crushing blow. Guard!', public.mthe(b)));
  end if;
  return b;
end $$;

-- The monster's attack (no companion, no new turn).
create or replace function public.battle_monster_strike(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare taken int; refl int; heavy boolean;
begin
  heavy := b.monster_heavy is not null and b.turn > 0 and b.turn % b.monster_heavy = 0;
  if b.stunned then
    b.stunned := false;
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s is stunned and cannot strike.', public.mthe(b)));
  elsif random() < public.hn(b, 'dodge') then
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s attacks. You dodge.', public.mthe(b)));
  else
    taken := greatest(1, round((b.monster_atk - public.hn(b, 'def') / 2.0) * (0.85 + random() * 0.3)))::int;
    if heavy then taken := taken * 2; end if;
    if b.guarding then taken := greatest(1, round(taken * 0.5))::int; end if;
    b.hero_hp := greatest(0, b.hero_hp - taken);
    b.dmg_taken := b.dmg_taken + taken;
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s %s you for %s%s.',
      public.mthe(b), case when heavy then 'crushes' else 'hits' end, taken,
      case when b.guarding then ' (blocked half)' else '' end));
    if b.hero_hp <= 0 then
      b.status := 'lost';
      b.log := b.log || public.log_entry(b.turn, 'info', 'You fall.');
      return b;
    end if;
    refl := round(taken * public.hn(b, 'thorns'))::int;
    if refl > 0 then
      b.dmg_dealt := b.dmg_dealt + least(refl, b.monster_hp);
      b.monster_hp := greatest(0, b.monster_hp - refl);
      b.log := b.log || public.log_entry(b.turn, 'pet', format('Your thorns tear it for %s.', refl));
      if b.monster_hp <= 0 then
        b.status := 'won';
        b.log := b.log || public.log_entry(b.turn, 'info', format('%s falls.', public.mthe(b)));
      end if;
    end if;
  end if;
  return b;
end $$;

create or replace function public.battle_monster_turn(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare dmg int;
begin
  if b.status <> 'active' then return b; end if;
  if public.hn(b, 'pet') > 0 then
    dmg := greatest(1, round(public.hn(b, 'atk') * public.hn(b, 'pet')))::int;
    b.dmg_dealt := b.dmg_dealt + least(dmg, b.monster_hp);
    b.monster_hp := greatest(0, b.monster_hp - dmg);
    b.log := b.log || public.log_entry(b.turn, 'pet', format('Your companion strikes for %s.', dmg));
    if b.monster_hp <= 0 then
      b.status := 'won';
      b.log := b.log || public.log_entry(b.turn, 'info', format('%s falls.', public.mthe(b)));
      return b;
    end if;
  end if;
  b := public.battle_monster_strike(b);
  if b.status <> 'active' then return b; end if;
  return public.battle_begin_turn(b);
end $$;

drop function public.battle_new(uuid, text, text);
create function public.battle_new(cid uuid, mid text, p_mode text, p_at timestamptz default now(),
                                  p_ambush boolean default false) returns public.battles
language plpgsql security definer set search_path = public as $$
declare c public.characters; m public.monsters; st record; pk record; snap jsonb; b public.battles;
begin
  select * into c from public.characters where id = cid;
  select * into m from public.monsters where id = mid;
  select * into st from public.char_stats(cid);
  select * into pk from public.perk_set(cid);
  snap := to_jsonb(st) || to_jsonb(pk) || jsonb_build_object('class', c.class, 'level', c.level);
  insert into public.battles (character_id, monster_id, monster_name, monster_level, monster_atk, mode, kind,
                              ambush, monster_heavy, hero_hp, hero_max_hp, monster_hp, monster_max_hp, hero, log,
                              started_at)
  values (cid, m.id, m.name, m.level, round(m.atk * (1 - pk.weaken), 2), p_mode, m.kind,
          p_ambush, m.heavy_every, public.hp_at(cid, p_at), st.max_hp, m.hp, m.hp, snap,
          jsonb_build_array(public.log_entry(case when p_ambush then 0 else 1 end, 'info',
            case when p_ambush then format('Ambush! %s%s (lv %s) leaps at you.', case when m.name like 'The %' then '' else 'A ' end, m.name, m.level)
                 when m.kind = 'boss' then format('%s (lv %s) rises before you.', m.name, m.level)
                 else format('%s%s (lv %s) blocks your path.', case when m.name like 'The %' then '' else 'A ' end, m.name, m.level) end)),
          p_at)
  returning * into b;
  if p_ambush then
    b := public.battle_monster_strike(b);
  end if;
  if b.status = 'active' then
    b := public.battle_begin_turn(b);
  end if;
  perform public.battle_save(b);
  if b.status <> 'active' then
    b := public.battle_conclude(b);  -- the ambusher's first strike was enough
  end if;
  return b;
end $$;

-- Rewards, penalties and records once a battle is over.
create or replace function public.battle_conclude(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare
  c public.characters; z public.zones; loot public.item_templates; levels int; rec public.monster_records;
  mult numeric := public.reward_mult(b.kind);
begin
  if b.ended_at is not null then return b; end if;  -- already concluded
  select * into c from public.characters where id = b.character_id;
  select z2.* into z from public.zones z2 join public.monsters m on m.zone_id = z2.id where m.id = b.monster_id;
  b.ended_at := now();
  update public.characters set action = null, action_zone = null, action_ends_at = null, action_started_at = null
   where id = c.id;

  if b.status = 'won' then
    b.xp := round((b.monster_level * 8 + 4) * mult * (1 + public.hn(b, 'xp_pct')));
    b.gold := round((b.monster_level * 2 + floor(random() * (b.monster_level * 2 + 3))) * mult
                    * (1 + public.hn(b, 'gold_pct')));
    perform public.set_hp(c.id, b.hero_hp);
    update public.characters set gold = gold + b.gold, kills = kills + 1 where id = c.id;
    if b.mode = 'manual' then
      perform public.write_log(c.id, 'win', format('You defeated %s%s (lv %s) in %s turns. +%s XP, +%s gold.',
        case when b.kind = 'boss' or b.monster_name like 'The %' then '' else 'a ' end, b.monster_name, b.monster_level, b.turn, b.xp, b.gold));
    end if;
    if b.kind = 'boss' then
      select t.* into loot from public.monster_loot ml join public.item_templates t on t.id = ml.item_id
       where ml.monster_id = b.monster_id order by random() limit 1;
    else
      select t.* into loot from public.zone_loot zl join public.item_templates t on t.id = zl.item_id
       where zl.zone_id = z.id
         and random() < least(0.9, zl.chance * (case when b.kind = 'aggressive' then 3 else 1 end)
                                   * (1 + public.hn(b, 'loot_pct')))
       order by random() limit 1;
    end if;
    if loot.id is not null then
      b.loot_item := loot.id;
      insert into public.inventory (character_id, item_id) values (c.id, loot.id);
      perform public.write_log(c.id, 'loot', format('Loot: %s (%s).', loot.name, loot.rarity));
      if loot.rarity in ('rare','epic') then
        perform public.system_chat(format('%s found %s (%s) in %s!', c.name, loot.name, loot.rarity, z.name));
      end if;
    end if;
    if b.kind = 'boss' then
      perform public.system_chat(format('%s defeated %s in %s!', c.name, b.monster_name, z.name));
    end if;
    levels := public.give_xp(c.id, b.xp);
    if levels > 0 and (c.level + levels) / 5 > c.level / 5 then
      perform public.system_chat(format('%s reached level %s!', c.name, (c.level + levels) / 5 * 5));
    end if;
  elsif b.status = 'lost' then
    b.gold := -(c.gold / 10);
    update public.characters set gold = gold + b.gold where id = c.id;
    perform public.set_hp(c.id, 0);
    perform public.write_log(c.id, 'loss', format('%s (lv %s) beat you. You crawl back to safety and drop %s gold.',
      public.mthe(b), b.monster_level, -b.gold));
  else
    perform public.set_hp(c.id, b.hero_hp);
    if b.mode = 'manual' then
      perform public.write_log(c.id, 'info', format('You and %s part ways.', case when b.kind = 'boss' or b.monster_name like 'The %' then b.monster_name else 'the ' || b.monster_name end));
    end if;
  end if;

  insert into public.monster_records as r (character_id, monster_id, fights, kills, deaths, fled,
                                           dmg_dealt, dmg_taken, crits, best_hit, last_win_at)
  values (c.id, b.monster_id, 1, (b.status = 'won')::int, (b.status = 'lost')::int, (b.status = 'fled')::int,
          b.dmg_dealt, b.dmg_taken, b.crits, b.best_hit, case when b.status = 'won' then now() end)
  on conflict (character_id, monster_id) do update set
    fights = r.fights + 1, kills = r.kills + excluded.kills, deaths = r.deaths + excluded.deaths,
    fled = r.fled + excluded.fled, dmg_dealt = r.dmg_dealt + excluded.dmg_dealt,
    dmg_taken = r.dmg_taken + excluded.dmg_taken, crits = r.crits + excluded.crits,
    best_hit = greatest(r.best_hit, excluded.best_hit),
    last_win_at = coalesce(excluded.last_win_at, r.last_win_at)
  returning * into rec;
  if b.status = 'won' and b.kind = 'normal' and rec.kills = public.auto_unlock_kills() then
    perform public.write_log(c.id, 'level', format('Auto-combat unlocked against the %s.', b.monster_name));
  end if;

  perform public.battle_save(b);
  delete from public.battles where character_id = c.id and status <> 'active' and id not in
    (select id from public.battles where character_id = c.id order by id desc limit 30);
  return b;
end $$;

create or replace function public.default_auto_style() returns jsonb
language sql immutable as $$
  select '{"skill": true, "heal_below": 40, "flee_below": 0, "rest_at": 50, "keep_going": false}'::jsonb
$$;

-- Runs one auto fight to the end with a style.
create or replace function public.battle_autoplay(b public.battles, s jsonb) returns public.battles
language plpgsql security definer set search_path = public as $$
declare pct numeric; act text; steps int := 0;
begin
  while b.status = 'active' and steps < 300 loop
    steps := steps + 1;
    pct := b.hero_hp * 100.0 / b.hero_max_hp;
    if (s ->> 'flee_below')::int > 0 and pct < (s ->> 'flee_below')::int then act := 'flee';
    elsif (s ->> 'heal_below')::int > 0 and pct < (s ->> 'heal_below')::int and b.bandages > 0 then act := 'bandage';
    elsif (s ->> 'skill')::boolean and b.skill_cd = 0 then act := 'skill';
    else act := 'attack';
    end if;
    b := public.battle_act(b, act);
  end loop;
  return b;
end $$;

-- Schedules the next auto fight: rest until the style's HP, then search.
create or replace function public.auto_schedule(cid uuid, t0 timestamptz) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare c public.characters; z public.zones; st record; hp int; need int; rest numeric; ends timestamptz;
begin
  select * into c from public.characters where id = cid;
  select z2.* into z from public.zones z2 join public.monsters m on m.zone_id = z2.id where m.id = c.auto_monster;
  select * into st from public.char_stats(cid);
  hp := public.hp_at(cid, t0);
  need := greatest(1, ceil(st.max_hp * (public.auto_style(cid, c.auto_monster) ->> 'rest_at')::int / 100.0));
  rest := case when hp < need then ceil((need - hp) * 120.0 / st.max_hp) else 0 end;
  ends := t0 + make_interval(secs => rest
          + greatest(3, z.hunt_seconds * (1 - least(0.40, public.perk_bonus(cid, 'hunt_speed')))));
  update public.characters
     set action = 'hunt', action_zone = z.id, action_started_at = t0, action_ends_at = ends
   where id = cid;
  return ends;
end $$;

-- ---------------------------------------------------------------------------
-- Player actions
-- ---------------------------------------------------------------------------

-- Catches the hero up with everything that finished while nobody was looking
-- (travel arrival, auto fights), then returns the hero's state.
create or replace function public.sync() returns json
language plpgsql volatile security definer set search_path = public as $$
declare
  c public.characters; z public.zones; b public.battles; s jsonb; t timestamptz; mid text; amb text;
  fights int := 0; wins int := 0; xp int := 0; gold int := 0; ambushes int := 0; max_hp int;
begin
  c := public.my_character();
  if c.id is null then return null; end if;

  for i in 1 .. 300 loop
    select * into c from public.characters where id = c.id;

    if c.action = 'travel' and now() >= c.action_ends_at then
      t := c.action_ends_at;
      select * into z from public.zones where id = c.action_zone;
      update public.characters
         set location = z.id, action = null, action_zone = null, action_ends_at = null, action_started_at = null,
             discovered = case when z.id = any(discovered) then discovered else discovered || z.id end
       where id = c.id;
      perform public.write_log(c.id, 'info', case when z.id = any(c.discovered)
        then format('You arrive at %s.', z.name) else format('You discover %s!', z.name) end);
      select cs.max_hp into max_hp from public.char_stats(c.id) cs;
      amb := public.ambush_pick(c.id, z.id, public.hp_at(c.id, t)::numeric / max_hp);
      if amb is not null and public.hp_at(c.id, t) > 0 then
        update public.characters set action = 'fight', action_zone = z.id where id = c.id;
        perform public.battle_new(c.id, amb, 'manual', t, true);
      end if;

    elsif c.action = 'fight' and not exists
            (select 1 from public.battles where character_id = c.id and status = 'active') then
      update public.characters set action = null, action_zone = null where id = c.id;

    elsif c.auto_monster is not null and c.action is null then
      perform public.auto_schedule(c.id, now());
      exit;

    elsif c.action = 'hunt' and c.auto_monster is not null and now() >= c.action_ends_at then
      t := greatest(c.action_ends_at, now() - public.offline_cap());
      s := public.auto_style(c.id, c.auto_monster);
      select cs.max_hp into max_hp from public.char_stats(c.id) cs;
      amb := public.ambush_pick(c.id, c.action_zone, public.hp_at(c.id, t)::numeric / max_hp);
      mid := coalesce(amb, c.auto_monster);
      b := public.battle_new(c.id, mid, 'auto', t, amb is not null);
      b := public.battle_autoplay(b, s);
      b := public.battle_conclude(b);
      update public.battles set started_at = t, ended_at = t where id = b.id;
      update public.characters set hp_updated_at = least(now(), t) where id = c.id;
      fights := fights + 1;
      if amb is not null then ambushes := ambushes + 1; end if;
      if b.status = 'won' then wins := wins + 1; xp := xp + b.xp; gold := gold + b.gold; end if;
      if b.status = 'lost' and not coalesce((s ->> 'keep_going')::boolean, false) then
        update public.characters set auto_monster = null where id = c.id;
        perform public.write_log(c.id, 'loss', 'Auto-combat stopped after a defeat.');
        exit;
      end if;
      if public.auto_schedule(c.id, t) > now() then exit; end if;

    elsif c.action = 'hunt' and c.auto_monster is null then
      update public.characters set action = null, action_zone = null, action_ends_at = null, action_started_at = null
       where id = c.id;
      exit;
    else
      exit;
    end if;
  end loop;

  if fights > 0 then
    perform public.write_log(c.id, 'win', format('Auto-combat: %s %s, %s won%s. +%s XP, +%s gold.',
      fights, case when fights = 1 then 'fight' else 'fights' end, wins,
      case when ambushes > 0 then format(', %s ambush%s', ambushes, case when ambushes = 1 then '' else 'es' end) else '' end,
      xp, gold));
  end if;
  return public.get_my_state();
end $$;

create or replace function public.finish_hunt() returns json
language sql volatile security definer set search_path = public as $$ select public.sync() $$;

create or replace function public.travel(p_zone text) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare c public.characters; z public.zones; secs int; ends timestamptz;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.auto_monster is not null then raise exception 'Stop auto-combat first'; end if;
  if c.action is not null then raise exception 'You are busy'; end if;
  select * into z from public.zones where id = p_zone;
  if z.id is null then raise exception 'Unknown place'; end if;
  select p.seconds into secs from public.zone_paths p
   where (p.a = c.location and p.b = z.id) or (p.b = c.location and p.a = z.id);
  if secs is null then raise exception 'No path leads there from here'; end if;
  if c.level < z.min_level then raise exception 'You need level % to go there', z.min_level; end if;
  ends := now() + make_interval(secs => greatest(10, secs * (1 - least(0.40, public.perk_bonus(c.id, 'hunt_speed')))));
  update public.characters set action = 'travel', action_zone = z.id, action_started_at = now(), action_ends_at = ends
   where id = c.id;
  return ends;
end $$;

create or replace function public.cancel_travel() returns void
language sql security definer set search_path = public as $$
  update public.characters set action = null, action_zone = null, action_ends_at = null, action_started_at = null
   where user_id = auth.uid() and action = 'travel'
$$;

create or replace function public.start_fight(p_monster text)
returns json language plpgsql security definer set search_path = public as $$
declare c public.characters; m public.monsters; z public.zones; b public.battles; last timestamptz;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.auto_monster is not null then raise exception 'Stop auto-combat first'; end if;
  if c.action is not null then raise exception 'You are busy'; end if;
  select * into m from public.monsters where id = p_monster;
  if m.id is null then raise exception 'Unknown monster'; end if;
  if m.zone_id <> c.location then raise exception 'That monster is not here'; end if;
  if m.kind = 'aggressive' then raise exception 'You cannot find it. It finds you.'; end if;
  select * into z from public.zones where id = m.zone_id;
  if c.level < z.min_level then raise exception 'You need level % to hunt there', z.min_level; end if;
  if public.current_hp(c.id) < 1 then raise exception 'You are too wounded. Rest a moment.'; end if;
  if m.kind = 'boss' then
    select last_win_at into last from public.monster_records where character_id = c.id and monster_id = m.id;
    if last is not null and now() < last + public.boss_cooldown() then
      raise exception '% is not back yet (% min)', m.name,
        ceil(extract(epoch from last + public.boss_cooldown() - now()) / 60);
    end if;
  end if;
  update public.characters set action = 'fight', action_zone = z.id, action_ends_at = null where id = c.id;
  b := public.battle_new(c.id, m.id, 'manual');
  return public.battle_json(b);
end $$;

create or replace function public.fight_action(p_action text)
returns json language plpgsql security definer set search_path = public as $$
declare c public.characters; b public.battles; amb text;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  select * into b from public.battles where character_id = c.id and status = 'active' for update;
  if b.id is null then raise exception 'You are not in a fight'; end if;
  b := public.battle_act(b, p_action);
  if b.status = 'active' then
    perform public.battle_save(b);
  else
    b := public.battle_conclude(b);
    -- A fresh kill draws attention.
    if b.status = 'won' and b.kind <> 'boss' and not b.ambush then
      amb := public.ambush_pick(c.id, c.location, b.hero_hp::numeric / b.hero_max_hp);
      if amb is not null then
        update public.characters set action = 'fight', action_zone = c.location where id = c.id;
        perform public.battle_new(c.id, amb, 'manual', now(), true);
      end if;
    end if;
  end if;
  return public.battle_json(b);
end $$;

create or replace function public.set_auto_style(p_monster text, p_style jsonb)
returns json language plpgsql security definer set search_path = public as $$
declare c public.characters; s jsonb;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if not exists (select 1 from public.monsters where id = p_monster and kind = 'normal') then
    raise exception 'Auto-combat works on regular monsters only';
  end if;
  s := jsonb_build_object(
    'skill',      coalesce((p_style ->> 'skill')::boolean, true),
    'heal_below', least(90, greatest(0, coalesce((p_style ->> 'heal_below')::int, 40))),
    'flee_below', least(90, greatest(0, coalesce((p_style ->> 'flee_below')::int, 0))),
    'rest_at',    least(100, greatest(10, coalesce((p_style ->> 'rest_at')::int, 50))),
    'keep_going', coalesce((p_style ->> 'keep_going')::boolean, false));
  insert into public.monster_records as r (character_id, monster_id, auto_style)
  values (c.id, p_monster, s)
  on conflict (character_id, monster_id) do update set auto_style = excluded.auto_style;
  return s;
end $$;

create or replace function public.start_auto(p_monster text)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare c public.characters; m public.monsters; z public.zones; k int;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.action is not null then raise exception 'You are busy'; end if;
  select * into m from public.monsters where id = p_monster;
  if m.id is null then raise exception 'Unknown monster'; end if;
  if m.kind <> 'normal' then raise exception 'Auto-combat works on regular monsters only'; end if;
  if m.zone_id <> c.location then raise exception 'That monster is not here'; end if;
  select * into z from public.zones where id = m.zone_id;
  if c.level < z.min_level then raise exception 'You need level % to hunt there', z.min_level; end if;
  select kills into k from public.monster_records where character_id = c.id and monster_id = m.id;
  if coalesce(k, 0) < public.auto_unlock_kills() then
    raise exception 'Win % fights against the % to unlock auto-combat (% so far)', public.auto_unlock_kills(), m.name, coalesce(k, 0);
  end if;
  update public.characters set auto_monster = m.id where id = c.id;
  return public.auto_schedule(c.id, now());
end $$;

create or replace function public.stop_auto() returns void
language sql security definer set search_path = public as $$
  update public.characters
     set auto_monster = null,
         action = case when action = 'hunt' then null else action end,
         action_zone = case when action = 'hunt' then null else action_zone end,
         action_ends_at = case when action = 'hunt' then null else action_ends_at end,
         action_started_at = case when action = 'hunt' then null else action_started_at end
   where user_id = auth.uid()
$$;

drop function if exists public.auto_continue();

create or replace function public.get_my_state() returns json
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; st record;
begin
  c := public.my_character();
  if c.id is null then return null; end if;
  select * into st from public.char_stats(c.id);
  return json_build_object(
    'character', row_to_json(c),
    'stats', row_to_json(st),
    'perk_effects', (select row_to_json(p) from public.perk_set(c.id) p),
    'hp', public.current_hp(c.id),
    'xp_to_next', public.xp_to_next(c.level),
    'perk_points', public.perk_points_total(c.level)
                   - coalesce((select sum(rank) from public.character_perks where character_id = c.id), 0),
    'perks', coalesce((select json_object_agg(perk_id, rank) from public.character_perks
                        where character_id = c.id), '{}'::json),
    'battle', (select row_to_json(b) from public.battles b where b.character_id = c.id and b.status = 'active'),
    'records', coalesce((select json_object_agg(r.monster_id, json_build_object(
        'fights', r.fights, 'kills', r.kills, 'deaths', r.deaths, 'fled', r.fled,
        'dmg_dealt', r.dmg_dealt, 'dmg_taken', r.dmg_taken, 'crits', r.crits, 'best_hit', r.best_hit,
        'last_win_at', r.last_win_at,
        'auto_style', public.default_auto_style() || coalesce(r.auto_style, '{}'::jsonb)))
      from public.monster_records r where r.character_id = c.id), '{}'::json),
    'server_time', now(),
    'inventory', coalesce((select json_agg(json_build_object(
        'id', i.id, 'equipped', i.equipped, 'item', row_to_json(t)) order by i.equipped desc, t.slot, i.id)
      from public.inventory i join public.item_templates t on t.id = i.item_id
      where i.character_id = c.id), '[]'::json),
    'log', coalesce((select json_agg(l order by l.id desc) from
      (select id, kind, body, created_at from public.adventure_log
        where character_id = c.id order by id desc limit 30) l), '[]'::json)
  );
end $$;

-- ---------------------------------------------------------------------------
-- Permissions
-- ---------------------------------------------------------------------------

revoke execute on function public.hp_at(uuid, timestamptz), public.reward_mult(text),
  public.ambush_pick(uuid, text, numeric), public.battle_monster_strike(public.battles),
  public.battle_new(uuid, text, text, timestamptz, boolean), public.battle_autoplay(public.battles, jsonb),
  public.auto_schedule(uuid, timestamptz), public.battle_begin_turn(public.battles),
  public.battle_monster_turn(public.battles), public.battle_conclude(public.battles),
  public.mthe(public.battles), public.battle_hit(public.battles, numeric, boolean, text)
  from public, anon, authenticated;
revoke execute on function public.sync(), public.finish_hunt(), public.travel(text), public.cancel_travel(),
  public.start_fight(text), public.fight_action(text), public.set_auto_style(text, jsonb),
  public.start_auto(text), public.stop_auto(), public.get_my_state(), public.default_auto_style(),
  public.boss_cooldown(), public.offline_cap()
  from public, anon;
grant execute on function public.sync(), public.finish_hunt(), public.travel(text), public.cancel_travel(),
  public.start_fight(text), public.fight_action(text), public.set_auto_style(text, jsonb),
  public.start_auto(text), public.stop_auto(), public.get_my_state(), public.default_auto_style(),
  public.boss_cooldown(), public.offline_cap()
  to authenticated;
