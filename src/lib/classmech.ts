// v0.17.1: every subclass has a signature mechanic in a fight. The server keeps its state in
// battles.h_state.cm (and in each PvP fighter's cm); this file names it and describes it for the
// fight screen, the subclass chooser and the guide.
import { __t } from './i18n/index.svelte';
import { elWord } from './types';

export interface ClassMech {
  /** grit, momentum, attune, hex, aim, opening, grace, zeal, chi, harmony, hunger, likeness, steam, flask, vow, breaker, souls, kindred, riven, orders, banner, plan, hours, past, future, cards, doom, luck, ghost, breath, coins, tide, beach, moon, page, verse, proof (+ bone, plague, wild, grove, skald, trick) */
  k?: string;
  /** class */
  c?: string;
  /** stacks of the subclass mechanic */
  n?: number;
  /** Elementalist: the element of the last damage spell */
  el?: string;
  /** Sage: 'atk' or 'sup', the kind of the last action */
  h?: 'atk' | 'sup';
  /** Necromancer: souls */
  so?: number;
  und?: boolean;
  /** Druid: form and the turn it may shift again */
  form?: 'human' | 'bear' | 'wolf' | 'tree';
  lock?: number;
  /** Bard: the song playing */
  song?: { id: string; name: string; cres: number };
  /** Plaguebringer: blight on the foe */
  bl?: { n: number; t: number };
  /** Healing over time */
  hot?: { p: number; t: number };
  /** v0.34.9: what the fork in the trunk of the subclass tree changes (grit:cap, song:cap ...) */
  x?: Record<string, number>;
  /** Sage: how often attack and support have changed hands in a row (up to 3) */
  hr?: number;
  /** v0.35.1 Flaskmaster: vials of each reagent, and the mixtures thrown in this fight */
  v?: Partial<Record<'e' | 'h' | 'b' | 'q', number>>;
  mx?: string[];
  /** v0.35.2 Oathsworn: the oaths brought along (id, what breaks it, seals, stars), the ones that are on, and what they add up to */
  kn?: { i: string; b: Partial<Record<import('./oath').Ban, number>>; s: number; r: number }[];
  o?: string[];
  ob?: Partial<Record<import('./oath').Ban, number>>;
  os?: number;
  ow?: number;
  ot?: number;
  /** broken in this fight; turns of Shame left; turns of By My Word left; what was done last turn and this turn */
  br?: string[];
  sh?: number;
  sw?: number;
  a0?: string;
  a1?: string;
  /** v0.35.3 Twinsoul: who is out ('d' the Day, 'n' the Night), health of the one inside and of a whole soul, the afflictions that wait inside */
  a?: 'd' | 'n';
  oh?: number;
  om?: number;
  oa?: Record<string, unknown>;
  /** Rest that came out and is not used yet; the turn of the last change; 1 = the other one fell; turns side by side; whose hour it is */
  f?: number;
  cg?: number;
  al?: number;
  sd?: number;
  tm?: 'd' | 'n';
  /** v0.35.4 Marshal: the turn of the last order; the turn in which the plan was judged last; the plan ('sga': a skill, Defend, an attack; '???' to a rival) and how many of its steps have come true */
  og?: number;
  la?: number;
  pl?: string;
  ps?: number;
  /** v0.35.5 Hourkeeper: the turns that are remembered (the oldest first), the turns that are owed (when each was borrowed), 1 = one is wanted now, the turn of the last loan, the blows still to land, the bonus of a stopped clock */
  mem?: import('./hours').Memory[];
  db?: number[];
  du?: number;
  bt?: number;
  lt?: { t: number; m: number; dt: string }[];
  sp?: number;
  /** v0.35.6 Augur: the cards of the deck, of the hand and of the discard (with the turn from which they may come back), the omens that wait (`ot`: the turn of the last one), cards more in the next hand, the open row, the bonus of a row that has just been closed, what a coin made of the blows of this turn */
  dk?: string[];
  hd?: string[];
  dc?: { s: string; t: number }[];
  aw?: import('./omens').Omen[];
  dx?: number;
  rw?: string;
  rf?: number;
  fl?: number;
  /** v0.35.7 Deathless: candles that burn, how many there are, turns towards the next one; 1 = outside; the health of the body that waits and of a whole one; 1 = the body is down; 1 = it fell in this very turn; the turn of the last step; scars, and how often the body has got up by its Breath; 1 = in the ring */
  wk?: number;
  wm?: number;
  wt?: number;
  gh?: number;
  bh?: number;
  bm?: number;
  bo?: number;
  bn?: number;
  gs?: number;
  sc?: number;
  ru?: number;
  rg?: number;
  /** v0.35.8 Tidecaller: 'l' low tide, 'h' high tide; turns until it turns; the turn of the last call; turns of Spring Tide that are left; what lies on the beach (`bt`: how much of it may be taken) and how much was taken; the Moon */
  wa?: 'l' | 'h';
  wl?: number;
  wc?: number;
  st?: number;
  bc?: string[];
  pk?: number;
  mo?: number;
  /** v0.35.9 Unwritten: 1 = writes its own skills (`n`: Words of the sentence); the element that would rhyme; the last written skill; the turn of the last Rewrite; the Corrections on the foe */
  uw?: number;
  ut?: string;
  us?: string;
  ur?: number;
  um?: number;
}

