// The Sunless Coast, the land for levels 81 to 90 (scripts/sunless/gen.mjs turns this into rows). Every place is named by hand.
//
// The sun has never risen here. The people of the bay say it did, once, and that something was waiting for it.
// n in LANDS is the number of its point in FAR_LANDS (src/lib/farlands.ts), so the map keeps its shape.
//
//   FAMS       who lives there. dmg: the lord's damage type; placeDesc; bossFlavor; giants [name, tank|glass|avg, damage type, tricks, traits, moves, flavor];
//              vermin [name, damage type, flavor]: small, quick, and the only thing here a hero meets alone
//   DISTRICTS  the parts of the coast
//   LANDS      [n, name, level, terrain, family, name of its hunting place, its lord, description]
//
// Tricks: grip, blow, sweep (Whalefall), snuff (it swallows the light) and stare (the hungry eye).

export const FAMS = {
  moth: { dmg: 'fire', placeDesc: 'Grey dust lies on everything, soft as flour. It is not dust. It comes off their wings.', bossFlavor: 'It has eaten four hundred lamps, and it remembers how each of them tasted.', giants: [
    ['Lamp-Eater', 'avg', 'fire', ['snuff'], 'devour', ['burn', 'drain'], 'A moth as big as a barn. It does not want to hurt you. It wants your lantern, and you are holding it.'],
    ['Dustwing Matron', 'tank', 'poison', ['sweep', 'snuff'], 'regrowth', ['poison', 'mend'], 'One beat of her wings, and everybody coughs for a week.'],
    ['Candle Hawkmoth', 'glass', 'fire', ['stare'], 'evasive', ['flurry', 'burn'], 'It hovers in front of the brightest thing in the room. Try not to be it.'],
    ['Silk-Coffin Grub', 'tank', 'physical', ['grip'], 'shell', ['guard', 'drain'], 'It wraps what it catches and hangs it up for the children.']],
    vermin: ['Wick Weevil', 'fire', 'It gnaws candles from inside. The flame goes out, and then it looks at you.'] },
  weaver: { dmg: 'poison', placeDesc: 'Black threads run from tree to tree, and every one of them is telling somebody that you are here.', bossFlavor: 'She has been weaving one web since the first night, and she is nearly round.', giants: [
    ['Night Weaver', 'avg', 'poison', ['grip', 'snuff'], 'tenacity', ['poison', 'enfeeble'], 'She does not build her web in the dark. She builds it out of the dark.'],
    ['Loom Mother', 'tank', 'poison', ['grip', 'sweep'], 'devour', ['mend', 'poison'], 'Eight legs work the loom. The other eight hold the customer.'],
    ['Thread-Cutter', 'glass', 'physical', ['stare'], 'evasive', ['bleed', 'pierce'], 'It decides when a thread is long enough. It has never yet given anybody a bit more.'],
    ['Ceiling Widow', 'avg', 'shadow', ['blow'], 'phasing', ['hex', 'daze'], 'You look left. You look right. Nobody ever looks up.']],
    vermin: ['Bobbin Spider', 'poison', 'It runs up your leg with a thread in its mouth and down the other one without.'] },
  crow: { dmg: 'shadow', placeDesc: 'Small lights sit in the high nests: a ring, a lantern, half a window, somebody\'s eye.', bossFlavor: 'It stole the light out of a lighthouse once, with the keeper still polishing it.', giants: [
    ['Gleam-Thief', 'glass', 'shadow', ['stare'], 'evasive', ['steal', 'flurry'], 'It takes the shiny thing first, and then whatever the shiny thing was attached to.'],
    ['Parliament of Rooks', 'avg', 'shadow', ['sweep', 'snuff'], 'frenzy', ['silence', 'flurry'], 'Two hundred rooks in one coat. They vote on you, and it is never close.'],
    ['Gibbet Raven', 'avg', 'physical', ['grip', 'blow'], 'thorns', ['bleed', 'daze'], 'It picks you up, looks at you from both sides, and drops you where the others are lying.'],
    ['Soot Condor', 'tank', 'fire', ['blow', 'sweep'], 'tenacity', ['sunder', 'burn'], 'It sleeps in the chimneys of dead towns. It has taken their shape.']],
    vermin: ['Button Jackdaw', 'shadow', 'You had six buttons this morning.'] },
  unlit: { dmg: 'frost', placeDesc: 'Houses in a row, tables laid, and not one lamp. Somebody inside gets up when you pass.', bossFlavor: 'He was the last one with a light, and he blew it out himself, to see what the others saw.', giants: [
    ['Unlit Watchman', 'tank', 'frost', ['blow', 'snuff'], 'shell', ['guard', 'enfeeble'], 'He still walks his round and still calls the hour. It is always the same hour.'],
    ['Widow Without a Window', 'glass', 'shadow', ['snuff'], 'phasing', ['hex', 'silence'], 'She asks for a light, politely. Then she asks again.'],
    ['Lampless Host', 'avg', 'frost', ['sweep'], 'regrowth', ['drain', 'flurry'], 'A whole village that decided to save oil. They hold hands so that nobody gets lost.'],
    ['Blind Bailiff', 'avg', 'physical', ['grip', 'stare'], 'tenacity', ['sunder', 'silence'], 'He cannot see who owes what. He has found a way to be fair: everybody owes everything.']],
    vermin: ['Unlit Child', 'frost', 'It wants to play. It has forgotten all the games in which somebody goes home.'] },
  wick: { dmg: 'fire', placeDesc: 'White wax runs down the rocks in long folds, warm to the hand, and it closes behind you.', bossFlavor: 'It has been burning since the first night, and it is afraid of only one thing: the end of the string.', giants: [
    ['Tallow Giant', 'tank', 'fire', ['grip', 'blow'], 'regrowth', ['burn', 'mend'], 'Made of ten thousand candle ends. Knock a piece off, and it lights it and puts it back.'],
    ['Wax Bride', 'glass', 'fire', ['stare'], 'martyr', ['burn', 'silence'], 'Her veil is on fire. She has not noticed, or she likes it.'],
    ['Chandler of Small Hours', 'avg', 'arcane', ['snuff', 'grip'], 'tenacity', ['mana_burn', 'burn'], 'He dips people. Twice for a thin candle, nine times for a good one.'],
    ['Drip Hound', 'avg', 'fire', ['sweep'], 'frenzy', ['burn', 'bleed'], 'It leaves white footprints, and they are still soft, so it is close.']],
    vermin: ['Snuffling', 'fire', 'A stub of candle with four legs and a grudge.'] },
  lure: { dmg: 'lightning', placeDesc: 'Friendly little lights hang over the wet sand, one here and one there, exactly as far apart as teeth.', bossFlavor: 'Ships used to steer by its light. It never had to learn how to hunt.', giants: [
    ['Shore Angler', 'avg', 'lightning', ['grip'], 'devour', ['drain', 'daze'], 'You see a lantern on the beach and somebody waving. Nobody is waving.'],
    ['Beacon Whelk', 'tank', 'arcane', ['stare', 'snuff'], 'shell', ['guard', 'mana_burn'], 'A shell as tall as a tower with a light on top. The light turns round. It has found you.'],
    ['Glass Jelly', 'glass', 'lightning', ['sweep'], 'phasing', ['daze', 'poison'], 'It is hard to see, which is a pity, because it is everywhere.'],
    ['Wreck-Bell Eel', 'avg', 'physical', ['blow', 'grip'], 'thorns', ['daze', 'pierce'], 'It wears the bell of the last ship it brought in. Listen: that is not a harbour.']],
    vermin: ['Spark Shrimp', 'lightning', 'It claps once, and you smell your own hair.'] },
  star: { dmg: 'arcane', placeDesc: 'Holes as round as plates have been burnt into the rock. At the bottom of each something is still ticking.', bossFlavor: 'It hung over this coast for as long as there was a coast. Then it came down to see why nobody made wishes any more.', giants: [
    ['Fallen Star', 'glass', 'arcane', ['blow'], 'thorns', ['burn', 'daze'], 'You may make a wish. It has made one too.'],
    ['Constellation Hunter', 'avg', 'arcane', ['stare', 'grip'], 'evasive', ['pierce', 'hex'], 'Seven points of light with a bow. Connect them quickly.'],
    ['Night-Sky Bear', 'tank', 'frost', ['blow', 'sweep'], 'tenacity', ['enfeeble', 'daze'], 'It is not black. It is far away, and it is standing right in front of you.'],
    ['Comet Hag', 'avg', 'fire', ['sweep', 'stare'], 'frenzy', ['burn', 'flurry'], 'She comes round once in seventy years, and she is always angry about something from last time.']],
    vermin: ['Stray Spark', 'arcane', 'A very small star. It thinks that it is a large one.'] },
  bloom: { dmg: 'poison', placeDesc: 'Flowers as wide as cartwheels, all white, all open. They turn their heads when you walk by.', bossFlavor: 'It has never seen the sun. It has heard about it, and it did not like what it heard.', giants: [
    ['Moonless Rose', 'avg', 'poison', ['grip'], 'thorns', ['bleed', 'poison'], 'It smells of home. Whose home, it does not say.'],
    ['Nightlily Choir', 'glass', 'arcane', ['snuff', 'stare'], 'regrowth', ['silence', 'mend'], 'They open their mouths together, and the light goes in.'],
    ['Mandrake Bailey', 'tank', 'physical', ['blow', 'grip'], 'shell', ['guard', 'daze'], 'A root that grew into a castle. The screaming comes from the cellar.'],
    ['Pale Gardener', 'avg', 'shadow', ['blow'], 'devour', ['hex', 'mend'], 'He plants what he finds, feet first, and waters it every evening.']],
    vermin: ['Creeping Bulb', 'poison', 'It has rolled a long way to be planted, and you look like good soil.'] },
  owl: { dmg: 'physical', placeDesc: 'It is quiet here in the way it is quiet when somebody large is holding their breath.', bossFlavor: 'It has seen you since you landed. It wanted to know what you would do.', giants: [
    ['Hollow Owl', 'glass', 'physical', ['stare'], 'evasive', ['pierce', 'bleed'], 'Its eyes are as big as windows, and there is a small you in both of them.'],
    ['Barn-Wide Bat', 'avg', 'shadow', ['sweep'], 'devour', ['drain', 'flurry'], 'It shouts at you and listens to where you are. You cannot hear the shout. Your teeth can.'],
    ['Velvet Panther', 'avg', 'physical', ['grip', 'stare'], 'phasing', ['bleed', 'pierce'], 'The last thing you will hear is somebody telling you that it is probably the wind.'],
    ['Mole King', 'tank', 'physical', ['blow', 'sweep'], 'tenacity', ['sunder', 'rally'], 'He has never missed the sun. He says that it was always overrated.']],
    vermin: ['Ear-Bat', 'physical', 'It lives in ears. It is not particular about who is using them.'] },
  miner: { dmg: 'physical', placeDesc: 'Gloomsilver shines the wrong way round: the vein is the darkest line on the wall.', bossFlavor: 'It dug for the sun, straight down. It has reached something, and it has not said what.', giants: [
    ['Gloomsilver Golem', 'tank', 'physical', ['blow', 'stare'], 'shell', ['guard', 'sunder'], 'It swallows a little of every light that touches it. It has been saving up.'],
    ['Lightless Digger', 'avg', 'physical', ['sweep'], 'frenzy', ['sunder', 'flurry'], 'His lamp went out in the third week. He says that he works better without.'],
    ['Eclipse Stone', 'glass', 'arcane', ['snuff', 'blow'], 'thorns', ['mana_burn', 'barrier'], 'A round black stone with a thin ring of fire. It rolls in front of things.'],
    ['Cave-In', 'tank', 'physical', ['grip', 'sweep'], 'regrowth', ['daze', 'enfeeble'], 'It used to be a roof. It became curious.']],
    vermin: ['Shaft Louse', 'physical', 'Miners keep one in a box, because it stops moving when the air is bad. This one has not stopped.'] },
  sunsick: { dmg: 'fire', placeDesc: 'It is warm here. Nobody can say where it comes from, and nobody who went to look has come back to say.', bossFlavor: 'It went to look for the sun and found it, inside her, and it has stood here ever since, burning, and telling everybody.', giants: [
    ['Sunsick Pilgrim', 'avg', 'fire', ['stare', 'blow'], 'martyr', ['burn', 'silence'], 'He looked straight at it. It is still in his eyes, and he would like to show you.'],
    ['Noon-Eater', 'tank', 'fire', ['snuff', 'grip'], 'devour', ['drain', 'burn'], 'She ate the sun. This one licked the plate.'],
    ['Burnt Shadow', 'glass', 'shadow', ['sweep', 'snuff'], 'phasing', ['hex', 'burn'], 'It is all that is left on the wall. It has come off the wall.'],
    ['Daybreak Bull', 'avg', 'fire', ['blow', 'sweep'], 'frenzy', ['burn', 'daze'], 'Every morning it charges at the horizon, and every morning the horizon wins.']],
    vermin: ['Cinder Gnat', 'fire', 'A summer evening, one at a time.'] },
};

