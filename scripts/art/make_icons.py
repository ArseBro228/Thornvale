# Builds scripts/art/icons.json: 45 round map-marker icons (slot icon-<key>), saved 128 px.
import json, sys
S = {
 # hunting grounds, one per terrain
 'hunt-meadow': 'crossed sword and spear over tall grass', 'hunt-highland': 'crossed swords before a heather hill',
 'hunt-mountain': 'a battle axe planted on a rocky peak', 'hunt-fen': 'a spear stuck in reeds over dark water',
 'hunt-fog': 'a lantern and a dagger in swirling mist', 'hunt-fungal': 'a sword among giant glowing mushrooms',
 'hunt-coast': 'a harpoon over a crashing wave', 'hunt-volcano': 'a sword before an erupting volcano',
 'hunt-desert': 'a curved scimitar over a sand dune and sun', 'hunt-ice': 'an axe in a block of ice with snowflakes',
 'hunt-cavern': 'a pickaxe and sword before a cave mouth', 'hunt-storm': 'a spear struck by a lightning bolt',
 'hunt-crystal': 'a sword among jagged crystals', 'hunt-ash': 'a broken sword in grey ash and dead trees',
 'hunt-wither': 'a rusted blade wrapped in black thorns',
 'lair': 'a horned skull on crossed bones, boss lair', 'village': 'a small thatched cottage with smoke from the chimney',
 'town': 'a cluster of timber houses and a church tower',
 # dungeons
 'dungeon-crypt': 'a stone crypt door with a coffin', 'dungeon-mine': 'a collapsed mine entrance with wooden beams',
 'dungeon-ruin': 'broken marble columns of an imperial ruin', 'dungeon-sunken': 'a sea cave arch with waves',
 'dungeon-warren': 'a burrow hole draped in spider webs', 'dungeon-forge': 'an old anvil with glowing embers',
 'dungeon-ice': 'an ice cave entrance with icicles',
 # city quarters
 'city': 'a walled castle town with banners', 'district-square': 'a stone fountain in a town square',
 'district-market': 'a market stall with an awning and coin purse', 'district-crafts': 'a hammer and anvil with sparks',
 'district-hall': 'a pillared hall with a crest shield', 'district-masters': 'an open book and quill with a mortarboard scroll',
 # gathering
 'gather-mine': 'a pickaxe on a rock with ore veins', 'gather-forest': 'a woodcutter axe in a tree stump with pines',
 'gather-herbs': 'a sickle and bundle of herbs', 'gather-water': 'a fishing rod and a leaping fish',
 # guild buildings
 'stl-camp': 'a canvas tent with a campfire', 'stl-castle': 'a stone keep with a flag', 'stl-city': 'a fortified city gate with towers',
 'stl-farm': 'a sheaf of wheat and a barn', 'stl-garden': 'a walled flower garden with a gate',
 'stl-mine': 'a mine cart full of ore at a tunnel', 'stl-sawmill': 'a water-wheel sawmill with logs',
 'stl-village': 'three cottages behind a palisade', 'stl-watchtower': 'a tall wooden watchtower with a bow',
 'stl-fishery': 'a fishing hut on stilts with nets',
}
STYLE = ('Thornvale map icon, one bold simple emblem centred on a dark round medallion with a thin antique-gold rim that fills the whole square edge to edge, '
 'strong clean silhouette readable at small size, few large shapes, no tiny details, no text, '
 'ink and gouache storybook fantasy, muted soot-brown and moss-green palette, warm antique-gold hearth-light accent, '
 'plain dark background outside the medallion, square')
out = [{'n': i + 1, 'slot': f'icon-{k}', 'size': [1024, 1024], 'save': 128, 'prompt': f'{v}. {STYLE}'} for i, (k, v) in enumerate(S.items())]
json.dump(out, open(sys.argv[1] if len(sys.argv) > 1 else 'icons.json', 'w'), indent=1)
print(len(out))