export interface MechInfo {
  name: string;
  icon: string;
  max?: number;
  /** One line for chips and choosers. */
  short: string;
  /** The full rule, for the guide. */
  long: string;
}

/** By subclass (class_roles.id). */
export const ROLE_MECH: Record<string, MechInfo> = {
  guardian: {
    name: 'Grit', icon: '🛡', max: 5,
    short: 'Blows you take harden you and are answered; spend Grit on a big hit.',
    long: 'Every blow that lands on you (even on your shield) adds 1 Grit, Defend adds 2 (max 5). Each Grit means 3% less damage taken, and every blow you take while you have Grit is answered with a riposte of 25% of your attack per Grit (40% of that in the ring). At 3+ Grit your next damaging skill spends it all: +12% damage and a shield of 3% of your max HP per Grit.',
  },
  warlord: {
    name: 'Momentum', icon: '⚡', max: 5,
    short: 'Every action that lands builds damage; finishers cash it in. A heavy blow breaks it.',
    long: 'Each attack or skill that lands adds 1 Momentum (max 5): +4% damage per stack on everything. Executions and big finishers (a skill worth 2.5x or more) spend it: +15% per stack on that blow. A single blow over 12% of your max HP staggers you and breaks all Momentum.',
  },
  elementalist: {
    name: 'Reactions', icon: '✺',
    short: 'Change element between spells to set off a reaction.',
    long: 'A damage spell of a different element than your last one sets off a reaction: +30% damage, and fire sets it burning, frost chills it (15% weaker for 2 turns), lightning may stun it (35%), any other element gives back half the mana. Casting the same element twice sets off nothing.',
  },
  occultist: {
    name: 'Hex', icon: '☠', max: 5,
    short: 'Every curse lays a Hex: your hits land harder. Executions burn them.',
    long: 'Every spell, curse, weakening, stun or summon lays a Hex on the foe (max 5): your hits land 4% harder per Hex. An execution spends them all: +25% per Hex on that blow.',
  },
  marksman: {
    name: 'Aim', icon: '◎', max: 3,
    short: 'Hold your distance to build Aim; your next skill spends it.',
    long: 'Each turn you end 3 or more steps from the foe (always, in a party) adds 1 Aim (max 3). Your next damaging skill spends it: +20% damage and +8% critical chance per Aim. Every blow that lands on you costs 1 Aim.',
  },
  stalker: {
    name: 'Opening', icon: '✦', max: 2,
    short: 'Dodge or block a blow, and your next hit is a critical.',
    long: 'Every attack you dodge or block gives an Opening (max 2). Your next hit spends one: a critical hit, 15% harder.',
  },
  shepherd: {
    name: 'Grace', icon: '✚',
    short: 'Spare healing becomes a shield, and every prayer strikes the foe.',
    long: 'Healing past full health becomes a shield (60% of the excess, up to 30% of max HP), for you and every ally your prayer reaches. Atonement: every healing or shielding prayer also strikes the foe for 1.5x your spell attack. Auto-Battle casts your prayers freely.',
  },
  purifier: {
    name: 'Zeal', icon: '🔥', max: 4,
    short: 'Damaging skills build Zeal; at 4 it bursts into a free Purge.',
    long: 'Every damaging skill that lands adds 1 Zeal. At 4 it bursts at once into a free Purge: an arcane strike at 1.2x your spell power that heals you 8%.',
  },
  striker: {
    name: 'Chi', icon: '☯', max: 5,
    short: 'Basic hits and dodges build Chi; a skill spends it all.',
    long: 'Every basic hit that lands and every dodge adds 1 Chi (max 5). Your next damaging skill spends it all: +10% damage per Chi, and at 5 Chi its first hit is a perfect strike (a critical hit).',
  },
  sage: {
    name: 'Harmony', icon: '☯',
    short: 'Alternate attack and support: each makes the other stronger.',
    long: 'A damaging action right after a support skill hits 40% harder. A support skill right after a damaging action heals and shields 40% more and gives back 5% mana. Two of the same in a row get nothing.',
  },
  ravener: {
    name: 'Hunger', icon: '🍖', max: 5,
    short: 'Hunger grows every turn; your next Echo eats all of it and heals you.',
    long: 'You gain 1 Hunger every turn, and 1 more for every special move the foe makes (max 5). Each Hunger means 3% more damage. Your next Echo eats all of it: +10% power and 2% of your max HP back for each. A Ravener also wears hides, the traits of monsters you have beaten: one from level 10, two from level 30.',
  },
  doppelganger: {
    name: 'Likeness', icon: '🎭', max: 5,
    short: 'The more you look like the foe, the softer it hits; at full Likeness your next Echo is a perfect copy.',
    long: 'You gain 1 Likeness every turn, and 1 more for every special move the foe makes (max 5). Each Likeness means 3% less damage taken. When it is full, your next Echo is a perfect copy: 40% stronger, and it clashes with any special move, not only its own.',
  },
  siegewright: {
    name: 'Pressure', icon: '⚙', max: 10,
    short: 'Machines that stay until they are broken and grow part by part; Pressure drives them.',
    long: 'Your machines hit two and a half times as hard as those of other Artificers and never run down: they stand until the foe breaks them. Use the skill of a machine again and it gets another part (up to 3): 50% stronger, 15% tougher, and repaired. Two machines stand at once. Every point of Pressure makes all of them 8% stronger.',
  },
  flaskmaster: {
    name: 'Pressure', icon: '⚗', max: 10,
    short: 'Throw two of four reagents together: ten mixtures to find, no mana needed; Pressure makes them stronger.',
    long: 'You carry four reagents, up to 3 vials of each. Any two of them, or the same one twice, make a mixture: ten of them, and nobody tells you what they do until you have thrown one and won. A mixture costs no mana and has no cooldown, only the two vials. One vial fills up every turn, always the emptiest. Every point of Pressure makes mixtures 5% stronger.',
  },
  vowkeeper: {
    name: 'Weight', icon: '⚖', max: 10,
    short: 'The longer you keep your oath, the heavier you hit and the less you feel.',
    long: 'Every turn you keep your oath adds 1 Weight (max 10). A Weight is worth 3% damage with one seal, 4% with two, 5% with three and 6% with four, and 1% less damage taken. From 5 Weight you can say By My Word (level 10): for two turns every Weight counts double and nothing breaks your oath. Broken by accident, it costs you 2.5% of your max HP for each Weight and leaves you with 3 turns of Shame: 20% less damage, and no new oath.',
  },
  forsworn: {
    name: 'Weight', icon: '⚖', max: 10,
    short: 'Swear, let it grow heavy, break it over somebody, swear the next one.',
    long: 'Your oaths grow like those of every Oathsworn: 1 Weight for each turn (max 10), and 3 to 6% damage for each. Yours are made to be broken. Break It (level 10, from 3 Weight) and a few more skills end the oath on purpose and throw all its Weight at the foe, harder with every seal: no pain, no Shame, and the next oath can be sworn at once. An oath that breaks by accident hurts you half as much, gives half the blow to the foe and shames you for 1 turn. A kept Weight does not soften the blows against you.',
  },
  kindred: {
    name: 'Rest', icon: '💤', max: 5,
    short: 'Whoever has rested comes out stronger; whoever goes in leaves something for the other.',
    long: 'The soul inside gains 1 Rest every turn (max 5) and heals 4% of your max HP. When you change places, the first blow of the one who comes out is 10% stronger for each Rest. The Day leaves a shield of 6% of your max HP behind, the Night 5% of your mana. Side by Side (level 10) brings both of you out for two turns: every skill is open, the damage is shared, and the other one adds 40% of your attack to each of your blows. It takes no turn.',
  },
  riven: {
    name: 'Grudge', icon: '💢', max: 6,
    short: 'The one inside counts every insult and comes out swinging.',
    long: 'The soul inside gains 1 Grudge every turn, and 1 more in a turn when you are hit (max 6). When you change places, it strikes at once: 18% of your attack for each Grudge, fire from the Day, shadow from the Night. At 6 it does not wait to be asked: at the end of the turn it breaks out by itself, half again as hard, and the one it pushes in loses 5% of your max HP. Say That Again (level 10) adds 3 Grudge at once for 6% of your max HP, and takes no turn. The one inside heals 3% of your max HP a turn.',
  },
  remembrancer: {
    name: 'What has been', icon: '↶', max: 6,
    short: 'Take back the turns that went badly. The good part of them happens again.',
    long: 'What you did in the turns you take back is not lost: 40% of the damage you dealt in them lands once more. Stop the Clock (level 10) costs 4 Sand and no turn: the foe forgets the move it has announced and does not strike this turn, and you hit 25% harder until the turn is over. It is ready again 6 turns later.',
  },
  spendthrift: {
    name: 'Owed turns', icon: '⌛', max: 2,
    short: 'Take tomorrow\'s turn today. Win before it is tomorrow.',
    long: 'Borrow a Turn (level 10): once a turn you act once more, and it costs nothing yet. For each turn you owe you hit 8% harder, and you can owe 2. The foe comes for the oldest one 4 turns after you took it, or after 2 if you have less than half of your health, and strikes once more in that turn. Paid in Sand: 3 Sand and no turn, and one owed turn is forgotten. If the foe falls first, you owe nobody anything.',
  },
  doomreader: {
    name: 'Bad signs', icon: '🌑', max: 5,
    short: 'Certainty counts for more, and what you have foretold can be made to happen.',
    long: 'Each Certainty adds 8% damage, not 4%. It Is Written (level 10) makes every omen that waits come true at once, whatever the foe does, at 70% of its worth. It takes no turn and is ready again 7 turns later. A wrong omen costs you 1 Certainty, so lay down what you are sure of.',
  },
  fatebinder: {
    name: 'The row', icon: '🃏', max: 5,
    short: 'Play three cards in a row and the third one is paid for. A coin does the rest.',
    long: 'Every card you play joins a row. The third one closes it: with a pair it hits 25% harder, with three different suits 40% harder and you draw a card more, with three of one suit 75% harder. Cups are cards that do no damage, Blades are physical, Suns are fire and lightning, Moons are the rest. Double or Nothing (level 10): you toss a coin, and your blows of this turn are doubled or worth nothing. You win half of the time, and 6% more often for each Certainty; a lost toss takes all of it. Another Three: throw your hand away and draw a new one. Neither takes a turn. An omen that was wrong goes back into your hand, and you lose nothing.',
  },
  revenant: {
    name: 'Breath', icon: '🌬', max: 100,
    short: 'Blows from outside fill your lungs. With full ones a fallen body gets up by itself, and every scar makes you stronger.',
    long: 'Every attack that lands while you are out of your body gives 15 Breath, a skill 25. Each point adds 0.2% damage. If your body is down and you have 100 Breath, it gets up by itself at the start of your turn with 40% of your max HP, three times in a fight at most. Each time leaves a scar: 12% more damage until the fight is over. Tear Loose (level 10) takes no turn: you tear yourself out of your body and strike for 40% of your attack, and for up to 160% more, the more health your body has lost. It is ready again 5 turns later.',
  },
  ferryman: {
    name: 'Coins', icon: '🪙', max: 4,
    short: 'Every turn outside leaves a Coin on the foe. Step back into your body and collect.',
    long: 'Every turn that you end out of your body leaves a Coin on the foe, 4 at most, and each of them adds 5% damage. Step back into your body yourself and you collect them: 40% of your attack and 4% of your max HP for each, and from 2 Coins on a candle lights again (not in the ring). If the last candle puts you back, the Coins stay where they are. If your body is down, a Coin pays for a turn when the last candle flickers. The Crossing (level 10) takes no turn: you blow out a candle, step out and take the foe with you. It does not strike this turn, and 2 Coins lie on it. You need two candles, and it is ready again 8 turns later.',
  },
  shorewalker: {
    name: 'The beach', icon: '🐚', max: 5,
    short: 'Every low tide leaves two things on the beach. You take one, and it is never a shell.',
    long: 'When a fight begins and every time the water goes out, two things lie on the beach, and you may take one of them for no turn: an anchor (120% of your attack), a barrel of rum (15% of your max HP), the ship\'s bell (the foe forgets the move it has announced), an old net (it hits 30% softer for 2 turns), a locked chest (25% of your mana), one boot (50% of your attack and 2 Swell), a message in a bottle (your skills are ready 2 turns sooner) or wet gunpowder (burns for 40% of your attack every turn for 3 turns). What you leave there goes with the water. Everything you take adds 3% damage until the fight is over, for 5 things at most. The Sea Steps Back (level 10) takes no turn: the water goes out at once, three things lie there, and you may take two. It is ready again 7 turns later.',
  },
  rhymester: {
    name: 'Rhymes', icon: '🎵', max: 0,
    short: 'Strike with the same element twice in a row, and the second one rhymes.',
    long: 'A skill you wrote rhymes when it strikes with the same element as the skill you wrote and used before it: +25% damage. Then the pair is closed, and the next skill opens a new one. From level 10 you have the Refrain, for no turn and no mana: the last skill you used that you wrote happens again at 60%. It always rhymes, and it never breaks off a sentence. It does not sing Great Works.',
  },
  proofreader: {
    name: 'Corrections', icon: '🖍', max: 6,
    short: 'Every skill that finds what it reads leaves a Correction on the foe. The foe is mostly mistakes by then.',
    long: 'Whenever a skill you wrote finds on the foe what it reads, it leaves 1 Correction there, up to 6. For each of them the foe takes 3% more damage from you and hits you 2% softer. From level 10 you have Strike It Out, for no turn, with 3 Corrections or more: 35% of your attack for each of them, and the foe forgets the move it has announced and does not strike this turn. If the foe falls, the Corrections go on to the next one. It has made the same mistakes.',
  },
  moonherd: {
    name: 'The Moon', icon: '🌙', max: 6,
    short: 'The Moon grows every turn. When it is full, you open the gate, and it is high tide and low tide at once.',
    long: 'The Moon grows by 1 every turn and by 1 more whenever the tide turns, and it is full at 6 (at 3 in the ring). Each step adds 2% damage. With a full Moon you may use Spring Tide (level 10), for no turn: for 3 turns it is high tide and low tide at once, so everything you do fits the tide, and every turn a wave breaks over the foe for 40% of your attack. Then the water goes out, and the Moon is new again.',
  },
  linebreaker: {
    name: 'The banner', icon: '🚩', max: 5,
    short: 'Plant a banner. Everybody by it fights better, and better every turn. Then pull it out and charge.',
    long: 'Plant the Banner (level 10) costs 1 Command and no turn. For every turn the banner has stood, 5 at most, you and your party deal 4% more damage and take 3% less, and by it an order reaches everybody: Strike! for 4 Command, Shields up! for 1. It falls when you fall back, and when an announced blow wounds you while you are not defending. Charge! takes it up again: 40% of your attack for every turn it has stood, and no turn spent. You can plant another 3 turns later.',
  },
  tactician: {
    name: 'The plan', icon: '🗺', max: 5,
    short: 'Write down three turns. Every step that comes true pays, and the last one pays most.',
    long: 'A plan (level 10) is three steps, one for each turn: Attack, a skill or Defend. The first thing you do in a turn is the step. When it comes true, it hits 20% harder, or a Defend gives a shield of 6% of your max HP. After the third step the plan ends the way its last step says: a blow of up to 150% of your attack, mana and quicker skills, or a shield and health; three different steps are worth two and a half times as much as the same one three times. You gain 1 Command. A Defend that was planned for the turn of an announced blow takes 60% off what is left of it, the foe loses its footing, and you gain 2 Command. Do something else, and the plan is torn up. Countermand (3 Command, no turn) makes the foe forget what it was about to do.',
  },
};

