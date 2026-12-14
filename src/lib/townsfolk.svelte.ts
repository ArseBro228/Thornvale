// People of Hearthmoor you can talk to (v0.3.6).
// Conversations are pure flavor: they live in the client, cost nothing and change nothing on the server.
// Every person stands at a city spot; you have to walk there to talk. Topics can wait for an earlier topic
// (`after`) or for a hero level (`level`). Which topics a hero has heard is kept in localStorage.
//
// World notes the dialogue keeps to (keep new lines consistent). v0.22.8: one history for the whole game.
// - The Thornfall, 40 years ago: the Heartstone of the Empire of Vael cracked and the thorns came. In the Lisle
//   valley on the south coast, across the Hearth Sound, folk call that night the Waking: the river Lisle ran
//   backwards and thorns grew on every hedge, all pointing toward the Heart of the Briars below Thornspire.
//   Lord Aldric Vane, the empire's lord of the southern march, rode into the Heart to bargain and came out as
//   the Briar King. He walked south into the wild, and the wild went with him: the Thornwild. Then the
//   Sundering (six crowns) and the Accord of Ashes (Ashcross).
// - Hearthmoor is an old market town on Hearthmoor Isle. Its walls went up when the valley folk fled across
//   the Sound in every boat that would float. Named for the hearth-fire the chapel keeps. The gate shuts at
//   dusk; once, 19 years ago, it did not. The only way off the isle is the harbour; no ship comes back.
// - On the isle: Millbrook (Old Mill Road), Stonereach (the Sunken Quarry), Mossy Hollow, the Whisperwood.
//   Across the Sound: Fenwick (Weeping Fen, drowned 26 years ago), Thornspire (now in Valdremar's lands; the
//   Wardens fell back from it 22 years ago, Ser Aldous stayed and is the Thornwarden), the Ashen Steppe and the
//   Glasswater Mire (Varnholt; the Burning was 30 years ago), the Briar Throne (deep in the Thornwild).
// - Old Mag is 57 (17 at the Waking) and has been "Old Mag" since she was thirty.
// - Mag's notion, never confirmed: thorns grow where something was left unfinished.
import { game } from './game.svelte';
import { trObj } from './i18n/index.svelte';
import type { ClassId } from './types';

export interface Topic {
  id: string;
  /** What you ask. */
  ask: string;
  /** What they answer, one paragraph per entry. */
  say: string[];
  /** Only offered once this topic (same person) has been heard. */
  after?: string;
  /** Only offered from this hero level on. */
  level?: number;
}

export interface Townsperson {
  id: string;
  /** city_spots.id where they stand. */
  spot: string;
  name: string;
  role: string;
  look: string;
  greeting: string;
  /** Replaces the greeting for heroes of a class ('none' = classless). */
  greetBy?: Partial<Record<ClassId | 'none', string>>;
  topics: Topic[];
}

