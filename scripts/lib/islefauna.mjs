// The seven groups of islands in the Open Sea (levels 20 to 70), used by scripts/islegen.mjs. Every island is named by hand.
//
// A group:  id, name, desc, people (names for the lords of its islands), fams (who lives there), lands
//   land    [name, x, y, level, terrain, family, name of its hunting place, its lord, description]
//   fam     dmg: the lord's damage type; pack: default pack of its monsters; placeDesc; bossFlavor;
//           mons [name, tank|glass|avg, damage type, flavor, pack?]
export const GROUPS = [
  {
    id: 'isle_candle', name: 'The Candle Isles',
    desc: 'Seven small islands and one very old quarrel about who has to light the lamps tonight.',
    fams: {
      keepers: { dmg: 'fire', pack: null, placeDesc: 'Stairs, soot and a great cold lamp. Somebody still climbs up every evening.', bossFlavor: 'The light went out on their watch. Nobody is allowed to say so.', mons: [
        ['Snuffed Keeper', 'avg', 'shadow', 'Drowned on duty. Still counts the ships.', 'undead'], ['Wick Moth', 'glass', 'fire', 'It eats flame and leaves it everywhere.', 'flock'],
        ['Lamp Ghost', 'glass', 'shadow', 'A light that leads boats onto the rocks, out of habit.', 'undead'], ['Beacon Crow', 'glass', 'physical', 'Steals spectacles, buttons and eyes.', 'flock'], ['Wax Hound', 'tank', 'fire', 'Poured by a lonely keeper. It melts when it runs, and it runs a lot.', 'canine']] },
      runners: { dmg: 'physical', pack: 'outlaw', placeDesc: 'Barrels under sailcloth, footprints that stop at a rock wall.', bossFlavor: 'Pays every debt on time, in one coin or another.', mons: [
        ['Brandy Runner', 'avg', 'physical', 'Sober only while working. Never works.'], ['False-Light Wrecker', 'glass', 'fire', 'Swings a lantern where no harbour is.'],
        ['Cave Lookout', 'glass', 'physical', 'Whistles twice for the law, once for lunch.'], ['Cutter Bosun', 'tank', 'physical', 'Can row all night and hit all day.'], ["Smuggler's Lurcher", 'glass', 'physical', 'Trained to bite whatever wears a badge.', 'canine']] },
      pools: { dmg: 'poison', pack: 'vermin', placeDesc: 'Low tide leaves a whole small world behind here, and it is hungry.', bossFlavor: 'The tide goes out. This one stays.', mons: [
        ['Candle Crab', 'tank', 'physical', 'Carries a stub of candle on its shell. Nobody knows who lights it.'], ['Weed Lurker', 'avg', 'poison', 'What looks like seaweed has fingers.'],
        ['Gull Thief', 'glass', 'physical', 'It has already eaten your lunch. It wants the bag.', 'flock'], ['Rockpool Eel', 'glass', 'lightning', 'Short temper, long body.'], ['Bearded Ram', 'tank', 'physical', 'It has never lost an argument on a narrow path.', null]] },
    },
    lands: [
      ['Wickstone', -1.92, 34.11, 20, 'meadow', 'keepers', 'The Wickstone Stairs', 'Old Marrable, Keeper of Nothing', 'The first island most sailors reach, and the last lamp still burning. Its keeper talks to it.'],
      ['Oilcan Cay', -2.5, 32.46, 22, 'coast', 'runners', 'The Oilcan Sheds', 'Fat Lucinda Oyl', 'Everything on this island is slippery: the rocks, the prices and the people.'],
      ['Tallow Head', -0.62, 32.94, 23, 'meadow', 'pools', 'Tallow Pools', 'The Pudding Crab', 'A round green hill like a melted candle, with sheep on top and trouble underneath.'],
      ["Keeper's Folly", 0.85, 31.99, 25, 'fen', 'keepers', 'The Leaning Lamp', 'The Keeper Upstairs', 'They built the tallest lighthouse in the world here, on a bog. It leans further every year.'],
      ['Moth Island', -3.46, 34.93, 27, 'meadow', 'keepers', 'The Moth Barns', 'Mother Dust', 'By day a pretty island with white barns. By night the barns open their wings.'],
      ["Smuggler's Yawn", -0.28, 34.73, 28, 'coast', 'runners', 'The Yawn', 'Nightcap Ned', 'A cave as wide as a church, open to the sea. Ships go in full and come out empty.'],
      ['The Snuffed Light', -3, 36.62, 30, 'fog', 'keepers', 'The Dark Tower', 'The Last Match', 'One evening nobody lit the lamp. In the morning there was a forest of masts on the rocks.'],
    ],
  },
  {
    id: 'isle_cutpurse', name: 'The Cutpurse Keys',
    desc: 'A republic of corsairs. Everyone has a vote, and most votes are for sale.',
    fams: {
      corsairs: { dmg: 'physical', pack: 'outlaw', placeDesc: 'Tents, dice, a gallows used as a clothes line.', bossFlavor: 'Elected captain by eleven votes, nine of them dead.', mons: [
        ['Key Corsair', 'avg', 'physical', 'Will rob you, then sell you the map to your own purse.'], ['Fuse Lighter', 'glass', 'fire', 'Small, quick, and never without a match.'],
        ['Boarding Brute', 'tank', 'physical', 'The rope swings. He does not.'], ['Crow-Nest Shot', 'glass', 'physical', 'Can hit a coin at two hundred paces. Prefers purses.'], ["Quartermaster's Bully", 'tank', 'physical', 'Collects your share before you have earned it.']] },
      marooned: { dmg: 'shadow', pack: 'undead', placeDesc: 'A pistol, one bullet, a row of scratches in the bark.', bossFlavor: 'They left him one bullet. He is saving it.', mons: [
        ['Marooned Dead', 'avg', 'shadow', 'Has not had company for ninety years. Will not let you go.'], ['Keelhauled Sailor', 'tank', 'physical', 'More barnacle than man.'],
        ['Rum Wraith', 'glass', 'poison', 'All that is left is the smell and the anger.'], ['Noose Walker', 'glass', 'shadow', 'Brought his own rope.'], ['Sand-Filled Mate', 'tank', 'physical', 'They buried him to the neck and went for dinner.']] },
      beasts: { dmg: 'poison', pack: 'vermin', placeDesc: 'Palm roots, warm sand, and far too many holes in it.', bossFlavor: 'The corsairs pay it to stay on this side of the island.', mons: [
        ['Purse Magpie', 'glass', 'physical', 'Its nest is worth more than your house.', 'flock'], ['Key Boar', 'tank', 'physical', 'Escaped from a galley kitchen and swore an oath.', null],
        ['Tide-Line Viper', 'glass', 'poison', 'You step on it once.'], ['Coin Crab', 'tank', 'physical', 'Wears a silver plate as a shell. Not its first plate.'], ['Palm Tarantula', 'avg', 'poison', 'Falls out of trees. On purpose.']] },
    },
    lands: [
      ['Purse Key', -23.12, 28.21, 28, 'coast', 'corsairs', 'The Purse Market', 'Captain Honest Jory', 'The capital of the republic: forty tents, nine taverns and a parliament that meets when it rains.'],
      ['Parley Rock', -24.5, 27.13, 29, 'coast', 'corsairs', 'The Parley Table', 'Madame Quarter', 'Two crews may meet here without drawing blades. The rule holds until the second bottle.'],
      ['Gallows Key', -24.78, 28.86, 31, 'highland', 'marooned', 'Gallows Rise', 'The Judge on the Rope', 'A hill with a view. For many it was the last one.'],
      ['Rumhollow', -23.55, 30.11, 32, 'meadow', 'beasts', 'The Broken Stills', 'The Tipsy Tusker', 'Sugar cane, copper pots and boars that have learned to open barrels.'],
      ['Blackmail Point', -15.79, 29.58, 34, 'coast', 'corsairs', 'The Letterbox', 'The Polite Correspondent', 'Every secret of six kingdoms lies here in a drawer with a number on it.'],
      ["Dead Man's Vote", -16.51, 31.17, 35, 'fog', 'marooned', 'The Ballot Graves', 'Captain Still Counting', 'The republic never strikes a dead man from the list. On election night they come.'],
      ["Marooner's Key", -19.62, 29.57, 37, 'highland', 'marooned', 'The One-Bullet Beach', 'Lonely Pim', 'So small that you can walk around it in an hour. Some have done it for forty years.'],
      ['The Free Bench', -15.06, 27.99, 38, 'meadow', 'beasts', 'The Bench', 'The Coin Queen', 'No captain may give orders on this island. The crabs took it as an invitation.'],
    ],
  },
  {
    id: 'isle_parrot', name: 'The Parrot Isles',
    desc: 'Jungle, a mountain that smokes and beasts nobody has named. The parrots know your name already.',
    fams: {
      jungle: { dmg: 'poison', pack: null, placeDesc: 'The green closes behind you. Something repeats your last words.', bossFlavor: 'The jungle goes quiet when it walks. Even the parrots.', mons: [
        ['Loudwing Parrot', 'glass', 'physical', 'Speaks in the voices of everyone it has eaten.', 'flock'], ['Vine Panther', 'glass', 'physical', 'You will see it once, from very near.'],
        ['Fever Frog', 'glass', 'poison', 'Red, yellow and blue. That is three warnings.', 'vermin'], ['Moss Constrictor', 'tank', 'physical', 'A friendly hug that goes on.'], ['Drumming Ape', 'tank', 'physical', 'It has rhythm and it has a tree trunk.']] },
      smoke: { dmg: 'fire', pack: 'vermin', placeDesc: 'Warm ground, black glass and a smell of bad eggs.', bossFlavor: 'When the mountain clears its throat, this is what comes out.', mons: [
        ['Ash Iguana', 'tank', 'fire', 'Lies on hot stones until it is one.'], ['Lava Grub', 'tank', 'fire', 'Eats rock, sneezes fire.'],
        ['Smoke Dancer', 'glass', 'fire', 'A curl of smoke with hips and bad intentions.', null], ['Cinder Bat', 'glass', 'fire', 'Sleeps in the crater. Wakes hungry.', 'flock'], ['Glass-Back Crab', 'tank', 'physical', 'Its shell cuts the hand that lifts it.']] },
      masks: { dmg: 'arcane', pack: 'outlaw', placeDesc: 'Carved faces between the leaves. One of them blinks.', bossFlavor: 'Nobody has seen the face under the mask, and the mask is laughing.', mons: [
        ['Mask Hunter', 'avg', 'physical', 'Hunts by moonlight and never misses the feast.'], ['Blowpipe Scout', 'glass', 'poison', 'A small breath, a small dart, a long sleep.'],
        ['Bone Drummer', 'glass', 'arcane', 'Your heart keeps his time.'], ['Idol Bearer', 'tank', 'arcane', 'Carries his god on his back. The god is heavy and jealous.'], ['Painted Champion', 'tank', 'physical', 'Every stripe is somebody he beat.']] },
    },
    lands: [
      ['Loudwing', 17.43, 30.73, 32, 'fungal', 'jungle', 'The Shouting Trees', 'The Bird That Says Your Name', 'You hear this island long before you see it. It is mostly insults.'],
      ['Feverleaf', 17.81, 32.44, 33, 'fen', 'jungle', 'The Fever Pools', 'Grandmother Croak', 'Every healer wants the leaves that grow here. Few healers come twice.'],
      ['Little Auntie', 12.84, 29.34, 35, 'volcano', 'smoke', "Auntie's Kettle", 'The Kettle Lizard', 'The small volcano. It boils over every Thursday.'],
      ['The Talking Shore', 15.7, 30.45, 36, 'coast', 'masks', 'The Row of Faces', 'He Who Wears the Moon', 'A beach with three hundred carved heads. They all look inland.'],
      ['Tanglefoot', 17.61, 28.99, 38, 'fungal', 'jungle', 'The Tangle', 'The Green Uncle', 'Roots, roots and more roots. A mile takes a day and one boot.'],
      ['Idol Bay', 13.18, 27.62, 39, 'fen', 'masks', 'The Sunken Idol', 'The Idol With Two Mouths', 'A stone god stands in the bay up to his chin. Every spring he is a little closer to the shore.'],
      ['Big Auntie', 19.26, 31.46, 41, 'volcano', 'smoke', 'The Big Kettle', 'Auntie Herself', 'The mountain that smokes. The masks bring her a dance every month, so that she stays in bed.'],
      ['Squawk Cay', 22.17, 28.52, 42, 'coast', 'jungle', 'The White Cliffs of Squawk', 'The Admiral', 'White rocks, whiter than they should be. Bring a hat.'],
    ],
  },
  {
    id: 'isle_steps', name: "The Giant's Steps",
    desc: 'Stones that a giant laid down to cross the sea with dry feet. Some giants still use them.',
    fams: {
      giants: { dmg: 'physical', pack: null, placeDesc: 'A footprint with a pond in it. The pond is still warm.', bossFlavor: 'Looks down, sees you, and asks the others whether you are food.', mons: [
        ['Wading Giant', 'tank', 'physical', 'The sea reaches his belt. He is looking for his other shoe.'], ['Rock Skipper', 'avg', 'physical', 'Skips stones for fun. The stones are houses.'],
        ["Giant's Goat", 'tank', 'physical', 'Gives four barrels of milk a day and takes no nonsense.', null], ['Heel-Stone Ogre', 'tank', 'physical', 'Sweeps the steps. Hates footprints.'], ['Net-Casting Giantess', 'avg', 'physical', 'Fishes for whales and is not picky.']] },
      cliffs: { dmg: 'lightning', pack: 'flock', placeDesc: 'A ledge, a drop, and a wind that wants you to try it.', bossFlavor: 'Its shadow covers the whole step, and then the claws come.', mons: [
        ['Step Gryphon', 'avg', 'physical', 'Half lion, half eagle, all pride.'], ['Ledge Harpy', 'glass', 'shadow', 'Sings about you. It is not a kind song.'],
        ['Cliff Roc', 'tank', 'physical', 'Carries off sheep, then shepherds, then the hut.'], ['Boulder Seal', 'tank', 'frost', 'Looks like a rock until you sit down.', null], ['Gale Swift', 'glass', 'lightning', 'Gone before you hear it.']] },
      stones: { dmg: 'arcane', pack: null, placeDesc: 'A ring of tall stones. There was one less yesterday.', bossFlavor: 'It has stood still for a thousand years and is now finished with that.', mons: [
        ['Standing Stone', 'tank', 'physical', 'It was standing. Now it is walking.'], ['Moss Colossus', 'tank', 'poison', 'Slow, green and very sure of itself.'],
        ['Runestone Sentry', 'avg', 'arcane', 'The runes say: go home.'], ['Grinding Pebblekin', 'glass', 'physical', 'A hundred pebbles with one opinion.', 'vermin'], ['Whispering Menhir', 'glass', 'arcane', 'Lean close and it tells you when you will die. Leaning close is part of it.']] },
    },
    lands: [
      ['First Step', 29.69, 16.4, 42, 'mountain', 'giants', 'The Great Footprint', 'Hob Wetfoot', 'A flat rock as big as a town. On it is one footprint, as big as a market square.'],
      ['Second Step', 30.88, 15.12, 44, 'highland', 'cliffs', 'The Windy Ledge', 'The Sky Matron', 'You could jump over from the First Step, if you were eighty feet tall.'],
      ['The Stumble', 32.31, 10.01, 45, 'coast', 'stones', 'The Kicked Circle', 'The One Who Fell Over', 'The giant tripped here. The hole is a harbour now, and the stones have not forgiven him.'],
      ['Toe Rock', 32.58, 11.74, 47, 'mountain', 'giants', 'The Five Hills', 'Gudrun Big-Net', 'Five round hills in a row, the first one larger than the others. Nobody likes to say it aloud.'],
      ["The Giant's Heel", 32.91, 8.37, 49, 'highland', 'giants', 'The Heel Cave', 'Sweeper Ulf', 'A cave worn smooth by a heel. An ogre keeps it clean and takes this very seriously.'],
      ['The Long Stride', 31.67, 16.68, 50, 'coast', 'stones', 'The Listening Ring', 'The Stone That Remembers', 'The last stone before the deep. On quiet nights you can hear someone counting steps.'],
      ['Lastfoot', 35.25, 14.02, 52, 'mountain', 'cliffs', 'The Last Eyrie', 'Old Thunderwing', 'Here the steps end. Either the giant learned to swim, or he did not.'],
    ],
  },
  {
    id: 'isle_salt', name: 'The Saltbones',
    desc: 'White salt pans full of old shipwrecks. There has been no rain here since the ships were young.',
    fams: {
      dryfleet: { dmg: 'shadow', pack: 'undead', placeDesc: 'A warship stands upright in the salt, all sails set, ten miles from water.', bossFlavor: 'Still waiting for the tide. It has been waiting since before your kingdom.', mons: [
        ['Salted Sailor', 'tank', 'shadow', 'Kept fresh for three hundred years. Not in the head.'], ['Dry Drowned', 'avg', 'shadow', 'Drowned in salt. Asks everyone for water.'],
        ['Walking Figurehead', 'tank', 'arcane', 'A wooden lady with a wooden smile and a real axe.', null], ['Hold Rat Swarm', 'glass', 'poison', 'They did leave the sinking ship. Then it did not sink.', 'vermin'], ['Bell-Watch Skeleton', 'glass', 'shadow', 'Rings every half hour. You will not like the full one.']] },
      brine: { dmg: 'frost', pack: null, placeDesc: 'White ground that crunches like snow and burns like fire.', bossFlavor: 'The sea dried up. This is what was at the bottom.', mons: [
        ['Pan Golem', 'tank', 'physical', 'Salt, stacked up and annoyed.'], ['Salt Devil', 'glass', 'arcane', 'A white whirl that takes the water out of you.'],
        ['Prism Scorpion', 'avg', 'poison', 'You can see through it. That is why you did not.', 'vermin'], ['Evaporated Man', 'glass', 'shadow', 'Only the shape is left, and the thirst.', 'undead'], ['Brine Walker', 'tank', 'frost', 'Leaves wet footprints that never dry.']] },
      pickers: { dmg: 'physical', pack: 'outlaw', placeDesc: 'Ropes, saws and a pile of sorted nails. Somebody takes the ships apart.', bossFlavor: 'Owns nine hundred ships and not one of them floats.', mons: [
        ['Wreck Picker', 'avg', 'physical', 'Takes the nails first, then the wood, then you.'], ['Keel Vulture', 'glass', 'shadow', 'Has learned that following pickers pays.', 'flock'],
        ['Sailcloth Nomad', 'glass', 'physical', 'Lives in a tent made of a flag nobody remembers.'], ['Rust Jackal', 'glass', 'poison', 'Its bite is a week of fever.', 'canine'], ['Anchor Swinger', 'tank', 'physical', 'Found an anchor. Found a use for it.']] },
    },
    lands: [
      ['Whitepan', -38.22, 10.43, 45, 'desert', 'brine', 'The White Pan', 'The Lady of the Pan', 'So flat and so bright that people walk in circles until they stop.'],
      ['Brineback', -38.39, 8.69, 47, 'coast', 'brine', 'The Brine Wells', 'Old Crust', 'The last wet place on the island. Everything comes here to drink, or to wait for those who do.'],
      ['Keelgrave', -39.78, 14.17, 48, 'ash', 'dryfleet', 'The Row of Keels', 'Admiral Dust', 'Thirty keels stand in a row like ribs. The crews lie where they fell and get up when you pass.'],
      ['Saltlick', -36.64, 8.61, 50, 'desert', 'pickers', 'The Sorting Yard', 'Nine-Hundred-Ships Hesper', "A town of wreck pickers, built from other people's cabins."],
      ['Ribcage Reef', -31.39, 9.95, 52, 'coast', 'dryfleet', 'The Ribs', 'The Boatswain Without a Boat', 'A reef that caught a ship every winter for a hundred winters and never gave one back.'],
      ['Thirst', -42, 11.45, 53, 'ash', 'pickers', "The Water Seller's Camp", 'The Water Seller', 'One cup of water costs one ship. People have paid.'],
      ['The Dry Fleet', -38.12, 12.18, 55, 'desert', 'dryfleet', 'The Flagship', 'The Tide That Never Came', 'A whole war fleet, at anchor in the desert, waiting for the order to sail.'],
    ],
  },
  {
    id: 'isle_floes', name: 'The Long Floes',
    desc: 'Ice that drifts. Seal hunters live on it, and something lives under it.',
    fams: {
      hunters: { dmg: 'physical', pack: 'outlaw', placeDesc: 'Snow houses, racks of dried fish, dogs that have seen you already.', bossFlavor: 'Has eaten everything that swims. Is getting bored.', mons: [
        ['Floe Hunter', 'avg', 'physical', 'Waits a whole day beside one hole. You are easier.'], ['Harpoon Widow', 'glass', 'physical', 'The whale took her husband. She takes everything else.'],
        ['Blubber Thief', 'glass', 'poison', 'You smell him first. It does not help.'], ['White Sled Hound', 'glass', 'frost', 'Runs all day, bites all night.', 'canine'], ['Ice-Hut Matron', 'tank', 'physical', 'Tea first. Then the axe.']] },
      under: { dmg: 'frost', pack: null, placeDesc: 'Black water in a round hole. The edge has teeth marks.', bossFlavor: 'The ice is thin here because it breathes on it from below.', mons: [
        ['Under-Ice Shape', 'glass', 'shadow', 'It swims below you, foot against foot.'], ['Tusked Floe Bull', 'tank', 'physical', 'Two tons, two tusks, one idea.'],
        ['Floe Bear', 'tank', 'physical', 'White, patient and always a little hungry.'], ['Rime Eel', 'glass', 'frost', 'Touch it and your hand stays there.', 'vermin'], ['Bell-Voiced Seal', 'avg', 'arcane', 'Sings sailors through the ice.', null]] },
      icebound: { dmg: 'frost', pack: 'undead', placeDesc: 'A ship in the ice, a table laid for twelve, eleven guests.', bossFlavor: 'They looked for the end of the ice and became part of it.', mons: [
        ['Ice-Locked Explorer', 'avg', 'frost', 'His map ends here. So did he.'], ['Icebound Reaver', 'tank', 'physical', 'Frozen in mid-swing. The swing is not over.'],
        ['Whiteout Spirit', 'glass', 'frost', 'The snow has a face, and then it is behind you.'], ['Cold Lantern', 'glass', 'arcane', 'A blue light that warms nothing.', null], ['Frozen Deckhand', 'glass', 'shadow', 'Went out to look. Has looked ever since.']] },
    },
    lands: [
      ['Slow Floe', -27.19, -41, 55, 'ice', 'hunters', 'The Winter Camp', 'Grandfather Harpoon', 'It drifts one mile a year. The hunters say that this is fast enough.'],
      ['Seal Parliament', -27.33, -39.26, 56, 'ice', 'under', 'The Parliament', 'The Speaker', 'Four thousand seals who all talk at once. Nobody has ever left with a decision.'],
      ['Kettle Floe', -28.87, -41.49, 58, 'coast', 'hunters', 'The Kettle', 'Mother Blubber', 'A warm spring under the ice. The only bath within a hundred miles, and the queue is armed.'],
      ['Thin Ice', -30.47, -42.19, 59, 'ice', 'under', 'The Thin Middle', 'What Knocks From Below', 'You can see the bottom of the sea through it. The bottom can see you.'],
      ['The Drifting Acre', -23.68, -44.72, 61, 'ice', 'icebound', 'The Laid Table', 'Captain Eleven', 'One field of snow, one flag, one ship with the kettle still on the stove.'],
      ['Blue Hollow', -19.05, -42.02, 62, 'coast', 'icebound', 'The Blue Hall', 'The Lantern Bearer', "A cave of blue ice where every sound comes back in somebody else's voice."],
      ['Breath Hole', -22.97, -36.78, 64, 'ice', 'under', 'The Breath', 'The Long Breath', 'Every hour the hole sighs, and the snow around it melts a little.'],
      ['The Long White', -24.69, -36.47, 65, 'ice', 'icebound', 'The Last Tent', 'The Third Expedition', 'White in front, white behind. Three expeditions came to measure it. It measured them.'],
    ],
  },
  {
    id: 'isle_teeth', name: 'The Storm Teeth',
    desc: 'Black rocks with lightning over them, day and night. From far away they look like a jaw. From near too.',
    fams: {
      sky: { dmg: 'lightning', pack: null, placeDesc: 'Black glass where the lightning struck, and it is about to again.', bossFlavor: 'The storm has a middle, and the middle has eyes.', mons: [
        ['Ball Lightning', 'glass', 'lightning', 'Rolls slowly towards you, humming.'], ['Black Petrel', 'glass', 'lightning', 'Where it flies, the weather follows.', 'flock'],
        ['Anvil Cloud', 'tank', 'lightning', 'A cloud that has come down to have a word.'], ['Rod Golem', 'tank', 'lightning', 'Built to catch lightning. It has caught plenty.'], ['Static Eel', 'glass', 'lightning', 'Lives in puddles. There are many puddles.', 'vermin']] },
      cult: { dmg: 'lightning', pack: 'outlaw', placeDesc: 'Copper kites on long wires. People stand under them and smile.', bossFlavor: 'Was struck nine times and thanked the sky for each.', mons: [
        ['Kite Priest', 'glass', 'lightning', 'Flies his prayers on a copper wire.'], ['Twice-Struck Saint', 'avg', 'lightning', 'Walks in smoking shoes and forgives everyone.'],
        ['Copper Nun', 'tank', 'lightning', 'Armour, habit and lightning rod in one.'], ['Thunder Drummer', 'glass', 'physical', 'Answers every thunder. Sometimes he asks first.'], ['Kiteless Novice', 'glass', 'arcane', 'Lost the kite. Holds the wire in his teeth.']] },
      jaws: { dmg: 'physical', pack: null, placeDesc: 'A ledge full of bones. The big ones are ships.', bossFlavor: 'The Teeth are not the dangerous part of the mouth.', mons: [
        ['Surf Hydra', 'tank', 'poison', 'Five heads and one stomach. They argue.'], ['Spray Wyvern', 'avg', 'frost', 'Dives through the wave you were just watching.'],
        ['Ship-Cracker', 'tank', 'physical', 'A claw as long as a mast.', 'vermin'], ['Black Cormorant', 'glass', 'shadow', 'Dries its wings on the gallows of the sky.', 'flock'], ['Fang Drake', 'avg', 'lightning', 'Young, small and already the size of a barn.']] },
    },
    lands: [
      ['First Fang', 31.25, -42.59, 60, 'storm', 'sky', 'The Struck Rock', 'The Finger of the Sky', 'The rock splits every wave that comes from the south. It has split a few ships as well.'],
      ['Rodholm', 29.68, -41.83, 61, 'mountain', 'cult', 'The Field of Rods', 'Sister Ninefold', 'Four hundred copper rods on one hill. The monks plant a new one for every soul who understood.'],
      ['Wailing Fang', 32.92, -43.12, 63, 'coast', 'jaws', 'The Hollow Tooth', 'The Hollow Howl', 'The wind goes in at the bottom and comes out at the top as a voice. It knows some words.'],
      ['The Broken Tooth', 24.77, -40.69, 64, 'storm', 'jaws', 'The Splinters', 'The Ship-Eater', 'It broke off on something bigger. Nobody has found the something.'],
      ['Kiteless Rock', 24.3, -39, 66, 'mountain', 'cult', 'The Burnt Chapel', 'The Abbot of Sparks', 'The chapel has no roof. That is the point of it.'],
      ['Thunder Molar', 28.99, -43.44, 67, 'coast', 'sky', 'The Grinding Bay', 'Old Grumble', 'Broad, black and always working. Stones go in, sand comes out.'],
      ['The Wet Gum', 26, -39.4, 69, 'storm', 'sky', 'The Thousand Puddles', 'The Storm That Stayed', 'The storm came here for one night, eighty years ago. It liked it.'],
      ['The Black Bite', 27.48, -44.33, 70, 'mountain', 'jaws', 'The Back of the Mouth', 'The Tongue', 'The last tooth. Behind it there is only deep water, and far away, very faintly, something that chews.'],
    ],
  },
];