const FORM_NAME: Record<string, string> = { human: 'own shape', bear: 'Bear form', wolf: 'Wolf form', tree: 'Tree form' };

/** The chips the fight screen shows for your mechanic right now. */
const harmony = (cm: ClassMech) => Math.round(100 * (0.4 + (cm.x?.['harmony:rise'] ?? 0) * Math.min(3, cm.hr ?? 0) + (cm.h === 'atk' ? cm.x?.['harmony:sup'] ?? 0 : 0)));
export function mechChips(cm: ClassMech | null | undefined, role: string | null | undefined, turn = 0): { icon: string; text: string; title: string }[] {
  if (!cm) return [];
  const out: { icon: string; text: string; title: string }[] = [];
  const info = role ? ROLE_MECH[role] : undefined;   // the new classes' subclasses show through their class chips
  if ((cm.k === 'steam' || cm.k === 'flask') && cm.c === 'artificer') {
    // v0.35.1: the boiler is there before any subclass is.
    out.push({ icon: '⚙', text: `Pressure ${cm.n ?? 0}/${10 + (cm.x?.['press:cap'] ?? 0)}`, title: CLASS_MECH.artificer.long });
  } else if (cm.kn) {
    // v0.35.2: oaths too.
    out.push({ icon: '⚖', text: `Weight ${cm.n ?? 0}/10`, title: (role && ROLE_MECH[role] ? ROLE_MECH[role] : CLASS_MECH.oathsworn).long });
    if ((cm.sh ?? 0) > 0) out.push({ icon: '🙈', text: `Shame · ${cm.sh}`, title: 'Broke an oath: deals 20% less damage and cannot swear another one yet' });
    if ((cm.sw ?? 0) > 0) out.push({ icon: '📜', text: `By my word · ${cm.sw}`, title: 'Every Weight counts double, and nothing can break the oath' });
  } else if (cm.oh !== undefined) {
    // v0.35.3: a Twinsoul: who is out, how the one inside is doing.
    const night = cm.a === 'n', riven = cm.k === 'riven', top = riven ? 6 : 5, long = (role && ROLE_MECH[role] ? ROLE_MECH[role] : CLASS_MECH.twinsoul).long;
    if ((cm.sd ?? 0) > 0) out.push({ icon: '🌗', text: `Side by Side · ${cm.sd}`, title: 'Both souls are out: every skill is open, the damage is shared and the other one strikes too' });
    else out.push(night ? { icon: '🌙', text: 'the Night is out', title: long } : { icon: '☀', text: 'the Day is out', title: long });
    if ((cm.al ?? 0) > 0) out.push({ icon: '🕯', text: __t('alone'), title: 'The other soul has fallen: this one hits harder, but it is the last' });
    else {
      out.push({ icon: night ? '☀' : '🌙', text: `inside: ${Math.round((100 * (cm.oh ?? 0)) / Math.max(1, cm.om ?? 1))}% HP`, title: 'Health of the soul inside. When the one who is out falls, this one stands up' });
      out.push(riven ? { icon: '💢', text: `Grudge ${cm.n ?? 0}/${top}`, title: long } : { icon: '💤', text: `Rest ${cm.n ?? 0}/${top}`, title: long });
    }
  } else if (cm.c === 'marshal') {
    // v0.35.4: a Marshal: Command, and whether a plan is under way.
    out.push({ icon: '🚩', text: `Command ${cm.n ?? 0}/5`, title: (role && ROLE_MECH[role] ? ROLE_MECH[role] : CLASS_MECH.marshal).long });
    if (cm.pl) out.push({ icon: '🗺', text: `a plan · ${cm.ps ?? 0}/3`, title: 'Three steps on paper. When all three have come true, something happens' });
  } else if (cm.c === 'hourkeeper') {
    // v0.35.5: an Hourkeeper: the Sand in the glass, and what is owed.
    out.push({ icon: '⏳', text: `Sand ${cm.n ?? 0}/${6 + (cm.x?.['sand:cap'] ?? 0)}`, title: CLASS_MECH.hourkeeper.long });
    if (cm.db?.length) out.push({ icon: '⌛', text: `owes a turn: ${cm.db.length}`, title: 'Took turns that were not there yet. Whoever fights them may take those turns back' });
  } else if (cm.c === 'deathless') {
    // v0.35.7: a Deathless: the candles, where they are, and what the subclass collects.
    out.push({ icon: '🕯️', text: `Candles ${cm.wk ?? 0}/${cm.wm ?? 3}`, title: CLASS_MECH.deathless.long });
    if (cm.bo) out.push({ icon: '⚰️', text: 'the body is down', title: 'Nobody can hurt them now. They fall when the last candle goes out' });
    else if (cm.gh) out.push({ icon: '👻', text: 'out of the body', title: 'Hits harder, and only half of every blow finds them' });
    if (cm.k === 'breath') {
      out.push({ icon: '🌬', text: `Breath ${cm.n ?? 0}/100`, title: ROLE_MECH.revenant.long });
      if (cm.sc) out.push({ icon: '✚', text: `scars: ${cm.sc}`, title: 'Each scar adds 12% damage until the fight is over' });
    }
    if (cm.k === 'coins') out.push({ icon: '🪙', text: `Coins ${cm.n ?? 0}/${4 + (cm.x?.['coin:cap'] ?? 0)}`, title: ROLE_MECH.ferryman.long });
  } else if (cm.c === 'unwritten') {
    // v0.35.9: an Unwritten: the sentence, what would rhyme, the Corrections on the foe.
    out.push({ icon: '✒️', text: `Words ${cm.n ?? 0}/${5 + (cm.x?.['words:max'] ?? 0)}`, title: CLASS_MECH.unwritten.long });
    if (cm.k === 'verse' && cm.ut) out.push({ icon: '🎵', text: 'a rhyme is open', title: ROLE_MECH.rhymester.long });
    if (cm.k === 'proof' && cm.um) out.push({ icon: '🖍', text: `Corrections ${cm.um}/${6 + (cm.x?.['red:max'] ?? 0)}`, title: ROLE_MECH.proofreader.long });
  } else if (cm.c === 'tidecaller') {
    // v0.35.8: a Tidecaller: how the water stands, the Swell, and what the subclass has.
    if (cm.st) out.push({ icon: '🌊', text: 'Spring Tide', title: 'It is high tide and low tide at once' });
    else if (cm.wa === 'h') out.push({ icon: '🌊', text: 'High tide', title: CLASS_MECH.tidecaller.long });
    else out.push({ icon: '🏖️', text: 'Low tide', title: CLASS_MECH.tidecaller.long });
    out.push({ icon: '💧', text: `Swell ${cm.n ?? 0}/${5 + (cm.x?.['swell:cap'] ?? 0)}`, title: 'Breaks over the foe when the water comes in, and heals them when it goes out' });
    if (cm.k === 'beach' && cm.pk) out.push({ icon: '🐚', text: `from the beach: ${cm.pk}`, title: ROLE_MECH.shorewalker.long });
    if (cm.k === 'moon') out.push({ icon: '🌙', text: `Moon ${cm.mo ?? 0}/${cm.rg ? 3 : 6}`, title: ROLE_MECH.moonherd.long });
  } else if (cm.c === 'augur') {
    // v0.35.6: an Augur: the Certainty, and how many omens lie there. Whoever fights them knows no more than when they are due.
    out.push({ icon: '👁', text: `Certainty ${cm.n ?? 0}/${5 + (cm.x?.['sure:cap'] ?? 0)}`, title: CLASS_MECH.augur.long });
    if (cm.aw?.length) out.push({ icon: '☽', text: `omens: ${cm.aw.length}`, title: 'Cards that lie face down. Each of them says what somebody is going to do. If it is right, it strikes' });
  } else if (info && info.max) {
    const max = info.max + (cm.x?.[`${cm.k}:cap`] ?? 0) - (cm.x?.[`${cm.k}:need`] ?? 0);
    out.push({ icon: info.icon, text: `${info.name} ${cm.n ?? 0}/${max}`, title: info.long });
  } else if (info && cm.k === 'attune') {
    out.push({ icon: info.icon, text: cm.el ? `Reactions · last: ${elWord(cm.el)}` : 'Reactions', title: info.long });
  } else if (info && cm.k === 'harmony') {
    out.push({ icon: info.icon, text: cm.h === 'sup' ? `Harmony: attack next (+${harmony(cm)}%)` : cm.h === 'atk' ? `Harmony: support next (+${harmony(cm)}%)` : 'Harmony', title: info.long });
  } else if (info) {
    out.push({ icon: info.icon, text: info.name, title: info.long });
  }
  if (cm.c === 'necromancer') out.push({ icon: '💀', text: `Souls ${cm.so ?? 0}/6${cm.und ? ' · Undying spent' : ''}`, title: CLASS_MECH.necromancer.long });
  if (cm.c === 'druid') {
    const lock = Math.max(0, (cm.lock ?? 0) - turn);
    out.push({ icon: '🐾', text: `${FORM_NAME[cm.form ?? 'human']}${lock > 0 ? ` · shift in ${lock}` : ''}`, title: CLASS_MECH.druid.long });
  }
  if (cm.song) out.push({ icon: '🎵', text: `${cm.song.name} · crescendo ${cm.song.cres}/${5 + (cm.x?.['song:cap'] ?? 0)}`, title: CLASS_MECH.bard.long });
  if (cm.bl) out.push({ icon: '☣', text: `Blight ×${cm.bl.n} · ${cm.bl.t}`, title: 'Blight eats at the foe every turn, harder with each stack.' });
  if (cm.hot) out.push({ icon: '🌿', text: `Regrowth ${Math.round(cm.hot.p * 100)}% · ${cm.hot.t}`, title: 'Heals you at the end of each of your turns.' });
  return out;
}

