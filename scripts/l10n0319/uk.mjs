// Ukrainian of v0.41.4 (0319): [English, Ukrainian].
export const UI = [
  // The fight
  ["{0} has just stepped up. Until this turn ends the others strike only from the flank and cannot knock you out.",
    "Уперед щойно вийшов новий ворог: {0}. До кінця цього ходу вороги б’ють лише з флангу й не можуть збити вас із ніг."],
  ["All of them act every turn: those at your flank strike at {0}% strength, the one in front strikes in full. When the one in front falls, the next steps up.",
    "Усі вони діють щоходу: ті, що з флангу, б’ють на {0}% сили, а той, що попереду, на повну. Коли він падає, уперед виходить наступний."],
  ["{0}, {1} more from this place answer its call. They are there from the first turn, strike you from the flank every turn at {2}% strength, and step up one by one with {3}% of their health when the one in front falls. Each adds {4}% of its own XP and gold to the reward and {5} turns to the limit.",
    "{0} на його поклик відгукуються інші монстри цього місця: {1}. Вони поруч із першого ходу, щоходу б’ють вас із флангу на {2}% сили й по одному виходять уперед із {3}% свого здоров’я, коли той, що попереду, падає. Кожен додає до нагороди {4}% свого досвіду й золота, а до ліміту ще стільки ходів: {5}."],
  // The guide
  ["<strong>No knockout before you can act.</strong> An ambusher's first strike can wound you but never knocks you out, so every fight gives you at least one turn: fight, drink, or flee. When the monster in front of you falls and others fight on, <strong>nothing they do knocks you out until that turn is over</strong>.",
    "<strong>Ніякої поразки, поки ви не діяли.</strong> Перший удар засідника може поранити, але ніколи не збиває вас із ніг, тож кожен бій дає вам принаймні один хід: битися, полікуватися чи втекти. Коли монстр перед вами падає, а інші б’ються далі, <strong>до кінця цього ходу вони не можуть збити вас із ніг</strong>."],
  ["<strong>All at once</strong>: the fight says at once how many there are, and in turn 1 all of them take their places around you. Only those who hear the noise later, or are called, come in the turn the fight screen shows.",
    "<strong>Усі разом</strong>: бій одразу каже, скільки їх, і в 1-й хід усі вони займають місця навколо вас. Лише ті, хто почув шум пізніше або кого покликали, приходять у той хід, який показує екран бою."],
  ["<strong>Every monster acts every turn</strong>: the one in front strikes in full or does what it has announced, and each one at your flank strikes at <strong>30%</strong> of its strength (50% while a pack leader stands in front of you). Dodge, Defend, shields and armor all work on these blows. While they are still out of reach of you, they come closer together with the one in front, and what stops that one stops them all.",
    "<strong>Кожен монстр діє щоходу</strong>: той, що попереду, б’є на повну або робить те, про що попередив, а кожен із флангу б’є на <strong>30%</strong> своєї сили (50%, доки перед вами стоїть ватажок зграї). Ухилення, захист, щити й обладунок діють і проти цих ударів. Поки вони до вас не дістають, то підходять разом із тим, що попереду, а що зупиняє його, зупиняє їх усіх."],
  ["<strong>The turn of a kill</strong>: when the one in front falls, the others go on. The one that steps up still strikes as if from the flank that turn, one that bursts out of cover does not strike yet, and nothing knocks you out until the turn is over.",
    "<strong>Хід убивства</strong>: коли той, що попереду, падає, інші б’ються далі. Той, хто виходить уперед, цього ходу ще б’є, як із флангу, а той, хто вискочив зі сховку, ще не б’є. До кінця ходу ніщо не збиває вас із ніг."],
];

export const NOTES = [
  ["All at Once", "Усі разом"],
  ["In a fight with several monsters, every one of them now acts every turn, alone and in a party. Before, a pack came one by one, and after a kill the others stood still until the next turn.",
    "У бою з кількома монстрами кожен із них тепер діє щоходу, і наодинці, і в загоні. Раніше зграя сходилася по одному, а після вбивства інші стояли без діла до наступного ходу."],
  ["The whole pack takes its places around you in turn 1 and strikes from turn 2. So you can turn on any of them, and your splashing combos reach them, from the start.",
    "Уся зграя займає місця навколо вас у 1-й хід і б’є з 2-го. Тож від самого початку ви можете взяти за ціль будь-кого з них, і ваші комбо, що перекидаються на інших, до них дістають."],
  ["Blows from the flank are a little lighter for it: 30% of a monster's strength, 50% while a pack leader stands (before: 35% and 60%).",
    "Зате удари з флангу трохи легші: 30% сили монстра, 50%, доки стоїть ватажок зграї (раніше 35% і 60%)."],
  ["In the turn of a kill the others can wound you, but not knock you out.", "У хід убивства інші можуть вас поранити, але не збити з ніг."],
  ["The picture shows it: each monster at your flank leaps at you when it strikes.", "Це видно й на картині: кожен монстр із флангу кидається на вас, коли б’є."],
];

export const CODE = [
  ["l_pack_keeps_step", "Ті, що з флангу, підходять разом із ним.", "Those at the flank close in with it."],
];

export const CONTENT = [
  ["It always brings its pack, and while it stands the pack strikes from your flank at 50% strength instead of 30%. Kill the leader first: it is the one in front of you.",
    "Він завжди приводить свою зграю, і доки він стоїть, зграя б’є з флангу на 50% сили замість 30%. Спершу вбийте ватажка: це той, що перед вами."],
];