/** The six port cities. Each stands in a land that is on the map today: that land keeps its name, its hunting place and its monsters. */
export const PORTS = [
  { id: 'kaldhavn', name: 'Kaldhavn', side: 'kaldmark', land: 'kl_kald_glaciers', desc: 'The ice breaks twice a day in this harbour, by hand. The people of Kaldhavn sing while they do it, and the ships come in between two verses.' },
  { id: 'bellquay', name: 'Bellquay', side: 'duskmere', land: 'kl_mournblight', desc: 'A grey quay in the fog, with a bell for every ship that ever left it. When one comes home, its bell is allowed to be silent again.' },
  { id: 'lionhaven', name: 'Lionhaven', side: 'sunreach', land: 'kl_goldshard', desc: 'Two stone lions guard the harbour mouth, polished to gold by the hands of sailors. One of them has started to look worried.' },
  { id: 'cindermouth', name: 'Cindermouth', side: 'varnholt', land: 'cinder_fields', desc: 'The warmest harbour in the world: the quays stand on old lava, and the shipwrights bend their planks over the cracks.' },
  { id: 'mosshithe', name: 'Mosshithe', side: 'sylvarran', land: 'kl_bracken_old_groves', desc: 'The masts here still have leaves in spring. The wood wardens choose each tree, ask it twice, and only then call the shipwright.' },
  { id: 'bannerhaven', name: 'Bannerhaven', side: 'valdremar', land: 'kl_holy_shrines', desc: 'A harbour like a cathedral, with a hundred banners over the water. Every ship is blessed before it sails, and taxed before it is blessed.' },
];
