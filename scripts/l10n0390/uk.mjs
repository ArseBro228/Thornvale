// Ukrainian of 0390: the night the rivers came back. [English, Ukrainian]. The lands, monsters, loot, bounties and bridges come from scripts/rivers/ua.json
// (written by scripts/rivers/gen.ts), the waters from their two words, everything else stands here.
import { readFileSync } from 'node:fs';
import { NOUNS, WORDS } from '../ships/seawords.mjs';

const near = (f) => readFileSync(new URL(f, import.meta.url), 'utf8');
const ASH = 'Поза мисливськими угіддями самого міста кожен край довкола Попелохрестя має рівень від 35 до 40, а за мурами на тебе може напасти будь-хто.';

export const UI = [
  ["Six kingdoms fight over the ruins of the Empire of Vael, and the neutral <strong>Free City of Ashcross</strong> stands between them. Every hero picks a <strong>side</strong> once, at level 6 at the end of the story on Hearthmoor Isle. <strong>Ashcross is very dangerous for new heroes:</strong> beyond the city's own hunting ground every land around it is level 35 to 40, and anyone may attack you outside the walls. Around the capital of a kingdom lie 18 quiet lands of levels 6 to 13. Each side has an advantage and a drawback, listed in the table below.",
    "Шість королівств б’ються за руїни Імперії Ваель, а між ними стоїть нейтральне <strong>Вільне місто Попелохрестя</strong>. Кожен герой один раз обирає <strong>сторону</strong>, на 6 рівні, наприкінці історії на острові Гартмур. <strong>Для нових героїв Попелохрестя дуже небезпечне:</strong> поза мисливськими угіддями самого міста кожен край довкола має рівень від 35 до 40, а за мурами на тебе може напасти будь-хто. Довкола столиці королівства лежать 18 тихих країв 6-13 рівнів. Кожна сторона має перевагу й ваду, їх показано в таблиці нижче."],
  ["<strong>Between lands</strong> you take a long road from the <strong>world map</strong> (tap the land and press Set out). Close to a capital a long road takes <strong>about 10 minutes on foot</strong>, between the other lands 45 to 90, and only a few minutes on a good horse or, up to level {0}, with the crown's post (see Horses). On Hearthmoor Isle a newcomer walks the short roads in half the time: a minute and a half at most. It arrives at the land's first place, where something may be waiting. Pick any land you know of and the shortest known way is taken, one long road after another, or plan a route with your own stops in order. There are no level locks: you may go anywhere at your own risk (⚠ marks lands well above you). Turn back, or stop at the next land, any time.",
    "<strong>Між краями</strong> ведуть довгі дороги з <strong>мапи світу</strong> (торкнися краю й натисни «Вирушити»). Біля столиці довга дорога забирає <strong>близько 10 хвилин пішки</strong>, між іншими краями від 45 до 90, і лише кілька хвилин на доброму коні або, до рівня {0}, з коронною поштою (див. «Коні»). На острові Гартмур новачок долає короткі дороги вдвічі швидше: щонайбільше за півтори хвилини. Дорога приводить до першого місця краю, де на тебе може хтось чекати. Обери будь-який відомий край, і ти підеш найкоротшим відомим шляхом, однією довгою дорогою за іншою, або склади маршрут із власними зупинками. Обмежень за рівнем немає: іти можна куди завгодно на власний ризик (⚠ позначає краї, набагато сильніші за тебе). Повернути назад чи зупинитися в наступному краї можна будь-коли."],
  ["<strong>Rivers</strong> run along the borders of all kingdoms and around the crater. A road across one goes over a bridge, through a ford or straight through the water. Every border has <strong>one main bridge</strong>, drawn on the map with its name: it costs no extra time. A <strong>ford</strong> takes 20 minutes more on foot, and <strong>straight through the water</strong> takes an hour more. A horse makes that shorter too. The shortest way chooses the bridge when it is worth the way round, and the card of a land says which rivers you cross.",
    "<strong>Річки</strong> течуть уздовж кордонів усіх королівств і довкола кратера. Дорога через річку йде мостом, бродом або просто крізь воду. Кожен кордон має <strong>один головний міст</strong>, на мапі його намальовано разом із назвою: він не забирає зайвого часу. <strong>Брід</strong> додає 20 хвилин пішки, а дорога <strong>просто крізь воду</strong> цілу годину. На коні й це коротше. Найкоротший шлях веде через міст, коли заради нього варто зробити гак, а на картці краю написано, які річки ти перетинаєш."],
  ["The World map is big: drag or scroll it to explore, and press ⌂ Where am I to find your land again. Further lands are more dangerous. One more is drawn on the map, but no road leads there yet: the Unmapped North inside the Heartstone Crater.",
    "Мапа світу велика: тягни або гортай її, щоб досліджувати, і натисни ⌂ Де я, щоб знову знайти свою землю. Що далі земля, то вона небезпечніша. Ще одну намальовано на мапі, але дороги туди поки немає: Незвідана Північ усередині кратера Серцекаменя."],
  ["<strong>The sea chart.</strong> The sea is made of 739 <strong>waters</strong>, and a ship goes from one to the next, as you go from place to place on land. There are no roads: every water beside yours is open, as long as your ship can take it. Press <strong>Open the chart and set sail</strong> at the Harbour, then tap a water on the world map or choose a port. The quickest way is drawn, with the time and the food it takes. A voyage goes on by itself, also while you are away.",
    "<strong>Морська карта.</strong> Море поділене на 739 <strong>вод</strong>, і корабель іде від однієї до іншої, як ти на суші ходиш від місця до місця. Доріг немає: відкрита кожна сусідня вода, якщо твій корабель її витримає. Натисни в Гавані <strong>Відкрити карту й відплисти</strong>, а потім торкнися води на мапі світу або обери порт. Найшвидший шлях буде намальовано разом із часом і потрібною їжею. Плавання триває саме, навіть поки тебе немає."],
  ["🌊 The Night the Rivers Came Back", "🌊 Ніч, коли повернулися річки"],
  ["The Night the Rivers Came Back", "Ніч, коли повернулися річки"],
  ["In the Thornfall, forty years ago, the thorns drank the rivers of the empire dry, and the lands behind them were lost and crossed out on every map. This winter the dead Heartstone under Ashcross beat once, one single time. From the crater to the coast the thorns let go. The rivers ran back into their old beds along the borders and around the crater, and beside them rose 150 lost lands, 18 of them close around each capital.",
    "Сорок років тому, під час Тернопаду, терни випили річки імперії до дна, а краї за ними пропали, і їх викреслили з усіх мап. Цієї зими мертвий Серцекамінь під Попелохрестям ударив раз, один-єдиний раз. Від кратера до узбережжя терни розтиснулися. Річки повернулися у свої давні русла вздовж кордонів і довкола кратера, а поруч із ними піднялися 150 загублених країв, по 18 біля кожної столиці."],
  ["The sea drew back from every shore. Hearthmoor Isle lies further out now, with four lands of its own that nobody had walked since that night, and the far continents and islands are a longer way off. By morning the masons were out, and every border has one great bridge again. Nobody knows why the thorns let go.",
    "Море відступило від усіх берегів. Острів Гартмур лежить тепер далі, і на ньому є чотири землі, якими ніхто не ходив від часів Тернопаду, а до далеких континентів і островів дорога довша. На ранок мулярі вже були при ділі, і кожен кордон знову має один великий міст. Чому терни розтиснулися, не знає ніхто."],
  ["Watch that night again", "Подивитися на ту ніч ще раз"],
  ["Your steward has work for whoever is not afraid of bridges.", "Твій управитель має роботу для тих, хто не боїться мостів."],
  ["See the new world", "Побачити новий світ"],
  ["Stay free", "Лишитися вільним"],
  ["Very dangerous for new heroes. Beyond the city's own hunting ground, every land around Ashcross is level 35 to 40, and anyone may attack you outside the walls. Choose a kingdom if this is your first hero.",
    `Дуже небезпечно для нових героїв. ${ASH} Якщо це твій перший герой, обери королівство.`],
  ["over {0}", "мостом ({0})"],
  ["through a ford ({0}), 20 minutes each on foot", "бродом ({0}), по 20 хвилин пішки"],
  ["straight through the water ({0}), an hour each on foot", "просто крізь воду ({0}), по годині пішки"],
  ["Rivers on this way: {0}.", "Річки на цьому шляху: {0}."],
  ["Cross a main bridge between two kingdoms", "Перейди головним мостом між двома королівствами"],
  ["Cross a river without a bridge: at a ford, or straight through the water", "Перетни річку без мосту: бродом або просто крізь воду"],
  // the scene at login
  ["Forty years ago the thorns drank the rivers of the empire dry. The lands behind them were lost, and one by one we crossed them out on our maps.",
    "Сорок років тому терни випили річки імперії до дна. Краї за ними пропали, і один за одним ми викреслили їх зі своїх мап."],
  ["The Heartstone under Ashcross had been dead since the Thornfall. Nobody alive expected to hear it again.",
    "Серцекамінь під Попелохрестям був мертвий від самого Тернопаду. Ніхто з живих не сподівався почути його знову."],
  ["Then, one night, it beat. Once.", "І ось однієї ночі він ударив. Один раз."],
  ["From the crater to the coast, the thorns let go. And the water remembered the way.", "Від кратера до узбережжя терни розтиснулися. І вода згадала дорогу."],
  ["It pushed the old borders apart, and out of the dark between them rose the lost lands, wet and silent, as if they had only been asleep.",
    "Вона розсунула старі кордони, і з темряви між ними піднялися загублені краї, мокрі й тихі, наче просто спали."],
  ["The sea drew back from every shore. Hearthmoor Isle slipped away from the coast, and the far continents are further now.",
    "Море відступило від усіх берегів. Острів Гартмур відсунувся від узбережжя, і далекі континенти тепер ще далі."],
  ["By morning the masons were out. Every border has a great bridge again, and somebody has to be the first to cross it.",
    "На ранок мулярі вже були при ділі. Кожен кордон знову має великий міст, і хтось мусить перейти його першим."],
  // the people of the isle
  ["What happened the night the rivers came back?", "Що сталося тієї ночі, коли повернулися річки?"],
  ["I was awake. At my age one is. The old Heart beat once, and every thorn on every hedge let go of what it was holding. I heard it. It sounds like a room full of people breathing out.",
    "Я не спала. У моєму віці так буває. Старе Серце вдарило раз, і кожна тернина на кожному живоплоті відпустила те, що тримала. Я це чула. Так звучить повна кімната людей, коли всі разом видихають."],
  ["They drank those rivers forty years ago, dearie. The Lisle, the ones between the crowns, the one around the crater. All of it went down into the roots, and the lands behind the water went dark with it. Now the water is back in its beds, and the lands are back beside it.",
    "Вони випили ті річки сорок років тому, серденько. Лісл, ті, що між коронами, і ту, що довкола кратера. Усе пішло в коріння, а з ним згасли й краї за водою. Тепер вода знову у своїх руслах, і краї знову поруч із нею."],
  ["Why would the thorns let go?", "Чому терни могли відпустити?"],
  ["I say thorns grow where something was left unfinished. So perhaps something was finished. Or somebody down there opened a hand to take hold of something bigger.",
    "Я кажу, що терни ростуть там, де щось лишили незакінченим. То, може, щось закінчили. Або хтось там, унизу, розтиснув долоню, щоб ухопити щось більше."],
  ["I don't like either of them. Cross on the bridges, dearie, and look down while you do.", "Мені не подобається ні те, ні те. Ходи мостами, серденько, і дивися при цьому вниз."],
  ["Can a horse cross a river?", "Кінь може перейти річку?"],
  ["Any horse can. The question is whether she wants to. On a bridge she won't even notice. At a ford you lead her, and it costs you a while. Straight through the deep water, you swim beside her and she never forgives you.",
    "Будь-яка коняка може. Питання, чи хоче. На мосту вона річки й не помітить. Бродом ти ведеш її за вуздечку, і це забирає час. А просто крізь глибоку воду ти пливеш поруч, і вона тобі цього ніколи не пробачить."],
  ["Every border has one big bridge. If your road goes near it, take it. Your horse will thank you, and so will your boots.",
    "На кожному кордоні є один великий міст. Якщо твоя дорога йде поблизу, їдь ним. Коняка тобі подякує, і чоботи теж."],
  ["Are there fish in the rivers that came back?", "А в річках, що повернулися, є риба?"],
  ["That's what keeps me up. Forty years without a drop in them, and the first morning there were trout. Big ones. Trout don't fall out of the sky.",
    "Ото ж бо мені й не спиться. Сорок років у них не було ані краплі, а першого ж ранку плавала форель. Здоровенна. Форель із неба не падає."],
  ["Take a rod with you when you sail. Every land on a river has a good bank now, and the crayfish there have never seen a hook.",
    "Як відпливатимеш, візьми вудку. Кожен край на річці має тепер добрий берег, а раки там зроду гачка не бачили."],
  ["Is the far shore further than it was?", "Той берег тепер далі, ніж був?"],
  ["It is. I have the figures in the book and I have checked them four times. The night the Heartstone beat, the coast stepped back from us like a man who has seen the bill.",
    "Далі. Цифри є в книзі, я звірив їх чотири рази. Тієї ночі, коли вдарив Серцекамінь, узбережжя позадкувало від нас, наче чоловік, який побачив рахунок."],
  ["New water, no charts. Four pieces of the isle nobody had walked since the Waking came up out of the shallows the same night. Gull Meadows, Driftwood Shore, Cloudberry Moor, Beacon Hill. My grandfather drew them once. We thought he drank.",
    "Нова вода, а мап нема. Тієї ж ночі з мілин піднялися чотири шматки острова, якими ніхто не ходив від самого Пробудження. {{Gull Meadows}}, {{Driftwood Shore}}, {{Cloudberry Moor}}, {{Beacon Hill}}. Мій дід колись їх малював. Ми думали, що він п’є."],
  // the journal
  ["There is no bridge and no ford on this road. You look for a quiet stretch of the river and swim.", "На цій дорозі немає ні мосту, ні броду. Ти шукаєш тихе місце на річці й пливеш."],
  ["Your road crosses the river on {0}.", "Твоя дорога йде через річку мостом: {0}."],
  ["Your road goes through a ford. The water is cold, and you go slowly.", "Твоя дорога йде бродом. Вода холодна, тож ідеш повільно."],
];