/** v0.17.2: the subclasses of the Necromancer, Druid and Bard (their class mechanic shows as its own chip). */
export const NEW_ROLE_MECH: Record<string, MechInfo> = {
  bonelord: { name: 'Legion', icon: '🦴', short: 'Up to 3 raised dead at once; Souls feed them.',
    long: 'Up to three of your raised dead fight at once (other Necromancers: two); raising a fourth crumbles the oldest. Raising one spends all your Souls on it: +15% power and +1 turn per Soul. Your raised dead hit 15% harder.' },
  plaguebringer: { name: 'Blight', icon: '☣', short: 'Spells stack Blight that rots the foe every turn.',
    long: 'Blight skills add a stack of Blight to the foe (up to 6): at the end of each of your turns it takes poison damage from every stack, and the stacks fade after 4 turns without a fresh one. Blight at work also gathers Souls. You deal 20% more damage and pierce 5% of spell resistance, with 5% less health.' },
  wildshaper: { name: 'Beast shapes', icon: '🐻', short: 'Bear to hold, Wolf to tear.',
    long: 'Wildshaper skills shift you into Bear form (shifting gives a shield of 15% of your max HP) or Wolf form (your next hit is a critical hit). More health and damage, less mana recovery.' },
  grovewarden: { name: 'Grove', icon: '🌳', short: 'Tree form, healing over time, roots.',
    long: 'Tree form roots you: heals and shields 30% stronger, 3% of your health back every turn, and 15% less damage taken, but physical skills 30% weaker. Regrowth heals you (or the party) at the end of every turn. Healing power +25%, damage 10% lower.' },
  skald: { name: 'War songs', icon: '🥁', short: 'Basic hits add Crescendo to your song.',
    long: 'Every basic attack that lands adds 1 Crescendo to the song you are playing, on top of the one it gains every turn, so a Skald reaches a full Crescendo twice as fast. More health, armor and damage.' },
  trickster: { name: 'Dissonance', icon: '🎭', short: 'Every song pulse may charm the foe.',
    long: 'Every pulse of your songs has an extra 10% chance (more with charming songs) to leave the foe charmed, so it misses its next attack. More dodge and damage, a little less health.' },
};

