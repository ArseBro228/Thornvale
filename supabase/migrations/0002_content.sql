-- Thornvale stage 1 content: zones, monsters, items, loot tables, world boss.
-- All numbers are first-pass guesses meant to be tuned after playtests.

insert into public.zones (id, name, description, min_level, hunt_seconds, sort) values
('mossy_hollow',  'Mossy Hollow',     'A damp dell at the edge of the village where the thorns first broke through.', 1, 10, 1),
('old_mill_road', 'Old Mill Road',    'The trade road to the abandoned mill. Bandits and worse now walk it.',          4, 15, 2),
('weeping_fen',   'The Weeping Fen',  'Black water, grey reeds and things that remember drowning.',                   8, 20, 3),
('thornspire',    'Thornspire Ruins', 'A keep swallowed by briars. Something inside is feeding the thorns.',          13, 25, 4);

insert into public.monsters (id, zone_id, name, level, hp, atk) values
('thornrat',        'mossy_hollow',  'Thornrat',          1,  30,  6),
('bramble_wolf',    'mossy_hollow',  'Bramble Wolf',      2,  45,  9),
('hollow_wisp',     'mossy_hollow',  'Hollow Wisp',       3,  55, 12),
('cutpurse',        'old_mill_road', 'Highway Cutpurse',  4,  80, 15),
('mire_toad',       'old_mill_road', 'Mire Toad',         5, 100, 17),
('scarecrow',       'old_mill_road', 'Rotting Scarecrow', 6, 120, 20),
('fen_lurker',      'weeping_fen',   'Fen Lurker',        8, 170, 26),
('bog_witch',       'weeping_fen',   'Bog Witch',         9, 180, 31),
('drowned_knight',  'weeping_fen',   'Drowned Knight',   11, 250, 34),
('thorn_golem',     'thornspire',    'Thorn Golem',      13, 340, 38),
('ash_cultist',     'thornspire',    'Ash Cultist',      14, 300, 46),
('briar_drake',     'thornspire',    'Briar Drake',      16, 420, 50);

insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, str, agi, intellect, vit, value, flavor) values
-- starters
('rusty_sword',     'Rusty Sword',          'weapon',  'common',   1,  3, 0, 0, 0, 0, 0,   2, 'Better than a stick. Barely.'),
('ash_wand',        'Ash Wand',             'weapon',  'common',   1,  3, 0, 0, 0, 0, 0,   2, 'Still smells of the hearth.'),
('hunting_bow',     'Hunting Bow',          'weapon',  'common',   1,  3, 0, 0, 0, 0, 0,   2, 'Your father''s. Mind the string.'),
-- Mossy Hollow
('quilted_vest',    'Quilted Vest',         'armor',   'common',   1,  0, 2, 0, 0, 0, 1,   4, null),
('rat_tooth_charm', 'Rat-tooth Charm',      'trinket', 'common',   1,  0, 0, 0, 1, 0, 0,   3, 'Clicks when you walk.'),
('wolfhide_cloak',  'Wolfhide Cloak',       'armor',   'uncommon', 2,  0, 3, 0, 1, 0, 2,  10, null),
('wisp_lantern',    'Wisp-in-a-Jar',        'trinket', 'uncommon', 2,  0, 0, 0, 0, 3, 0,  12, 'It hums when you are lost.'),
('iron_cleaver',    'Iron Cleaver',         'weapon',  'uncommon', 3,  7, 0, 1, 0, 0, 0,  14, null),
-- Old Mill Road
('cutpurse_dagger', 'Cutpurse Dagger',      'weapon',  'uncommon', 4,  9, 0, 0, 2, 0, 0,  18, null),
('millstone_shield','Millstone Buckler',    'armor',   'uncommon', 4,  0, 6, 1, 0, 0, 2,  20, 'Heavy. Very heavy.'),
('toadskin_gloves', 'Toadskin Gloves',      'trinket', 'uncommon', 5,  1, 0, 0, 2, 1, 0,  16, null),
('scarecrow_staff', 'Scarecrow''s Staff',   'weapon',  'rare',     6, 12, 0, 0, 0, 4, 0,  40, 'Crows still follow it.'),
('road_warden_mail','Road Warden Mail',     'armor',   'rare',     6,  0, 9, 2, 0, 0, 3,  45, null),
-- Weeping Fen
('fen_spear',       'Fen-reed Spear',       'weapon',  'uncommon', 8, 15, 0, 1, 2, 0, 0,  35, null),
('witch_eye',       'Witch''s Glass Eye',   'trinket', 'rare',     9,  0, 0, 0, 0, 6, 0,  60, 'It blinks. You do not.'),
('drowned_plate',   'Drowned Plate',        'armor',   'rare',    10,  0,14, 2, 0, 0, 5,  70, null),
('longbow_of_reeds','Reedsong Longbow',     'weapon',  'rare',    10, 19, 0, 0, 5, 0, 0,  75, null),
-- Thornspire
('golem_heart',     'Golem Heartstone',     'trinket', 'rare',    13,  0, 3, 0, 0, 0, 8,  90, null),
('cultist_tome',    'Ashen Tome',           'weapon',  'rare',    14, 24, 0, 0, 0, 8, 0, 110, null),
('drakescale_mail', 'Drakescale Mail',      'armor',   'epic',    15,  0,20, 3, 3, 0, 6, 200, 'Still warm.'),
('thornspire_greatsword','Thornspire Greatsword','weapon','epic', 16, 30, 0, 6, 0, 0, 2, 220, null),
-- World boss
('briar_crown',     'Crown of the Briar King','trinket','epic',    1,  4, 4, 2, 2, 2, 2, 150, 'It is still growing.'),
('kingsthorn_blade','Kingsthorn',           'weapon',  'epic',     5, 18, 0, 2, 2, 2, 0, 160, 'Cut from the king''s own heart.'),
('heartwood_charm', 'Heartwood Charm',      'trinket', 'epic',     1,  0, 2, 0, 0, 0, 6, 140, null);

insert into public.zone_loot (zone_id, item_id, chance) values
('mossy_hollow', 'quilted_vest', 0.08), ('mossy_hollow', 'rat_tooth_charm', 0.08),
('mossy_hollow', 'wolfhide_cloak', 0.06), ('mossy_hollow', 'wisp_lantern', 0.05),
('mossy_hollow', 'iron_cleaver', 0.05),
('old_mill_road', 'cutpurse_dagger', 0.08), ('old_mill_road', 'millstone_shield', 0.08),
('old_mill_road', 'toadskin_gloves', 0.08), ('old_mill_road', 'scarecrow_staff', 0.03),
('old_mill_road', 'road_warden_mail', 0.03),
('weeping_fen', 'fen_spear', 0.08), ('weeping_fen', 'witch_eye', 0.04),
('weeping_fen', 'drowned_plate', 0.04), ('weeping_fen', 'longbow_of_reeds', 0.04),
('thornspire', 'golem_heart', 0.05), ('thornspire', 'cultist_tome', 0.05),
('thornspire', 'drakescale_mail', 0.02), ('thornspire', 'thornspire_greatsword', 0.02);

insert into public.world_boss (id, name, level, hp, max_hp) values
(1, 'Briar King', 20, 6000, 6000);