export const NOTES = [
  ["The Heartstone under Ashcross beat once, and the rivers came back. At your first login a moving map shows how the old world became the new one, in under a minute. You can skip it and watch it again in the guide, under Chronicle.",
    "Серцекамінь під Попелохрестям ударив один раз, і річки повернулися. Коли ти вперше зайдеш у гру, рухома мапа менш ніж за хвилину покаже, як старий світ став новим. Її можна пропустити й подивитися ще раз у посібнику, у вкладці «Хроніка»."],
  ["The main continent has grown by 150 lands. Around the capital of every kingdom lie 18 new ones of levels 6 to 13 with short roads of about 10 minutes, so a new hero has a home to grow up in. The other 42 lie along the borders. They have monsters, loot, bounties and places to gather of their own.",
    "Головний континент побільшав на 150 країв. Довкола столиці кожного королівства лежать 18 нових країв 6-13 рівнів із короткими дорогами, десь по 10 хвилин, тож новому героєві є де підрости вдома. Решта 42 лежать уздовж кордонів. У них свої монстри, здобич, нагороди й місця для збирання."],
  ["Rivers run along every border and around the crater. In the middle of every border stands one great bridge that costs no extra time. A ford takes 20 minutes more on foot, straight through the water an hour more. The card of a land says which rivers are on your way.",
    "Уздовж кожного кордону й довкола кратера течуть річки. Посередині кожного кордону стоїть один великий міст, що не забирає зайвого часу. Брід додає 20 хвилин пішки, а шлях просто крізь воду цілу годину. На картці краю написано, які річки в тебе на шляху."],
  ["The world is wider. The far side of the continent is a longer journey than before, the ocean is bigger with 105 new waters, and the other continents and islands lie further out. Every land you know kept its places, monsters and owners and only moved.",
    "Світ став ширшим. До далекого краю континенту дорога довша, ніж раніше, океан більший і має 105 нових вод, а інші континенти й острови лежать далі. Кожен край, який ти знаєш, зберіг свої місця, монстрів і власників і лише пересунувся."],
  ["Hearthmoor Isle has four new lands of levels 3 to 6: Gull Meadows, Driftwood Shore, Cloudberry Moor and Beacon Hill.",
    "На острові Гартмур є чотири нові краї 3-6 рівнів: {{Gull Meadows}}, {{Driftwood Shore}}, {{Cloudberry Moor}} і {{Beacon Hill}}."],
  ["The world map is drawn in a new way: dark, like an old engraving, with hills, rivers and shores in place of bright colours and round shapes.",
    "Мапу світу намальовано по-новому: темну, як стара гравюра, з пагорбами, річками й берегами замість яскравих барв і круглих форм."],
  ["Your steward has two new tasks about the rivers, from levels 8 and 10. Old Mag, Osric Harrow, Corwin Salt and Hobb Tanner on the isle have something to say about that night too.",
    "Твій управитель має два нові завдання про річки, з 8 і 10 рівнів. {{Old Mag}}, {{Osric Harrow}}, {{Corwin Salt}} і {{Hobb Tanner}} на острові теж мають що сказати про ту ніч."],
  ["Whoever chooses a side is warned about Ashcross now: beyond its own hunting ground every land there is level 35 to 40, and anyone may attack you. You can still choose it.",
    "Кожен, хто обирає сторону, бачить тепер попередження про Попелохрестя: поза його власними мисливськими угіддями кожен край там має рівень від 35 до 40, і напасти може будь-хто. Обрати його все одно можна."],
  ["The Southern Pass is gone from the map. No road ever led there.", "Південного Перевалу на мапі більше немає. Туди ніколи не вела жодна дорога."],
];