export const DISTRICTS = [
  { id: 'bay', name: 'The Bay of Lamps', lands: [
    [0, 'Wick\'s End', 81, 'coast', 'wick', 'The Wax Rocks', 'The First Candle', 'The end of the bay, and the only harbour of the Sunless Coast. Its lamps have never gone out. People here do not say "good morning".'],
    [39, 'The Oil Quay', 81, 'coast', 'lure', 'The Shining Sand', 'The Friendly Light', 'Barrels are rolled ashore here by lantern light. Count the lanterns before you go near.'],
    [40, 'Lamplighters\' Rest', 81, 'meadow', 'moth', 'The Dusty Meadow', 'Old Four-Hundred', 'Every lamplighter of the coast is buried here, with a lamp each. The moths come on Sundays.'],
    [25, 'Westlight', 81, 'coast', 'lure', 'The Wrong Beacon', 'The Other Lighthouse', 'There is one lighthouse on this side of the bay. You will see two.'],
    [26, 'Eastlight', 81, 'coast', 'crow', 'The Stolen Lens', 'The Keeper\'s Bird', 'The lighthouse is still standing, and it is dark, and there is a nest where the light was.'],
    [38, 'Lanternfold', 82, 'highland', 'owl', 'The Sheepless Fold', 'The Shepherd\'s Mistake', 'The sheep here wear bells and small lamps. Follow the bells. Do not follow the one without a bell.'],
    [41, 'Matchgirl Heath', 82, 'wither', 'unlit', 'The Cold Doorsteps', 'The Girl with One Match', 'She sold matches at every door. Nobody bought any. She has one left.'],
    [14, 'Low Glim', 82, 'coast', 'lure', 'The Glimmering Flats', 'Uncle Lantern', 'At low tide the sand glows. It glows more where somebody has just stopped walking.'],
    [15, 'Tarry-a-While', 82, 'coast', 'unlit', 'The Waiting Room', 'The Man Who Stayed for One More', 'An inn for people whose ship is late. The ship is two hundred years late.'],
    [5, 'Gutterflame', 82, 'coast', 'wick', 'The Guttering Rocks', 'The Long Drip', 'A row of rocks that burn a little at the top. They are not rocks, and they are nearly burnt down.'],
    [6, 'Shutter Point', 82, 'coast', 'crow', 'The Closed Shutters', 'The Tapping', 'People here sleep with the shutters nailed shut. Something taps on them every night, very gently, and it knows all the names.'],
    [24, 'Smokewell', 82, 'fen', 'moth', 'The Smoke Pits', 'The Grey Aunt', 'The village burned wet leaves to keep the moths away. The moths have come to like it.'],
    [27, 'Trimwick', 82, 'meadow', 'wick', 'The Trimmers\' Yard', 'The One They Did Not Trim', 'A guild of wick-trimmers had its hall here. They were careful people. They forgot one.'],
  ] },
  { id: 'west', name: 'The West Horn', lands: [
    [4, 'Bellwether', 83, 'coast', 'lure', 'The Ringing Shoals', 'The Harbour That Is Not', 'You hear the bells of a harbour from the sea. Twelve ships have found it.'],
    [3, 'The Hush', 83, 'coast', 'owl', 'The Quiet Dunes', 'The Held One', 'Even the surf is quiet here. You will notice that you are walking on your toes.'],
    [2, 'Hornlight', 84, 'coast', 'star', 'The Burnt Beach', 'The Wish That Came Down', 'A star fell on the tip of the horn. It is still lying there, and it is in a mood.'],
    [1, 'Westernmost Lamp', 84, 'coast', 'unlit', 'The Last Post', 'The Lamplighter of the West', 'One lamp stands at the end of the horn. The man who lit it had the longest walk of all, and one night he did not see the point.'],
    [10, 'Cold Hearths', 84, 'highland', 'unlit', 'The Empty Street', 'The Mayor of Nobody', 'Forty houses. In every one of them the fire is laid, the kettle is full, and the matches are on the shelf.'],
    [11, 'Rookery Down', 83, 'highland', 'crow', 'The Voting Trees', 'Mister Speaker', 'The rooks sit in the trees in two long rows, and one of them stands up when you come in.'],
    [12, 'The Quilt', 83, 'meadow', 'bloom', 'The White Beds', 'The Sleeper under the Quilt', 'White flowers from hedge to hedge, soft and thick. People lie down in them. It is only for a moment.'],
    [13, 'Widow\'s Pane', 82, 'highland', 'unlit', 'The Dark Windows', 'The Face Behind the Glass', 'One big window stands on a hill, without a house. Breathe on it, and somebody on the other side wipes it off.'],
    [20, 'Batwing Cliffs', 84, 'mountain', 'owl', 'The Upside-Down Caves', 'His Leather Majesty', 'In the caves everything hangs the wrong way up. After an hour you are not so sure any more.'],
    [21, 'Sootfall', 84, 'ash', 'crow', 'The Chimneys', 'The Sweep', 'A town burnt down here in a night, all but the chimneys. Something has moved in on top.'],
    [22, 'Blackbough', 83, 'wither', 'weaver', 'The Strung Trees', 'Grandmother Bobbin', 'The trees are black, and the threads between them are blacker. Walk where the leaves are lying. Leaves have been warned.'],
    [23, 'Mothmeadow', 82, 'meadow', 'moth', 'The Wing Field', 'The White Emperor', 'It looks as if it had snowed. It is wings, and some of them are still attached.'],
  ] },
  { id: 'east', name: 'The East Horn', lands: [
    [7, 'Saltcandle', 83, 'coast', 'wick', 'The Salt Candles', 'The Candle That Walked into the Sea', 'The sea leaves salt here, and the wax holds it together. In some light it looks like a cathedral. There is no light.'],
    [8, 'The Starpits', 84, 'coast', 'star', 'The Round Holes', 'The Seven Sisters\' Brother', 'Seven craters in a row, and an eighth one, a little apart, that nobody counts. It minds.'],
    [9, 'Easternmost Lamp', 84, 'coast', 'moth', 'The Broken Lamp', 'The Lamp Inside It', 'The lamp at the end of the horn is gone. You can still see it shine, in there, when it opens its mouth.'],
    [16, 'Gullet Sands', 83, 'coast', 'lure', 'The Row of Lights', 'The Smile', 'A row of small lamps along the beach, in a curve. A second row, above it. You are standing on the tongue.'],
    [17, 'Tick Hollow', 83, 'highland', 'star', 'The Ticking Hole', 'The Clock from the Sky', 'It fell down one night and it has been ticking since. It is slower than it was last year.'],
    [18, 'Glasshouse', 83, 'crystal', 'bloom', 'The Broken Panes', 'The Under-Gardener', 'Somebody built a house of glass here to grow oranges. The glass is on the floor now. The plants did not need it.'],
    [19, 'Ravenstair', 84, 'mountain', 'crow', 'The Nine Hundred Steps', 'The Bird at the Top', 'Nine hundred steps go up to a small stone chair. Whoever sits in it is brought food. It is not always food for people.'],
    [28, 'Fathom Lane', 83, 'fog', 'unlit', 'The Lane', 'The Tax Collector', 'A lane between two high walls. You can hear feet on the other side, and they stop when you stop.'],
    [29, 'Hangman\'s Lantern', 83, 'wither', 'crow', 'The Lantern Tree', 'The One Who Pays the Bird', 'A lantern hangs from a dead tree, and something heavy hangs from the lantern. It is the lantern that is swinging.'],
    [30, 'Bramblecourt', 84, 'meadow', 'bloom', 'The Rose Court', 'The Judge in the Hedge', 'The roses have grown into a hall with a high seat at the end. You are late.'],
    [31, 'The Eyrie', 84, 'mountain', 'owl', 'The Pellet Field', 'She Who Turns Her Head', 'White stones lie around on the ground, neat and round. If you break one open, you find a boot.'],
  ] },
  { id: 'streets', name: 'The Unlit City', lands: [
    [55, 'Lampgate', 82, 'highland', 'unlit', 'The Gate of Lamps', 'The Gatekeeper in the Dark', 'Two thousand lamps hung on this gate. Then one winter oil was dear, and they took down one.'],
    [56, 'Saving Street', 83, 'highland', 'unlit', 'The Saved Lamps', 'Alderman Thrift', 'The richest street of the city. They saved the most. The lamps are still in the cellars, full of oil, wrapped in cloth.'],
    [54, 'Ropewalk', 84, 'highland', 'weaver', 'The Long Shed', 'The Ropemaker\'s Wife', 'A shed a mile long in which ropes were turned. The ropes are still being turned. They are very fine now.'],
    [57, 'The Dark Market', 84, 'highland', 'unlit', 'The Silent Stalls', 'The Weigher', 'The market is open. Nobody shouts. You feel a hand turning over your own, to see whether it is fresh.'],
    [53, 'Curfew', 85, 'highland', 'owl', 'The Bell Roofs', 'The Roof Cat', 'When the bell rings, everybody must be at home. Nobody has rung the bell. It has been ringing for an hour.'],
    [58, 'Candlemas', 85, 'cavern', 'wick', 'The Candle Chapel', 'The Bishop of Wax', 'They tried to make up for it. They lit all the candles they had, at once, in one church, and shut the door.'],
  ] },
  { id: 'moths', name: 'The Moth Woods', lands: [
    [37, 'Dustfall', 84, 'fungal', 'moth', 'The Soft Glade', 'The Dust That Got Up', 'It comes down slowly, day and night, and it covers your tracks before you have made the next one.'],
    [36, 'Silkhollow', 85, 'cavern', 'moth', 'The Hanging Beds', 'The Nurse', 'White bundles hang from the roof, from small ones to very large ones. They rock a little. Do not sing.'],
    [35, 'Cocoon Row', 85, 'highland', 'moth', 'The White Houses', 'The Tenant', 'From far away it looks like a street of white houses. All the doors open from inside, and they open once.'],
    [34, 'The Flutter', 85, 'storm', 'moth', 'The Wind of Wings', 'The Wind Itself', 'There is no wind on the Sunless Coast. This is something else, and it has turned round.'],
    [33, 'Lampgrave', 86, 'ash', 'moth', 'The Heap', 'The Glutton', 'All the lamps that they ever carried off lie here on a heap as high as a hill. On top one is still burning, and nobody has asked why.'],
    [32, 'Pinned', 86, 'coast', 'star', 'The Needles', 'The Collector', 'Somebody has nailed moths to the rock with iron needles, wings spread, in order of size. The last needle is empty.'],
    [52, 'Umbrel', 84, 'fungal', 'bloom', 'The Black Umbrellas', 'The Undertaker\'s Flower', 'Mushrooms as tall as trees, with their hats down over their faces, as if at a funeral. You wonder whose.'],
    [51, 'Threadneedle', 85, 'wither', 'weaver', 'The Eye of the Needle', 'The Seamstress', 'The path goes through a hole in a rock. There is always a thread through it. Today it is you.'],
    [50, 'Lullaby Wood', 86, 'fungal', 'bloom', 'The Singing Beds', 'The Second Verse', 'Something hums here, low and kind. Everybody knows the first verse. Leave before the second.'],
    [49, 'The Shed Skins', 86, 'wither', 'weaver', 'The Old Coats', 'The One That Outgrew It', 'Grey spider skins hang in the branches, one next to the other, each a little larger. The last one is as big as a church.'],
    [48, 'Farther Dim', 86, 'coast', 'owl', 'The Dim Shore', 'The Eyes on the Water', 'Two round lights float on the sea and do not come nearer. They have not come nearer for eleven years. Tonight they have.'],
  ] },
  { id: 'loom', name: 'The Loom', lands: [
    [42, 'First Knot', 84, 'highland', 'weaver', 'The Great Knot', 'The Knot-Tier', 'Here the web is made fast to the ground. Do not lean on it. Do not lean on anything.'],
    [43, 'Warp', 85, 'highland', 'weaver', 'The Long Threads', 'The One Who Holds the Ends', 'Threads as thick as ropes run off into the dark, all the same way, and every one of them is tight.'],
    [44, 'Weft', 85, 'highland', 'weaver', 'The Cross Threads', 'The Shuttle', 'Something runs across here, to and fro, all night. If you lie flat, it runs over you.'],
    [45, 'The Waiting Web', 86, 'mountain', 'weaver', 'The Middle of the Web', 'The Spinner Who Is Nearly Done', 'It hangs between two mountains. It took her four thousand years. She has sat down in the middle now.'],
    [46, 'Spindlewood', 86, 'wither', 'bloom', 'The Turning Trees', 'The Pricked Finger', 'The trees turn round, very slowly, and wind up whatever touches them.'],
    [47, 'Selvage', 86, 'coast', 'lure', 'The Hem of the Night', 'The Light at the End', 'The edge of the web, where it is sewn to the sea. A small light is hanging there. It has been hung there.'],
    [59, 'Gloomwarren', 84, 'cavern', 'miner', 'The Black Vein', 'The Foreman of the Dark Shift', 'The first silver mine of the coast. In the light you cannot see the silver. So they put out the light.'],
    [60, 'Deadlamp Mine', 85, 'cavern', 'miner', 'The Seventh Level', 'The Roof', 'When the lamp goes out, the air is bad. That is the rule. The lamps went out in all the shafts on the same day.'],
    [61, 'Silverfish', 85, 'crystal', 'miner', 'The Sorting Hall', 'The Weight of It All', 'They washed the ore here. In the basins it still lies, black on black, and it is looking back.'],
    [62, 'Plumbline', 86, 'mountain', 'miner', 'The Straight Shaft', 'The Man on the Rope', 'One shaft goes straight down. They let a man down on a rope to see how deep it is. The rope is still moving.'],
    [63, 'Umberstone', 86, 'coast', 'miner', 'The Dark Quarry', 'The Block They Did Not Cut', 'The black stones of the Unlit City were cut here. One of them would not be cut. It has a very bad opinion of masons.'],
  ] },
  { id: 'westdeep', name: 'The Blackwater', lands: [
    [67, 'Inkwell', 86, 'fen', 'lure', 'The Ink Pools', 'The Pen', 'Round pools as black as ink. People came here to write down what they saw. All their letters end in the middle of a word.'],
    [66, 'Stillmere', 87, 'fen', 'lure', 'The Lake without Rings', 'The Thing That Drank the Stone', 'Throw a stone in. No splash and no rings. Wait a little. There: it has come back.'],
    [65, 'Toadlight', 87, 'fen', 'star', 'The Drowned Stars', 'The Reflection', 'The stars look up at you out of the swamp. There are no stars in the sky tonight.'],
    [64, 'Lastferry', 87, 'coast', 'unlit', 'The Ferry Steps', 'The Ferryman without a Lantern', 'A ferry goes from here. It has never been asked where to, because the ferryman puts one finger on his lips.'],
    [79, 'Mirkhaven', 88, 'coast', 'unlit', 'The Streets Below', 'The Harbourmaster Below', 'It was a harbour before the water came up. They did not move out. They only stopped coming up.'],
    [80, 'The Slow Water', 88, 'fen', 'owl', 'The Reeds', 'The Heron', 'It stands on one leg in the middle of the river, and you think that it is a dead tree. Seven people have thought so today.'],
    [81, 'Dregs', 88, 'fen', 'bloom', 'The Rotten Garden', 'The Bouquet', 'All the flowers that ever swam down the river have ended up here. They have not withered. They have come to an agreement.'],
  ] },
  { id: 'eastdeep', name: 'The Starfall', lands: [
    [74, 'Cinderfield', 86, 'ash', 'star', 'The Glowing Field', 'The Plough', 'Here they came down by the hundred, in one night, like hail. A farmer was still out.'],
    [75, 'The Dipper', 87, 'crystal', 'star', 'The Silver Bowl', 'The Hand on the Handle', 'Seven stones in the shape of a ladle, each as big as a mill. It is tipped a little more every year.'],
    [76, 'Zodiac', 87, 'mountain', 'star', 'The Twelve Rings', 'The Thirteenth Sign', 'Twelve rings of stone, twelve beasts carved in them, twelve empty places. They have gone for a walk.'],
    [77, 'Pole', 87, 'mountain', 'star', 'The Fixed Point', 'The One Everything Turns Round', 'The whole sky turns round this mountain. If you stand on it, you are the only thing that does not move. You are being looked at from all sides.'],
    [78, 'Skylight', 87, 'coast', 'crow', 'The Hole in the Night', 'The Crow That Pecked It', 'There is a small hole in the dark up there, and a thin ray falls through it, on one flat stone. A crow made that hole. It is waiting for customers.'],
    [88, 'Comet\'s Tail', 87, 'ash', 'star', 'The Long Burn', 'The Seventy-Year Guest', 'A black scar a day\'s walk long, straight as a road. She lands here every seventy years. It has been sixty-nine and a half.'],
    [89, 'Anvil of Night', 88, 'volcano', 'miner', 'The Cold Forge', 'The Smith Who Hammers Dark', 'Something is being forged here, without a fire. Every blow takes a little light out of the world.'],
    [90, 'Moonshed', 88, 'crystal', 'moth', 'The Moon Scraps', 'The Tailor of Crescents', 'Thin silver slices lie on the ground, bent like a fingernail. Somebody has been cutting pieces off the moon.'],
    [91, 'Farthest Dark', 88, 'coast', 'owl', 'The End of Seeing', 'What the Owl Is Afraid Of', 'From here on nobody has drawn a map. There is a sheet of paper, black from edge to edge, signed.'],
  ] },
  { id: 'noon', name: 'The Long Noon', lands: [
    [70, 'Warmstone', 85, 'highland', 'sunsick', 'The Warm Stones', 'The First Pilgrim', 'The stones are warm, as if the sun had just gone behind a cloud. Pilgrims sleep on them, and smile, and do not wake up.'],
    [71, 'Dialplate', 85, 'desert', 'sunsick', 'The Great Dial', 'The Shadow of the Dial', 'A sundial as wide as a town. It has a shadow. It always points at you.'],
    [72, 'Paledawn', 85, 'highland', 'sunsick', 'The False Dawn', 'The Rooster', 'Once a day the edge of the sky turns grey, and people cry. Then it turns black again. It is doing that on purpose.'],
    [69, 'Harvest Home', 86, 'meadow', 'sunsick', 'The Yellow Field', 'The Scythe in the Wheat', 'A field of yellow wheat, ripe and warm, in the middle of the night. It is always the day before the harvest.'],
    [73, 'Glare', 86, 'desert', 'sunsick', 'The White Sand', 'The Mirror', 'White sand and no shade. For the first time in your life you wish that somebody would put out the light.'],
    [68, 'Ashen Noon', 87, 'ash', 'sunsick', 'The Burnt Shadows', 'The Shadow without a Man', 'Shadows are burnt into the walls here: a woman with a basket, a dog, a man who is looking up.'],
  ] },
  { id: 'grave', name: 'Where the Sun Went Down', lands: [
    [84, 'Sunfall', 87, 'volcano', 'sunsick', 'The Glass Slope', 'The One Who Saw It', 'The ground has melted and run downhill and turned to glass. In the glass you can still see it fall.'],
    [85, 'Redhour', 87, 'volcano', 'sunsick', 'The Red Evening', 'The Evening', 'The light here is red and comes from below, and all the shadows point at the sky.'],
    [86, 'The Swallow', 88, 'cavern', 'sunsick', 'The Red Throat', 'The Taste', 'A tunnel, warm and red and wet, that goes steadily down. The walls move, a little, all the time, and they move down as well.'],
    [87, 'Crumbs', 88, 'ash', 'crow', 'The Golden Crumbs', 'The Bird That Got a Piece', 'When she ate it, crumbs fell down. They are as big as houses, and they still glow. She has told everybody that she counted them.'],
    [83, 'Halo', 89, 'desert', 'star', 'The Bright Ring', 'The Moon That Watched', 'A ring of white fire lies on the ground, a mile across, and it does not go out. Inside it nothing grows and nothing moves.'],
    [82, 'Vesper', 89, 'highland', 'wick', 'The Last Mass', 'The Choir of Small Flames', 'They hold a mass here every evening for the sun. It is always evening. They have not had a break in six thousand years.'],
    [92, 'The Empty Plate', 89, 'coast', 'moth', 'The Rim', 'The Crumb-Eater', 'A round flat stone as wide as a lake, licked clean. There is a crack in it, from a tooth.'],
    [93, 'The Sun\'s Grave', 90, 'volcano', 'sunsick', 'The Table', 'She Who Ate the Sun', 'It came up once. It came up red and new over the edge of the sea, and she was sitting here, and she had never seen anything that looked so good.'],
  ] },
];