/** Class-wide mechanics of the classes added in v0.17.2. */
export const CLASS_MECH: Record<string, MechInfo> = {
  necromancer: {
    name: 'Souls', icon: '💀', max: 6,
    short: 'Raise the dead; souls from fallen foes feed them and keep you alive.',
    long: 'Every foe that falls gives a Soul, and so does every turn your raised dead or your blight are at work (max 6). Undying: once a fight, a killing blow with 3+ Souls leaves you standing, spending them all to heal 6% per Soul. Blood magic: some spells cost a share of your health as well as mana.',
  },
  druid: {
    name: 'Shapeshift', icon: '🐾',
    short: 'Skills shift you between forms; each form changes how you fight.',
    long: 'Form skills shift you into their form as you use them: Bear (25% less damage taken, 10% less dealt), Wolf (20% more damage, 10% extra critical chance, 10% more damage taken) or Tree (heals and shields 30% stronger, regain 3% HP a turn, 15% less damage taken, physical skills 30% weaker). In Bear and Wolf form your claws strike with your spell attack; a spell shifts you back to your own shape. After a shift you cannot change form again for 2 turns. Every shift sheds your bleeding, burning and poison.',
  },
  bard: {
    name: 'Songs', icon: '🎵',
    short: 'A song pulses every turn and builds to a crescendo; a Finale cashes it in.',
    long: 'A song skill starts a song that plays while you fight: at the end of each of your turns it pulses (party blessings, healing, damage or curses on the foe) and grows its Crescendo by 1 (max 5), each step making the pulse 20% stronger. Starting another song resets the Crescendo. A Finale ends the song: +30% per Crescendo. Being dazed or stunned breaks the song.',
  },
  mimic: {
    name: 'Echoes', icon: '👥',
    short: 'Live through a special move and win, and it is yours; throw it back at the right moment and it cancels theirs.',
    long: 'Every special move a foe makes while you fight it is yours after the win: it lands in your Echo book on the Skills page, and Echoes have slots of their own (1, then 2 at level 6, 3 at 14, 4 at 26). The last guardian of every dungeon teaches a great Echo, stronger than the common ones, with one more slot from level 10. Clash: use an Echo in the same turn the foe is about to make that very move, and yours is 50% stronger, its move and its strike are lost, and its Poise cracks twice. In the ring an Echo clashes with the last skill your rival used.',
  },
  artificer: {
    name: 'Pressure', icon: '⚙', max: 10,
    short: 'The boiler heats up with every turn and every skill. Let the steam out in time, or it lets itself out.',
    long: 'You gain 1 Pressure every turn and 1 more for every skill (max 10). Every point makes your machines 8% stronger and your mixtures 5%. When it reaches the top, the boiler bursts at the start of your turn: 50% of your attack for every point to the foe, 18% of your own max HP to you (never the last of it), and dents in every machine. Defending lets 2 out. Vent the Boiler lets out all of it in one blow, from 3 Pressure up. Machines are creatures you build with skills; use the same skill again and the machine gets another part.',
  },
  oathsworn: {
    name: 'Oaths', icon: '📜', max: 10,
    short: 'You swear an oath as the fight begins. Every turn you keep it makes you heavier; breaking it hurts.',
    long: 'You bring three oaths into a fight and stand under one at a time. The first is sworn before the first blow; swearing another takes no turn. Each says what you will not do: fall back, Defend, reach for your belt, let your health fall below half. Every turn you keep it adds 1 Weight (max 10), and each Weight is worth 3% damage with one seal, up to 6% with four; the harder an oath is to keep, the more seals it has. Break it by accident and the Weight falls on you: 2.5% of your max HP for each, and Shame for 3 turns (20% less damage, no new oath). The oath book on the Skills page counts the fights won with each oath: at 10, 50 and 200 it gets a star, worth 5% of its Weight.',
  },
  twinsoul: {
    name: 'Two souls', icon: '🌗', max: 5,
    short: 'The Day and the Night share your body, each with a health bar of its own. Once a turn they change places.',
    long: 'Two people live in you. The Day hits 10% harder, the Night takes 10% less damage, and in its own hour of the world each of them is twice as good at it. Each has a health bar as long as yours. Once a turn they can change places, and it takes no turn; the one inside heals 3% of your max HP a turn, gains 1 Rest (max 5), and its bleeding, burning and poison wait with it. The first blow after a change is 10% stronger for each Rest. Some skills belong to the Day, some to the Night: press one and they change places for it. When one of them falls, the other stands up at once and fights alone, 15% harder, with no more changes. You fall when both have fallen.',
  },
  augur: {
    name: 'The hand and the omens', icon: '🃏', max: 5,
    short: 'Your skills are a deck of cards. You hold three of them, and every card can also say what the foe is about to do.',
    long: 'Your equipped skills are shuffled into a deck, and you hold 3 of them. A card you play goes away for 2 turns at least, and at the start of every turn your hand is full again, so nothing has a cooldown. With fewer than 5 skills two plain cards fill up the deck. From level 4 you can lay a card face down once a turn: say what the foe will do, strike, make a special move or nothing, and when, this turn or the next, from level 8 also the turn after that. It costs the mana of the card and no turn. If you are right, the card strikes by itself, the harder the bolder the guess, and you gain 1 Certainty, 5 at most. If you are wrong, nothing happens and you lose 1. Each Certainty adds 4% damage.',
  },
  hourkeeper: {
    name: 'Sand', icon: '⏳', max: 6,
    short: 'Sand runs into your glass every turn. Turn the glass over, and a turn that went badly is taken back.',
    long: 'You start a fight with 1 Sand and gain 1 every turn, 6 at most. For 2 Sand you take back the last turn; from level 4 two turns for 3, from level 8 three turns for 4. It takes no turn. 60% of the health you have lost since then comes back, bleeding, burning and poison are gone, a shield the foe has put up since then is gone too, and a blow of yours that missed lands after all. The turns you take back are forgotten, so the same ones cannot be taken back twice.',
  },
  deathless: {
    name: 'Candles', icon: '🕯️', max: 3,
    short: 'Step out of your body and fight as a ghost for as long as your candles burn. A blow that kills you only fells your body.',
    long: 'You start a fight with 3 candles. Once a turn, and for no turn, you step out of your body or back into it. Outside you deal 20% more damage and blows go right through you, but you have no hands: no Defend and no belt. Your health stays in your body, and skills that heal you reach it there. Every turn that you end outside costs a candle, and when the last one goes out, you are back in your body. In your body a candle lights again every 4 turns. A blow that would kill you only fells your body while a candle burns: you fight on until the candles are gone, and a kill gets your body up again with 35% of your max HP. In the ring you have 2 candles, none of them lights again, and half of every blow still finds you outside.',
  },
  unwritten: {
    name: 'The sentence', icon: '✒️', max: 5,
    short: 'You have no skills. You join two pages of your Combo book into one, give it a title, and then it is a skill.',
    long: 'At the desk on the Skills page you join two pages of your Combo book. The first page says which state on the foe the skill reads and cashes in, and how it strikes. The second page says with which element it strikes and what it leaves on the foe. So one skill can leave what the next one reads. Each time a skill finds what it reads, your sentence grows by a Word, up to 5, and each Word adds 5% to the damage of the next skill you wrote. A skill that finds nothing begins a new sentence. A grand combo as the second page makes a Great Work (one from level 25, two from level 45): it leaves nothing, takes the whole sentence, and hits 12% harder for each Word. Every 3 turns, and for no turn, you can Rewrite: the state on the foe becomes another one. Skill points buy inks, and an ink changes the skill you write with it.',
  },
  tidecaller: {
    name: 'The tide', icon: '🌊', max: 5,
    short: 'The water comes and goes by itself. Do what fits it, gather Swell, and be there when it turns.',
    long: 'A fight begins at low tide, and the tide turns every 4 turns (every 2 in the ring). At low tide your attacks and physical skills hit 20% harder. At high tide your spells hit 20% harder, your healing and your shields are 30% stronger, and foes hit you 10% softer. Whatever you do that fits the tide gathers 1 Swell, up to 5. When the water comes in, the Swell breaks over the foe: 25% of your attack for each. When it goes out, it takes your wounds along: 3.5% of your max HP for each, and no bleeding, burning or poison stays on you. Call the tide (key C) turns it at once and takes no turn. You can do that every 4 turns.',
  },
  marshal: {
    name: 'Command', icon: '🚩', max: 5,
    short: 'Shout an order between two blows: act once more, guard, or turn every hand to one foe.',
    long: 'You start a fight with 2 Command and gain 1 every turn, 5 at most. Once a turn you can give an order; it takes no turn. Strike! makes somebody act once more: you for 3 Command, your companion or a hero of your party for 2. Shields up! (level 4) costs 1: you guard this turn and get a shield of 5% of your max HP. Focus! (level 8) costs 1: this turn and the next two, every new hand that strikes this foe, yours, a companion\'s or a friend\'s, makes all blows on it 8% stronger, 5 hands at most.',
  },
};
