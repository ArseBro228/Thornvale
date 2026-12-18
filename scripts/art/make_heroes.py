# Builds scripts/art/heroes.json: 6 races x 8 classes x 2 genders = 96 hero portraits (slot hero-<race>-<class>-<m|f>).
import json, sys
RACES = {
 'human': 'human with weathered skin and ordinary features',
 'sylvan': 'tall slender Sylvan grove-elf with long pointed ears, faint leaf-green tint to the skin, moss and leaves woven in the hair',
 'stonekin': 'short broad stocky Stonekin dwarf-like folk, ruddy ash-dusted skin, ember glow in the eyes, braided hair',
 'hrim': 'huge giant-blooded Hrim northerner, pale frost-blue skin, rime on the brows, heavy jaw, furs',
 'pell': 'small quick Pell halfling-like wanderer, round human ears, bright clever eyes, travel-worn layered clothes',
 'thornblood': 'Thornblood with dark thorn-shaped marks and tiny thorns growing from the skin of cheeks and hands, sharp eyes',
}
CLASSES = {
 'warden': 'Warden knight-protector in dented plate and mail holding a big round shield and a sword',
 'arcanist': 'Arcanist hedge-mage in a scorched robe, glowing ember sigils, small flame floating over an open hand',
 'ranger': 'Ranger hunter in a hooded green-brown cloak, longbow over the shoulder, quiver of arrows',
 'priest': 'Priest in a pale hooded vestment with a hearth-gold sun pendant, soft golden light from the hands',
 'monk': 'Monk with wrapped fists, simple sash and bare forearms, calm focused stance, prayer beads',
 'necromancer': 'Necromancer in a tattered black robe, bone charms, skull-topped staff, faint green ghostly light',
 'druid': 'Druid in a bark-and-fur mantle with antler headdress, gnarled wooden staff sprouting leaves',
 'bard': 'Bard in a patched colourful doublet and feathered cap, carrying a lute',
}
G = {'m': 'man', 'f': 'woman'}
STYLE = ('Thornvale dark storybook fantasy, ink and gouache on parchment, visible brushwork, muted soot-brown and moss-green palette, '
 'warm antique-gold hearth-light as the only bright accent, cold blue-grey gloom, black thorn-briars at the edges, weathered low-fantasy medieval, '
 'painterly, character portrait, head and shoulders, facing the viewer, centred, square, plain dark parchment background with faint thorn border, lit by warm side light')
out, n = [], 0
for r, rd in RACES.items():
  for c, cd in CLASSES.items():
    for g, gd in G.items():
      n += 1
      out.append({'n': n, 'slot': f'hero-{r}-{c}-{g}', 'size': [1024, 1024], 'save': 256,
                  'prompt': f'A {gd}, {rd}, as a {cd}. {STYLE}'})
json.dump(out, open(sys.argv[1] if len(sys.argv) > 1 else 'heroes.json', 'w'), indent=1)
print(len(out))