// Where people live. The harbour is a city; the others are trade villages. All of them keep a hearth.
export const PORT = { id: 'wickhaven', name: 'Wickhaven', land: 0, desc: 'The harbour of the Sunless Coast. Ten thousand lamps hang over its streets, and each of them has a name, a birthday and somebody who gets up at night to look after it.' };
export const VILLAGES = [
  { land: 21, name: 'Snuffers\' Croft', size: 'hamlet', makes: ['fuel', 'craft'], needs: ['farm', 'drink'], desc: 'Eleven houses around one big lamp. They let it go out once, for a joke. There used to be twelve houses.' },
  { land: 30, name: 'Orange Row', size: 'hamlet', makes: ['luxury', 'herbal'], needs: ['fuel', 'timber'], desc: 'People who grow oranges by lamplight. They are small, sour and worth more than silver. The oranges, too.' },
  { land: 57, name: 'Penny Lamp', size: 'village', makes: ['craft', 'luxury'], needs: ['fuel', 'farm'], desc: 'One lit square in the middle of the Unlit City. You pay a penny to stand in the light. Everybody pays.' },
  { land: 50, name: 'Hush-a-Bye', size: 'hamlet', makes: ['herbal', 'timber'], needs: ['drink', 'luxury'], desc: 'The people here have wax in their ears and speak with their hands. They are very cheerful. They have not heard the second verse.' },
  { land: 61, name: 'Tallymark', size: 'hamlet', makes: ['mine', 'fuel'], needs: ['farm', 'drink'], desc: 'Miners who come up and make a mark on the wall. There are more marks for going down.' },
  { land: 71, name: 'Quarter to Twelve', size: 'hamlet', makes: ['craft', 'beast'], needs: ['drink', 'timber'], desc: 'A camp in the shadow of the great dial. The shadow does not move, so it is always nearly time for lunch.' },
];