const ISLES = { Keelgrave: 'Могила Кілів', 'Oilcan Cay': 'Острівець Маслянка', Rumhollow: 'Ромова Западина', Saltlick: 'Солонець', Stumble: 'Спотик' };
const nouns = Object.values(NOUNS).flat(), words = Object.entries(ISLES).concat(Object.values(WORDS).flat());
const seas = [...near('../rivers/waters.txt').matchAll(/^\s*\((\d+), '((?:[^']|'')+)'/gm)].filter((m) => +m[1] > 634).map((m) => m[2].replaceAll("''", "'")).map((name) => {
  const noun = nouns.find(([en]) => name.endsWith(' ' + en)), word = words.find(([en]) => name === `${en} ${noun?.[0]}`);
  if (!word) throw new Error(`no Ukrainian for the water ${name}`);
  return [name, `${noun[1]} «${word[1]}»`];
});

export const CONTENT = [
  // A night yeti of the old draft went, its words with it.
  ...JSON.parse(near('../rivers/ua.json')).filter(([en]) => en !== 'Hill Yeti' && en !== 'It hunts in blizzards.'),
  ...seas,
  ["Kilnunder Timberwood", "Лісосіка «{{Kilnunder}}»"],
  ["Dwarfgate Timberwood", "Лісосіка «{{Dwarfgate}}»"],
  ["Where There Is No Bridge", "Там, де немає мосту"],
  ["You felt it too, I think. Everybody did. The dead Heartstone under Ashcross beat once, one single time, and all over the continent the thorns let go of the rivers they drank dry forty years ago. By morning there was water along every border, and behind the water lay lands our maps had already crossed out. The masons went out the same day, and every border has one great bridge again. Go and cross one. Come back and tell me whether it holds, and what they say about us on the other side.",
    "Гадаю, тебе це теж розбудило. Усіх розбудило. Мертвий Серцекамінь під Попелохрестям ударив раз, один-єдиний раз, і по всьому континенту терни відпустили річки, які випили сорок років тому. На ранок уздовж кожного кордону була вода, а за водою лежали краї, які наші мапи давно викреслили. Мулярі вийшли того ж дня, і кожен кордон знову має один великий міст. Піди й перейди один. Повернися й скажи мені, чи він тримається і що про нас говорять по той бік."],
  ["A bridge is a place where somebody can wait for you. The smugglers never use one, and in a war neither will we. There are fords on every border, where the water comes up to your belt, and with enough patience you can swim it anywhere. Cross a river away from the bridge, at a ford or straight through. Dry your boots before you come back in, please. The carpet is new.",
    "Міст це місце, де на тебе можуть чекати. Контрабандисти мостами не ходять, і на війні ми теж не ходитимемо. На кожному кордоні є броди, де вода сягає пояса, а як маєш терпець, річку можна переплисти будь-де. Перетни річку подалі від мосту, бродом чи просто крізь воду. І висуши чоботи, перш ніж заходити, будь ласка. Килим новий."],
  ["The river came back in one night and brought its fish with it. Bring a fishing rod: river fish and crayfish.",
    "Річка повернулася за одну ніч і принесла з собою рибу. Візьми вудку: тут річкова риба й раки."],
];