export const TOWNSFOLK: Townsperson[] = trObj([
  {
    id: 'tobin',
    spot: 'hm_gate',
    name: 'Tobin Ashgrove',
    role: 'Gatekeeper',
    look: 'A stooped man in a sheepskin coat, sitting on an upturned bucket beside the gate winch. He is not leaning on it.',
    greeting: "Gate's open. Shuts at dusk, same as every night for forty years. Mind you're on the right side of it.",
    topics: [
      {
        id: 'why_shut',
        ask: 'Why does the gate shut at night?',
        say: [
          "Because the thorns grow at night. Not much. A finger's width, maybe. But a finger's width every night for forty years is how the valley over the water was lost.",
          "And they don't grow alone. Things walk about in the dark that are very fond of a wall with a hole in it.",
        ],
      },
      {
        id: 'open_gate',
        after: 'why_shut',
        ask: 'Has it ever stayed open?',
        say: [
          'Once. Nineteen years back. I sat down on the winch to rest my back, and I woke up to the bell.',
          'Thornlings in the lanes. Small as cats, dozens of them, into every door that had a gap under it. Eleven people dead before morning.',
          "The Captain never said a word to me about it. Not one. That was worse than if he'd shouted. I don't sit on the winch anymore. I brought the bucket.",
        ],
      },
      {
        id: 'hearthmoor',
        ask: 'What was Hearthmoor like before?',
        say: [
          'A market town. Wool, cheese, the autumn fair. Nobody built these walls to keep out an army. They built them to keep the goats in.',
          'The stone came after the Waking, when the whole Lisle valley came across the Sound at once, in every boat that would float, with whatever they could carry. My father laid half this wall. You can tell his stones. They are the straight ones.',
        ],
      },
      {
        id: 'waking',
        ask: 'What was the Waking?',
        say: [
          "Before my time, nearly. I was four, and we lived over the water then, in the valley. My mother said the river ran backwards for a night, and in the morning there were thorns on the church door that hadn't been there at supper.",
          'Ask Old Mag, in the garden behind the apothecary. She was a grown girl. She remembers it right.',
        ],
      },
      {
        id: 'roads',
        ask: 'Where do the roads go?',
        say: [
          'Two roads out of this gate. East to Mossy Hollow, where the beasts are small and you learn your trade. South down the Old Mill Road, where they stop being small. And the cliff path down to the strand, where they fished you out.',
          "Everything else on this isle ends in the sea. The only way off is the harbour, and the ships there don't come back. Every road over the water goes somewhere worse than the last. That's how you know you're going the right way.",
        ],
      },
      {
        id: 'bess',
        after: 'open_gate',
        level: 3,
        ask: 'Do you have family in the city?',
        say: [
          'Had. Bess. The winter of the wolves, eight years gone. She went out to fetch the goat back in before dark.',
          "I keep the goat now. Ill-tempered thing. Bites me every morning. Bess would've laughed herself sick to see it. I let it bite me. Seems only fair.",
        ],
      },
    ],
  },
  {
    id: 'pell',
    spot: 'hm_board',
    name: 'Pell Rooke',
    role: 'Watch clerk',
    look: 'A thin young man with ink to the elbow, nailing up notices one-handed. His left sleeve is pinned up.',
    greeting: "Bounties are posted every twenty hours. Read them, by all means. Don't lean on the board. The nails are older than you are.",
    topics: [
      {
        id: 'hand',
        ask: 'What happened to your arm?',
        say: [
          'Bramble wolf. My first bounty and my last. I was nineteen and very brave for most of a morning.',
          "The Captain gave me a pen afterwards and said a man who's been bitten writes better bounties. He was right. I know exactly what to warn you about. Nobody reads the warnings.",
        ],
      },
      {
        id: 'names',
        ask: "What's the other list, under the bounties?",
        say: [
          "Names. Everyone who's taken a bounty and not come back to collect it. Three hundred and twelve since I started.",
          "I write them in good ink, the kind that doesn't fade. If you go missing out there, I will spell your name right. It's the one promise in this city I can actually keep.",
        ],
      },
      {
        id: 'pay',
        ask: 'Who pays the bounties?',
        say: [
          'The Watch, out of the city tithe. Sister Wren pays the chapel ones out of the alms box.',
          'Nobody here is rich, so the bounties never get bigger. There just get to be more of them.',
        ],
      },
      {
        id: 'watch',
        after: 'pay',
        ask: 'Tell me about the Watch.',
        say: [
          'Forty-odd men and women. Half of them too old and the rest too young. The Captain holds it together by shouting, and by the fact that he has never once asked anyone to stand somewhere he would not stand himself.',
          "You'll see. Sooner or later he'll ask you.",
        ],
      },
      {
        id: 'spire',
        level: 5,
        ask: 'Why is there always a bounty for the Sunken Quarry?',
        say: [
          "Because the white stone grows. Every few weeks a Ranger comes back and says the pit is deeper and the walls are closer. I write the bounty. People go and break it back.",
          "Nobody knows what happens if it's left alone. I have a guess. I don't put guesses on the board.",
        ],
      },
    ],
  },
  {
    id: 'brannoc',
    spot: 'hm_watch',
    name: 'Captain Brannoc',
    role: 'Captain of the Watch',
    look: 'Grey stubble, a scar through one eyebrow, and a coat that was made for a bigger man. He reads reports standing up.',
    greeting: 'You want work, take it off the table. You want talk, talk fast.',
    topics: [
      {
        id: 'years',
        ask: 'How long have you kept the Watch?',
        say: [
          "Thirty-one years. Came down from Millbrook with my brother's coat and a boar spear and nothing else.",
          "Old Captain Ysolde took one look at me and put me on the wall. Said I looked like a man who'd already lost everything and wouldn't mind losing it again. She meant it kindly. I think.",
        ],
      },
      {
        id: 'millbrook',
        after: 'years',
        ask: 'Where is Millbrook?',
        say: [
          'Was. On the Old Mill Road, past the bend. A mill, a dozen houses, an inn with good beer. The bandits live in the houses now.',
          'The mill is still running. Leave it at that.',
        ],
      },
      {
        id: 'miller',
        after: 'millbrook',
        level: 4,
        ask: 'Who was the miller?',
        say: [
          "Edric. My brother. He wouldn't leave when the thorns came down the millstream. Said the mill had ground through famine and flood and it would grind through this.",
          "He was right, in his way. It never stopped. It's this coat I'm wearing. It was his.",
          "When you go after the ghast, don't tell me how it went. Just come in and tell me it's done.",
        ],
      },
      {
        id: 'thornwarden',
        level: 5,
        ask: 'Why do you say the Thornwarden guards the spire the way you guard the city?',
        say: [
          'Because it does. Thornspire stands across the Sound, on the hill above the Heart of the Briars. Ser Aldous held it when the Wardens fell back. Swore he would hold it until relieved. Nobody ever came to relieve him, and the thorns grew into him while he was still keeping his oath.',
          "Now he keeps the spire from everyone. Valdremar's oath-knights claim the hill and will not go near the door. One of us has to stop, and I'm too old to cross the water.",
        ],
      },
      {
        id: 'found',
        ask: 'Why were you down on the shore when I washed up?',
        say: [
          'Thorn storm in the night. After a storm like that the Watch walks the strand at first light. Sometimes it is timber. Sometimes it is cargo.',
          "Mostly it is the drowned. You were the first in a long while who coughed when I turned you over. Don't make me regret the walk up the cliff.",
        ],
      },
      {
        id: 'advice',
        ask: 'Any advice for someone new?',
        say: [
          'Carry bandages. Fight things your own size. Come back before you need to.',
          "Most of the names on Pell's list were braver than they were tired. That's the wrong way round.",
        ],
      },
    ],
  },
  {
    id: 'jory',
    spot: 'hm_apothecary',
    name: 'Jory Pike',
    role: 'Apothecary',
    look: 'A young man with burn marks on his fingers and three pencils behind one ear, rearranging jars that were already in order.',
    greeting: 'Oh! A customer. Good. Hello. Everything is labelled, mostly correctly. Grandmother checks my labels.',
    topics: [
      {
        id: 'shop',
        ask: 'Is this your shop?',
        say: [
          'It was my mother\'s. Agnes Pike. Best poultice on the isle. People walked in from the farms for it.',
          "Now it's mine, and people walk in from the farms to tell me it isn't hers. They're not wrong. I'm getting better. Slowly. Mostly.",
        ],
      },
      {
        id: 'mother',
        after: 'shop',
        ask: 'Where is your mother now?',
        say: [
          "Over the water, to the Glasswater Mire in the Ashen Marches. Not the Sunreach town with the pretty lake: the mire. Three winters ago. The mire shows you what hasn't happened yet, and she wanted to know if I'd be all right without her.",
          "She came back, sat in that chair for nine days and didn't say a word. On the tenth day she kissed my head and walked back out to the mire.",
          "I don't know what she saw. I've decided it was something good. You have to decide something, or you'd never open the shutters in the morning.",
        ],
      },
      {
        id: 'grandmother',
        after: 'shop',
        ask: 'Your grandmother checks your labels?',
        say: [
          "Old Mag, in the garden out back. Don't call her Grandmother, she says it makes her feel old. She's fifty-seven. She's been Old Mag since she was thirty, and she likes it that way.",
          'She grows everything I sell, and most of what I can\'t sell because it would be a crime.',
        ],
      },
      {
        id: 'bandages',
        ask: "Why aren't bandages free anymore?",
        say: [
          "Because linen isn't! The flax fields were across the Sound, in the valley. Everything was in the valley.",
          "Now we unpick old shirts. Every bandage in that basket used to be somebody's Sunday best. Please try not to bleed on them more than you need to.",
        ],
      },
      {
        id: 'briarblood',
        level: 5,
        ask: 'What is Briarblood, really?',
        say: [
          'Sap from the heart of the briars, boiled down with honey to stop it moving about. It heals almost anything.',
          'It also, very slightly, wants to go home. Keep the stopper in. I mean it. Do not leave it on a windowsill facing south.',
        ],
      },
    ],
  },
  {
    id: 'mag',
    spot: 'hm_herbs',
    name: 'Old Mag',
    role: 'Herbalist',
    look: 'A tiny woman in a straw hat older than the city walls, kneeling in the beds with a knife in one hand and a pipe in the other.',
    greeting: "Mind the sage, it bites. No it doesn't. But you stepped back, so now I know you listen. Sit. What do you want to know?",
    topics: [
      {
        id: 'waking',
        ask: 'Do you remember the Waking?',
        say: [
          'Forty years ago, over the water in the Lisle valley. I was seventeen and in love with a boy from Fenwick, so I was up late. Late enough to see the river Lisle stop. And then go backwards. Uphill, quiet as milk.',
          'In the morning every hedge in the valley had grown a hand\'s length of thorn overnight, and every single thorn pointed the same way. Toward the Heart. Like they were listening for something.',
          'The scholars call it the Thornfall. They say the Heartstone cracked that night, a world away, and the empire broke with it. In the valley we only knew the river, so we call it the Waking.',
        ],
      },
      {
        id: 'before',
        ask: 'What was the valley like, before you came over the water?',
        say: [
          "Green. People say that and think they understand. It was green the way bread is warm.",
          'Sheep on every hill. The summer fair at Fenwick, with the lantern boats on the water. The empire\'s road with a stone marker every mile. A lord in the spire nobody liked and nobody feared. That\'s a good lord, as lords go.',
        ],
      },
      {
        id: 'thorns',
        after: 'waking',
        ask: 'What are the thorns?',
        say: [
          "Herbalist's answer: a briar that doesn't die, doesn't rot and doesn't care about winter. Burn it and it grows back. Cut it and it grows back angrier.",
          "My answer: they grow where something was left unfinished. A grave not dug. An oath not kept. A grief nobody cried out. Go and look where they're thickest, then come back and tell me I'm wrong.",
        ],
      },
      {
        id: 'boy',
        after: 'waking',
        ask: 'What happened to the boy from Fenwick?',
        say: [
          'Married someone else, the fool, and grew very fat in a house on the Fen. Went under with the rest of Fenwick when the chapel drowned.',
          "No thorns grow for him, mind. I finished that one properly. Cried a whole summer, and then I planted the sage.",
        ],
      },
      {
        id: 'jory',
        ask: 'Your grandson runs the shop?',
        say: [
          'He does. Badly. And better every month. Don\'t you tell him I said the second part.',
          'His mother had the hands. He has the heart. Hands you can learn.',
        ],
      },
      {
        id: 'briar_king',
        after: 'before',
        level: 3,
        ask: 'Who is the Briar King?',
        say: [
          'Lord Aldric Vane. The one in the spire nobody liked, the empire\'s lord of the southern march. When the thorns came he rode down into the Heart of the Briars to bargain with them, the way lords bargain with everybody.',
          "He never came back out. Something came out wearing his crown, and walked south into the wild, and the wild went with it. That's the Thornwild. The crown's still growing, they say. Bargains with thorns only go the one way, dear.",
        ],
      },
    ],
  },
  {
    id: 'dunmar',
    spot: 'hm_smithy',
    name: 'Dunmar Holt',
    role: 'Smith',
    look: 'A huge, quiet man with a leather apron and forearms like hams. He looks at your gear before he looks at you.',
    greeting: "Set it on the bench. If it's broken, I'll fix it. If it's ugly, that costs extra.",
    topics: [
      {
        id: 'wear',
        ask: 'Why does my gear wear out so fast?',
        say: [
          'Thorn sap. Gets in the seams and eats the steel from the inside. Slow. Like rust that knows what it wants.',
          'Every blade that comes back from the Hollow has a green edge on it. I grind it off. It comes back. That\'s my whole trade now.',
        ],
      },
      {
        id: 'stonereach',
        ask: 'Where are you from?',
        say: [
          'Stonereach, by the quarry, out past the Old Mill Road. Masons, all of us, back and back. Isle stone went over the water by the bargeload. My father cut stone for the spire when he was a lad.',
          'Then the quarry went deep, and the deep went wrong.',
        ],
      },
      {
        id: 'quarry',
        after: 'stonereach',
        ask: 'What happened at the quarry?',
        say: [
          'They found a seam of white stone under the old floor. Warm to the touch. The masters said it was the finest stone on the isle and dug for it day and night.',
          "Wasn't stone. It was something asleep, and it had been asleep in the shape of a wall. My father was on the night shift. We never found him.",
          "Sometimes I think the Colossus is wearing what's left of the quarry, and him in it. Then I hit the anvil until I stop thinking it.",
        ],
      },
      {
        id: 'daughter',
        ask: 'Do you have family?',
        say: [
          "A daughter. Kestra. She was meant to take the forge. Took up with Fenna's Rangers instead, and now she's off in the Whisperwood listening to trees.",
          "Comes home twice a year with her boots worn through. I resole them. It's the only thing she still lets me make for her.",
        ],
      },
      {
        id: 'upgrades',
        ask: 'How far can a blade be upgraded?',
        say: [
          'As far as you can pay. Every fold makes it better, and makes the next fold harder.',
          "I've never found the end of it. I'd like to, before I die. Bring me something worth it.",
        ],
      },
    ],
  },
  {
    id: 'orsolya',
    spot: 'hm_market',
    name: 'Orsolya Venn',
    role: 'Auctioneer',
    look: 'A tall woman in a faded southern silk coat, a ledger under one arm and rings on every finger. Half of the rings are fake. She will tell you which, for a price.',
    greeting: "Welcome to the only honest market on the isle, darling. Honest because I take my cut where you can see me do it.",
    topics: [
      {
        id: 'outsider',
        ask: "You're not from the isle, are you?",
        say: [
          'Heavens, no. Aurelis, in the Sunreach. I came in on the last wool ship, twelve years ago, to buy wool cheap from desperate people.',
          'The Dominion stopped sending ships that winter. Pirates, wars, the thorns in the sea lanes: pick one. So now I sell to desperate people instead. It seemed only fair.',
        ],
      },
      {
        id: 'outside',
        after: 'outsider',
        ask: 'What does the world outside think of Hearthmoor?',
        say: [
          'For twelve years? A rock with a harbour that the crowns forgot. A little cursed and very cheap.',
          "Then the Briar King stirred, and suddenly every crown remembers us. Envoys, not rescuers, darling. They want swords for their wars, and this isle grows swords. You, for instance.",
        ],
      },
      {
        id: 'pass',
        after: 'outside',
        level: 4,
        ask: 'Could anyone get through the Thornwild?',
        say: [
          'I paid three Rangers to look for the old road south through it, my second year. Two came back.',
          "They said the thorns at the edge of the Thornwild don't point toward the Heart like all the rest. They point outward. As if something is getting ready to leave.",
          'I stopped paying for answers after that.',
        ],
      },
      {
        id: 'market',
        ask: 'Why does the auction house take a cut?',
        say: [
          "Because coin has to move, or this city dies. Everyone sitting on their loot waiting for a better day is how a town starves next to full cellars.",
          "The fee keeps people honest, the cut keeps the lamps lit, and the lamps keep the thornlings out of the hall. You're welcome.",
        ],
      },
      {
        id: 'town',
        after: 'outsider',
        ask: 'Do you get on with the townsfolk?',
        say: [
          "Old Mag has called me 'the southern woman' for twelve years. Tobin waves. The Captain pretends I don't exist, which is how he shows respect.",
          "I like them. Don't repeat that. It's terrible for business.",
        ],
      },
    ],
  },
  {
    id: 'wren',
    spot: 'hm_chapel',
    name: 'Sister Wren',
    role: 'Keeper of the hearth-fire',
    look: 'A woman of forty in a grey habit, its hem stained with river mud that never quite washes out. She has a bell-ringer\'s shoulders.',
    greeting: 'Peace on your hearth. Sit, if you need to. The dead are patient, and so am I.',
    topics: [
      {
        id: 'hearth',
        ask: 'What does the chapel keep?',
        say: [
          'The hearth-fire. A flame carried from the first chapel at Fenwick, lit, they say, before there was an empire. Every town kept a coal from it, and this town took its name from its coal. When the valley fled across the Sound, ours was the only one still burning.',
          "We don't pray to the fire. We keep it. It reminds us that the dark has an edge.",
        ],
      },
      {
        id: 'fenwick',
        ask: 'Where were you before Hearthmoor?',
        say: [
          'Fenwick, at the chapel on the water. I was a novice of fourteen.',
          'Twenty-six years ago the thorns dammed the Lisle below the village, and the water came up one evening. Slowly. Over the steps, over the pews. I rang the bell until the water was at my chin.',
          'Most people got out. Some went back for things.',
        ],
      },
      {
        id: 'morwen',
        after: 'fenwick',
        ask: 'Who was Morwen?',
        say: [
          'My teacher. The best healer in the Fen. A little girl was caught in the reeds when the water rose, and Morwen went in after her. She got the child to the bank, and the water took her.',
          'We never found her to bury. The Fen does not forgive that. Now she wades the reeds and takes children back down with her.',
          "I think, in her head, she is still saving the first one.",
        ],
      },
      {
        id: 'dead',
        after: 'hearth',
        ask: 'Why do the dead walk?',
        say: [
          "Because we couldn't bury them. Forty years of thorn and flood and roads too dangerous for a funeral, and boats with no room for the dead. A body nobody grieved properly doesn't rest.",
          "That isn't doctrine. It's only what I have seen. Every shade you lay down in the Whisperwood is a funeral forty years late. I would rather you did them gently.",
        ],
      },
      {
        id: 'bell',
        after: 'fenwick',
        level: 4,
        ask: 'The bells under the water still ring?',
        say: [
          'At midnight. Nobody pulls them. I know that bell. It was mine.',
          'For years I told myself I imagined it. Then a Ranger brought me the bell rope, still wet, cut clean.',
          "Someone down there is ringing it. I would like to know who. And I would like them to stop.",
        ],
      },
    ],
  },
  {
    id: 'hedda',
    spot: 'hm_warden',
    name: 'Marshal Hedda Strand',
    role: 'Warden trainer',
    look: 'Broad as a door, grey hair cut short, a shield on her back with the paint worn off where her shoulder rests.',
    greeting: "Wardens don't recruit. People who stay, stay. Let's see if you're one of them.",
    greetBy: { warden: "Back again. Stand up straight. You're wearing the oath now, so wear it." },
    topics: [
      {
        id: 'order',
        ask: 'Who are the Wardens?',
        say: [
          'The old shield-guard of the empire\'s southern march. We held the spire, the empire\'s road and the bridges of the Lisle.',
          'When the thorns came the lords ran, or went strange. The oath-knights rode north and crowned themselves Valdremar. We kept doing the job anyway. Nobody pays us for it. Somebody has to stand at the front, and that is the whole of the order.',
        ],
      },
      {
        id: 'spire',
        after: 'order',
        ask: 'Were you at Thornspire?',
        say: [
          'Twenty-two years ago. Last company. Ser Aldous gave the order to fall back and carry the wounded to the boats, and over to Hearthmoor. He stayed. Someone had to hold the door until relieved, he said.',
          'I carried two men down that hill on my back. When we crossed back for him in the spring, there was a door of thorns across the gate, and he was holding it. From the inside.',
        ],
      },
      {
        id: 'oath',
        after: 'spire',
        ask: 'What is the Shield Oath?',
        say: [
          "'I stand where they would fall. I hold until relieved.'",
          "It's a good oath. It's a terrible oath. Ser Aldous never got relieved. Somebody should do it. When you're strong enough, I'd like that somebody to be a Warden.",
        ],
      },
      {
        id: 'teach',
        ask: 'What would you teach me?',
        say: [
          'To take a hit and keep your feet. Strength in the arm, armor on the body, and your face toward the thing that is swinging.',
          'Some of mine become walls. Some grow thorns of their own. Some put the shield down and pick up a bigger axe. That comes later. First you learn to stand.',
        ],
      },
    ],
  },
  {
    id: 'osk',
    spot: 'hm_arcanist',
    name: 'Ember-reader Osk',
    role: 'Arcanist trainer',
    look: 'A gaunt old man with soot in the creases of his face. A coal glows in his left palm. He never seems to notice it.',
    greeting: "Hold out your hand. No, I won't burn it. Probably.",
    greetBy: { arcanist: 'Ah, my little ember. Still burning? Good. Sit by the brazier and tell me what you broke.' },
    topics: [
      {
        id: 'sap',
        ask: 'Where does an Arcanist\'s power come from?',
        say: [
          "The thorns. Don't look at me like that. There's an old fire in the sap, the same fire that makes them grow, and it can be read and borrowed.",
          "Every spell you'll ever cast is a little theft from the thing that's killing the world. That is the joke of our order. It isn't funny, but it's ours.",
        ],
      },
      {
        id: 'coal',
        ask: 'What is the coal in your hand?',
        say: [
          'A piece of the Burning. Thirty years ago forty of us crossed the Sound and went out on the Ashen Steppe, and set the thorns on fire. Every brazier, every Arcanist, every barrel of lamp oil in the south.',
          'It burned for nine days. Then it went out, and the thorns grew back black, and they burn still. Cold. Forever.',
          'I took this coal from the edge on the last day. It has not gone out. Neither have I.',
        ],
      },
      {
        id: 'khan',
        after: 'coal',
        level: 5,
        ask: 'What is the Charred Khan?',
        say: [
          'Our leader. Tamsin Ure, first of the Ember-readers. She walked into the fire on the eighth day to push it further. We thought she died.',
          "On the steppe now there's a rider made of ash who leads everything that burns. I'd like to think she's still trying to push the fire further.",
          "I'd like to think a great many things.",
        ],
      },
      {
        id: 'ways',
        after: 'sap',
        ask: 'Do all Arcanists read the fire the same way?',
        say: [
          'No. Some only want the fire, and they burn bright and short. Some read the rot in it and turn it on whatever they curse. Some listen to the root instead of the flame and come back half wood themselves.',
          'All three are thieves. Just of different things.',
        ],
      },
    ],
  },
  {
    id: 'fenna',
    spot: 'hm_ranger',
    name: 'Fenna Longstride',
    role: 'Ranger trainer',
    look: 'A lean woman in a green cloak, sitting so still in the corner that you nearly walked past her. A bow lies across her knees.',
    greeting: 'You walked in loud. We can fix that.',
    greetBy: { ranger: 'Mm. You\'re back. Good. Fewer come back than you\'d think.' },
    topics: [
      {
        id: 'rangers',
        ask: 'What do Rangers do?',
        say: [
          'Go where the roads stop. Come back. Tell people what we saw.',
          "Most of the map on Pell's wall is ours. Most of the names on his list are ours too.",
        ],
      },
      {
        id: 'trees',
        ask: 'Do the birches in the Whisperwood really talk?',
        say: [
          'Yes. Mostly it\'s the wind. Sometimes it isn\'t.',
          'When the Whisperwood goes quiet, leave. That is all the listening most people need.',
        ],
      },
      {
        id: 'hidden',
        after: 'rangers',
        ask: 'Are there places that are not on the map?',
        say: [
          'Yes. The isle hides things, and the world over the water hides more. A path looks like a hedge until you\'ve walked past it enough times.',
          "Keep moving and you'll find them. I won't tell you where. Finding them is the training.",
        ],
      },
      {
        id: 'kestra',
        ask: 'Who is your apprentice?',
        say: [
          "Kestra. Dunmar's girl. Best ears I've ever taught.",
          "Her father thinks I stole her. I didn't. The woods did. I only showed her where the door was.",
        ],
      },
      {
        id: 'throne',
        after: 'hidden',
        level: 5,
        ask: 'Have you been near the Briar Throne?',
        say: [
          'Near. Across the Sound and deep in the Thornwild. Close enough to hear it. Not trees. Not wind. A heartbeat, slow, under the ground.',
          "The whole south sits on top of it. Every thorn is a vein, and the veins run under the sea. Don't tell the children.",
        ],
      },
    ],
  },
  {
    id: 'odile',
    spot: 'hm_guildhall',
    name: 'Odile Varn',
    role: 'Keeper of the guild rolls',
    look: 'A narrow woman in a wool coat gone shiny at the cuffs, with ink on two fingers and a ledger she does not let go of.',
    greeting: 'Name, tag, five hundred gold. Or a request to someone else’s banner. Either way, I write it down.',
    topics: [
      {
        id: 'hall',
        ask: 'What was this hall before?',
        say: [
          'The drovers’ hall. Wool buyers met here every autumn to cheat each other politely. The hooks in the rafters were for fleeces.',
          'Now they hold banners. Most of them belong to companies that are still alive. I take the others down when I hear.',
        ],
      },
      {
        id: 'why_guilds',
        after: 'hall',
        ask: 'Why do adventurers band together?',
        say: [
          'Because one sword gets lost in the Fens and twenty swords come back with a map. The Watch holds the walls of one town on one isle. Nobody holds anything for you past them.',
          'The lands over the water have masters. Crowns, Morwen, the Khan, worse. A company that pulls one of them down can hold that ground under a crown\'s banner, or under its own. That is what the Captain hopes, anyway. He would never say it to your face.',
        ],
      },
      {
        id: 'fee',
        after: 'hall',
        ask: 'Why does founding cost so much?',
        say: [
          'Five hundred is what a company owes the Watch for the right to fly a banner inside the walls. The Captain set it. I only collect.',
          'It keeps out the ones who would found a guild every Tuesday. The ones who pay tend to stay.',
        ],
      },
      {
        id: 'lands',
        after: 'why_guilds',
        level: 4,
        ask: 'Could a guild really hold a land?',
        say: [
          'The Wardens held Thornspire for two hundred years, and they were only a company with better boots.',
          'If you mean to try, bring more than courage. Whoever holds a land now will not hand it over, and whoever takes it after you will not ask nicely either.',
        ],
      },
    ],
  },
  {
    id: 'hobb',
    spot: 'hm_stable',
    name: 'Hobb Tanner',
    role: 'Stablemaster',
    look: 'A broad, bow-legged man with straw in his beard and a bite scar on his forearm he is oddly proud of.',
    greeting: 'Mind the grey, she kicks. Come to look, or come to buy? Looking is free. Nothing else here is.',
    topics: [
      {
        id: 'price',
        ask: 'Why are your horses so dear?',
        say: [
          'Because there are hardly any left. Before the Waking every farm in the valley over the water had a horse or three. When the villages ran for the boats, there was no room for horses, and the thorns had most of them.',
          'What you see in these stalls I bred myself, from a handful my father swam across the Sound behind a fishing boat. Every foal costs me a year. You are paying for the year.',
        ],
      },
      {
        id: 'trade',
        after: 'price',
        ask: 'What do I do with my old horse?',
        say: [
          'Sell it, or keep it in your bag for a rainy day. Any trader in town pays half what it cost. The market hall might do better, if somebody up the ladder wants one.',
          'Only the horse you have under you does you any good, mind. A horse in a bag carries nothing and goes nowhere.',
        ],
      },
      {
        id: 'thornbred',
        after: 'price',
        level: 5,
        ask: 'What is the black horse at the back?',
        say: [
          'The Thornbred. I found her dam walking out of the briars on the Old Mill Road with a scar on each flank, calm as a Sunday. The thorns had not touched her. They still do not touch her foals.',
          'Old Mag says thorns grow where something was left unfinished. Maybe that horse is the one thing out there that is finished. I do not ask. I just charge accordingly.',
        ],
      },
    ],
  },
]);

