// v0.38.8: which picture the beasts of Worldsend have. Like whaleart.ts: every one of them is listed, because "The Cork" says too little.
// tests/unit/whaleart.test.ts checks the list against scripts/worldsend/fauna.mjs.
const BY_PICTURE: Record<string, string> = {
  giant: "Chain Titan|Titan's Left Hand|Knee-High Titan|Slack Titan|Old Hold-On|The Broken Thumb|The One Who Walks Round|He Who Is the Peg|The Shaker|The Bitten Finger|The One in Irons|The One Who Holds Two|The Kneeling One|The Shoulder|The One Who Keeps Time|The Anchor's Friend|The Relief That Never Came|The Widower|The Last Titan",
  construct: "The Rusted One|The Ringer|Hollow Pillar|House That Left|Loose Staircase|The Parsonage|The Mill on Its Toes|The House That Turned Round|The Town Hall|The Shutters|The Village Itself|The Fortress on Foot|The Miller's House|The Coaching Inn|The Ten-Ton Rivet|The Hammer Nobody Holds",
  reptile: 'Edge Drake|Cloud-Swallower|Thunderneck|The One Eye Open|The Cloud with Teeth|The Shadow Over the Gap|The Gargoyle|The Wall with Wings|The Dragon on the Thread',
  serpent: 'Ropewalker Wyrm|Mist Eel|The Knot That Breathes|The Loop Itself|The Wyrm on the Line|The End of the Ball|The Cork|The Carpenter Worm|Quarry Worm',
  ice: 'The Icicle That Yawned|The Wave That Stayed',
  bird: "Edge Swift|Mast-Nester|Rim Vulture|Anvil Albatross|Lodestone Crane|Rope Tit|The Bird on the Bollard|The Mother of Masts|The Turner of the Handle|The One That Never Lands|The Kite|The Choirmaster|The One on the Rail|The Stone That Dives|The Bird in the Rings|The Fisher at the World's End|The One Who Has Seen It|She Who Sits on the Egg",
  horror: 'Stone-Eater|She Who Eats the Heap|The Last Bite|The Weight|The Step That Was There|The Mouth in the Marsh|Star from Below|Thing That Looks Up|The Face under the Floor|The One Who Opens It|The Night Below|The One Who Waves|The Lodger Below|What Is Behind It|The Smooth Stone',
  boar: 'Pebble Sow',
  ooze: 'Acid Tongue|The Tongue over the Lip|The Thing in the Bilge',
  swarm: 'Gravel Tick|Rust Mite|Spray Leech|Crack Louse',
  beetle: 'The Nibbler|The Crumb Collector|The Whetstone|The Picker',
  fish: 'Upstream Pike|Falls-Climber|The One at the Sill|The Pike in the Rain|The Doorman of the Falls|The One That Climbs|The Drop After the Last|The Grinder',
  undead: 'Drowned Bell-Ringer|Overboard Crew|Climber Without a Rope|The Stroke Oar|The Hand over the Edge|The Sailor at the Other End|The Captain, Dripping|The Man in the Barrel|The Man Who Had Had Enough of the Sea|Floorless One|The Downward Hand',
  ghost: 'Man Who Looked Down|Empty Boot|Turned-Back Wind|Hat-Taker|Draught|The First One Over|The Sound of the Stone|The One Who Went Round Again|The Sleepwalker|The One Who Knows How It Ends|The Wind That Cannot Get By|The Push|The Lowest Note|The Cradle Hand|The Broom|The Afternoon Breeze|The Echo|The Knock|The Groaner',
  caster: 'Cartographer of the Drop|Lullaby Storm|The Voice of the Falls|The Mistress of the Eleven Thousandth',
  storm: 'Weathercock King|The Slap|The One That Got Away|The Gust|The Whip',
  fire: 'Clinker Imp|Chimney Stalker|The House with a Fever|The Tongs|Slag Porter',
  soldier: "Link-Smith|Bellows Wife|Riveter|The Foreman|The Ring-Driver|The Apprentice|The Toll-Keeper's Hammer|The Tightener|The Counter of Links|The Foundling Hammer|The Gatekeeper with the Lever|The One Up the Ladder|The Smith of the Last Link",
  plant: "Holding Tree|Upside-Down Oak|Last Rosebush|Creeper Gallows|The Rope That Grew|Grandfather Knot|The Bride and Groom|The Apple Tree on One Root|The Loose Thread|The Untier|The Last Strand|The Vine with a Noose|The Reaching Oak|The Knot That Gave Up|The Gardener's Grave",
  rat: 'Root Rat',
  demon: 'Hungry Inn|Doorknocker',
  crystal: 'The Tremor|The Tenth Rainbow',
};
export const END_ART: Record<string, string> = Object.fromEntries(Object.entries(BY_PICTURE).flatMap(([art, names]) => names.split('|').map((n) => [n, art])));