// ---------------------------------------------------------------------------
// What this hero has heard (per hero, in this browser).
// ---------------------------------------------------------------------------

const key = () => `tv-heard-${game.me?.character.id ?? 'none'}`;
export const talk = $state({ heard: {} as Record<string, true>, loadedFor: '' });

/** Call from an effect when the hero changes (never from markup: it writes state). */
export function loadHeard() {
  const k = key();
  if (talk.loadedFor === k) return;
  talk.loadedFor = k;
  try {
    talk.heard = JSON.parse(localStorage.getItem(k) ?? '{}');
  } catch {
    talk.heard = {};
  }
}

export function heard(p: Townsperson, t: Topic): boolean {
  return !!talk.heard[`${p.id}:${t.id}`];
}

export function markHeard(p: Townsperson, t: Topic) {
  loadHeard();
  talk.heard[`${p.id}:${t.id}`] = true;
  localStorage.setItem(key(), JSON.stringify(talk.heard));
}

/** Topics this hero can ask about right now. */
export function openTopics(p: Townsperson, level: number): Topic[] {
  return p.topics.filter(
    (t) => (t.level ?? 1) <= level && (!t.after || heard(p, p.topics.find((x) => x.id === t.after)!)),
  );
}

/** True when someone at this spot has something new to say. */
export function newAt(spot: string, level: number): boolean {
  return TOWNSFOLK.some((p) => p.spot === spot && openTopics(p, level).some((t) => !heard(p, t)));
}

export function greetingFor(p: Townsperson, cls: ClassId | null): string {
  return p.greetBy?.[cls ?? 'none'] ?? p.greeting;
}
