// v0.35.8: the Tidecaller, the second class that is on no list. Everything about it that is data, English and Ukrainian side by side.
// high tide = приплив, low tide = відплив, the tide turns = вода повертає, Swell = Хвиля, the wave (that breaks) = вал, a find = знахідка, the beach = берег,
// Moon = Місяць (full = повня), Call the Tide = Покликати воду, The Sea Steps Back = Море відступає, Spring Tide = Велика вода, trident = тризуб, sou'wester = зюйдвестка,
// Shorewalker = Берегоброд, Moonherd = Місяцепас.
import { M, P, S } from './lib.mjs';

export const CLASS = { id: 'tidecaller', prefix: 'tc', name: ['Tidecaller', 'Хвилеклич'] };
const SWELL = ['Swell', 'Хвилі', 'вся ваша Хвиля'];
export const RES = { class: SWELL, shorewalker: SWELL, moonherd: SWELL };

// ---- skills of the class: [level, mana, cooldown, tome, gold (null = by level), points]
export const CLASS_SLOTS = [[1, 10, 4], [5, 15, 5], [10, 20, 7], [15, 24, 6], [22, 30, 7], [30, 50, 8, true], [38, 45, 9, true], [45, 60, 7, false, 7000, 2], [55, 65, 9, false, 10500, 2], [65, 95, 10, false, 15000, 2]];
export const CLASS_SKILLS = [
  ['Three Points', 'Три зубці', P, 'physical', 'You make all of them at once.', 'Ви наводите всі три аргументи одразу.', { mult: 1.5 }],
  ['Cold Feet', 'Холодні ноги', M, 'frost', 'The water is up to the knees already. Not to yours.', 'Вода вже по коліна. Не вам.', { mult: 1.4, weak: [0.2, 3] }],
  ['Sea Air', 'Морське повітря', S, 'frost', 'The doctor recommended it. Then he was washed away.', 'Його радив лікар. Потім лікаря змило.', { heal: 0.2, fx: { cleanse: 1 } }],
  ['Salt in the Wound', 'Сіль на рану', P, 'physical', 'It is very healthy. You have read that on a barrel.', 'Дуже корисно. Так написано на бочці.', { mult: 1.4, dot: [0.35, 3], fx: { low: 0.5 } }],
  ['The Water Comes Back', 'Вода повертається', M, 'frost', 'It always does. It had only forgotten something here.', 'Вона завжди повертається. Просто щось тут забула.', { mult: 1.6, fx: { swell: 1 } }],
  ['Haul It In', 'Тягніть!', P, 'physical', 'Something heavy. It swears.', 'Щось важке. Лається.', { mult: 1.7, stun: true }],
  ['Something Under the Keel', 'Щось під кілем', M, 'shadow', 'It is very long, and it is still going past.', 'Воно дуже довге. І досі пропливає.', { mult: 1.7, fx: { high: 0.8 } }],
  ['Everything That Floats', 'Усе, що плаває', P, 'physical', 'You throw it. You are in luck, a lot of things float.', 'Ви цим кидаєтеся. На щастя, плаває чимало.', { mult: 1.6, fx: { pour: 0.35 } }],
  ['The Seventh Wave', 'Сьома хвиля', M, 'frost', 'The first six were only looking around.', 'Перші шість лише роздивлялися.', { mult: 0.65, hits: 3, fx: { held: 0.15 } }],
  ['The Whole Sea, Please', 'Усе море, будь ласка', M, 'frost', 'You asked nicely. It is on its way.', 'Ви чемно попросили. Воно вже йде.', { mult: 2.2, stun: true, fx: { ebbs: 1 } }],
];

// ---- what a Tidecaller carries besides skills: always at hand, in no slot (scope 'kit')
export const KIT = [
  { id: 'sea_steps_back', level: 10, role: 'shorewalker', mana: 0, cd: 8, sk: ['The Sea Steps Back', 'Море відступає', S, 'physical', 'Much too far. It wants to show you something.', 'Аж надто далеко. Воно хоче вам щось показати.', { fx: { shoal: 1 },
    text: ['The water goes out at once, whatever the tide was, and low tide starts anew. Three things lie on the beach instead of two, and you may take two of them. It costs no turn.',
      'Вода негайно відходить, хоч би що було, і відплив починається спочатку. На березі лежать три речі, а не дві, і взяти можна дві. Не забирає ходу.'] }] },
  { id: 'spring_tide', level: 10, role: 'moonherd', mana: 0, cd: 0, sk: ['Spring Tide', 'Велика вода', S, 'frost', 'It has nothing to do with spring. It has a lot to do with you.', 'У календарі її немає. Зате є ви.', { fx: { spring: 1 },
    text: ['Only with a full Moon. For 3 turns it is high tide and low tide at once: everything you do fits the tide, and every turn a wave breaks over the foe for 40% of your attack. Then the Moon is new again. It costs no turn.',
      'Лише коли Місяць повний. 3 ходи тривають приплив і відплив водночас: усе, що ви робите, пасує до води, і щоходу на ворога падає вал на 40% вашої атаки. Потім Місяць знову молодий. Не забирає ходу.'] }] },
];

// ---- subclasses
export const ROLES = [
  { id: 'shorewalker', name: ['Shorewalker', 'Берегоброд'], role: ['Picks up what the sea leaves', 'Підбирає, що лишило море'],
    blurb: ['The sea takes a lot. It also puts things back, and it never looks where.', 'Море багато забирає. А дещо повертає, і ніколи не дивиться куди.'],
    effects: { dmg_pct: 0.1, hp_pct: 0.03, crit: 0.02 }, lead: 'atk_pct',
    drill: [['Wet Sand Every Morning', 'Щоранку по мокрому піску'], ['Shorewalker only. More attack.', 'Лише для Берегоброда. Більше атаки.'], 'atk_pct', 0.02],
    skills: [
      ['Mine Now', 'Тепер моє', P, 'physical', 'It is the oldest law of the sea. You wrote it down this morning.', 'Це найдавніший закон моря. Ви записали його сьогодні вранці.', { mult: 1.5, fx: { low: 0.4 } }],
      ['Rope and Tar', 'Мотузка й смола', P, 'physical', 'It holds ships together. It holds people together, too, but not in a good way.', 'Це тримає купи кораблі. Людей теж тримає, але їм не до душі.', { mult: 1.4, weak: [0.25, 3] }],
      ['Look What I Found', 'Гляньте, що я маю', P, 'physical', 'You are holding it by the wrong end. It works anyway.', 'Ви тримаєте це не з того кінця. Але діє.', { mult: 1.4, fx: { find: 1 } }],
      ['Somebody\'s Rudder', 'Чиєсь кермо', P, 'physical', 'They will notice. It takes them a while to turn round, though.', 'Вони помітять. Але розвертатися їм довго.', { mult: 1.7, stun: true }],
    ],
    trunk: {
      fork: [['Both Eyes on the Sand', 'Очі в пісок'], { 'beach:more': 1 }, ['You have not seen the sky for a week. It was probably still there.', 'Неба ви не бачили тиждень. Мабуть, воно на місці.'],
        ['A Good Arm', 'Влучна рука'], { 'beach:dmg': 0.4 }, ['Everything is a stone if you are quick enough.', 'Усе на світі камінь, якщо швидко кинути.']],
      combo: [['It Goes with the Other One', 'Пасує до тієї другої'], { 'combo:dmg': 0.05, 'pocket:dmg': 0.01 }, ['Nobody has seen the other one. You are sure of it.', 'Тієї другої ніхто не бачив. Але ви певні.']],
      curse: [['Something That Wants to Go Back', 'Те, що хоче назад'], { 'pocket:dmg': 0.03, 'beach:dmg': 0.3, hp_pct: -0.12 }, ['It is in your left pocket. It pulls to the south.', 'Воно в лівій кишені. Тягне на південь.']] } },
  { id: 'moonherd', name: ['Moonherd', 'Місяцепас'], role: ['Brings the moon home', 'Приганяє місяць додому'],
    blurb: ['Somebody has to bring it home in the morning. It does not come by itself.', 'Хтось мусить зранку пригнати його додому. Сам він не йде.'],
    effects: { dmg_pct: 0.06, heal_pow: 0.08, spen: 0.03 }, lead: 'skill_pct',
    drill: [['Counting It Every Night', 'Щоночі рахувати'], ['Moonherd only. Stronger skills.', 'Лише для Місяцепаса. Сильніші вміння.'], 'skill_pct', 0.02],
    skills: [
      ['Moonmilk', 'Місячне молоко', S, 'frost', 'It is cold and it glows. You have stopped asking the moon about it.', 'Холодне і світиться. Місяць ви вже не розпитуєте.', { heal: 0.14, fx: { lune: 1 } }],
      ['Whistle for It', 'Свиснути йому', M, 'arcane', 'It is far away, and it is not good at listening. Then it comes.', 'Воно далеко й не дуже слухається. А потім приходить.', { mult: 1.5, fx: { high: 0.5 } }],
      ['The Dark Side', 'Темний бік', M, 'shadow', 'It is just the side where you keep the shovel.', 'Просто там у вас стоїть лопата.', { mult: 1.5, dot: [0.35, 3] }],
      ['It Falls a Little', 'Він трохи падає', M, 'frost', 'Only a little. You catch it nearly every time.', 'Лише трохи. Ви майже завжди ловите.', { mult: 1.6, weak: [0.2, 3], fx: { lune: 1 } }],
    ],
    trunk: {
      fork: [['Half Full Already', 'Уже наполовину'], { 'moon:start': 2 }, ['You began last week. It was a quiet week.', 'Ви почали ще минулого тижня. Тиждень був спокійний.'],
        ['A Long Night', 'Довга ніч'], { 'moon:long': 1 }, ['Nobody has complained. They were asleep.', 'Ніхто не скаржився. Усі спали.']],
      combo: [['Two Shadows', 'Дві тіні'], { 'combo:dmg': 0.05, 'moon:dmg': 0.005 }, ['One of them is yours. You take turns.', 'Одна з них ваша. Ви чергуєтеся.']],
      curse: [['It Bites', 'Кусається'], { 'moon:dmg': 0.015, 'wave:dmg': 0.25, def_pct: -0.12 }, ['Only when it is thin. That is when you have to feed it.', 'Лише коли тонкий. Саме тоді його й треба годувати.']] } },
];
export const ROLE_SLOTS = [[10, 20, 5], [13, 20, 5], [16, 24, 6], [19, 26, 7]];

// ---- masteries: the four of the class, then two in each specialization
export const MASTERIES = [
  ['Walks Like on a Deck', 'Хода, як на палубі', { atk_pct: 0.08, skill_pct: 0.08 }],
  ['Never Quite Dry', 'Ніколи не сохне', { hp_pct: 0.12, heal_power: 0.08 }],
  ['Knows When to Duck', 'Знає, коли пригнутися', { skill_pct: 0.14, dodge: 0.03, def_pct: -0.06 }],
  ['Nets Full of Other Things', 'У сітях усе, крім риби', { loot_pct: 0.3, gold_pct: 0.15, xp_pct: 0.08 }],
];
export const TRUNK_MASTERIES = { first: 'm_walks_like_on_a_deck', m10: 'm_never_quite_dry', m15: 'm_knows_when_to_duck', m25: 'm_nets_full_of_other_things', dark: 'm_knows_when_to_duck' };

export const SPEC_SLOTS = [[20, 22, 5], [26, 34, 6], [33, 46, 7], [40, 65, 9, true]];
export const SPECS = [
  // ------------------------------------------------------------------ Shorewalker
  { id: 'harpooner', role: 'shorewalker', name: ['Harpooner', 'Гарпунник'], look: ['#c9d3dc', 'blade', 'arrow'], lead: ['atk_pct', 'pen'],
    desc: ['You never miss. Sometimes you hit something else.', 'Ви ніколи не хибите. Іноді влучаєте в щось інше.'],
    skills: [
      ['Line and All', 'Разом із линвою', P, 'physical', 'You had meant to let go of it.', 'Линву ви збиралися відпустити.', { mult: 1.6, dot: [0.35, 3] }],
      ['Reel', 'Підтягнути', P, 'physical', 'It is coming closer. This was a better idea from far away.', 'Воно ближчає. Здаля це здавалося кращою думкою.', { mult: 1.6, weak: [0.2, 3], fx: { low: 0.5 } }],
      ['Between the Third and Fourth Rib', 'Між третім і четвертим ребром', P, 'physical', 'You count aloud. It makes them nervous.', 'Ви рахуєте вголос. Їх це нервує.', { mult: 1.7, crit: true }],
      ['The White One', 'Той білий', P, 'physical', 'You have been after it for years. It turned out to be this one.', 'Ви роками його шукали. Виявляється, це він.', { mult: 1.8, exec: 0.3, emult: 3.0 }],
    ],
    masteries: [['Eye of the Needle', 'Голчане вушко', { pen: 0.06, crit: 0.02 }], ['Strong Back, Short Temper', 'Міцна спина, коротка думка', { atk_pct: 0.1, hp_pct: 0.05 }]],
    crown: { fork: [['A Longer Line', 'Довша линва'], { 'tide:long': 1 }, ['A Sharper Hook', 'Гостріший гак'], { 'tide:low': 0.12 }],
      grow: [['Notches on the Shaft', 'Зарубки на держаку'], { atk_pct: 0.08 }, 'wins', 400, 10, ['One of them is for a door. It moved.', 'Одна з них за двері. Вони ворухнулися.']],
      ring: { 'tide:low': 0.05 }, cap: ['The One That Did Not Get Away', 'Та, що не втекла'], high: [['It Was This Big', 'Отака завбільшки'], ['You need longer arms to tell it properly.', 'Щоб показати як слід, бракує рук.']],
      last: [['The End of the Line', 'Кінець линви'], { 'tide:low': 0.1, 'swell:cap': 1 }, ['Something is holding the other end. It is polite about it.', 'Хтось тримає другий кінець. Дуже чемно.']] } },
  { id: 'castaway', role: 'shorewalker', name: ['Castaway', 'Робінзон'], look: ['#c9a46a', 'leaf', 'flag'], lead: ['hp_pct', 'def_pct'],
    desc: ['Eleven years on a rock. You had it very comfortable in the end.', 'Одинадцять років на скелі. Під кінець там було дуже затишно.'],
    skills: [
      ['House of Planks', 'Хатка з дощок', S, 'physical', 'Four walls and a door. You lock it. It is a principle.', 'Чотири стіни й двері. Ви їх замикаєте. Це принципово.', { guard: true, shield: 0.18 }],
      ['Talking to a Coconut', 'Розмова з кокосом', S, 'physical', 'It agrees with you. It did not always.', 'Він із вами згоден. Не завжди так було.', { heal: 0.16, fx: { swell: 1 } }],
      ['Mark on the Wall', 'Позначка на стіні', P, 'physical', 'One for every day. Today gets a big one.', 'По одній на кожен день. Сьогоднішня велика.', { mult: 1.7, weak: [0.25, 3] }],
      ['A Ship! A Ship!', 'Корабель! Корабель!', P, 'physical', 'It does not stop. So you go to it. With the rock.', 'Він не спиняється. Тож ви йдете до нього. Зі скелею.', { mult: 1.9, stun: true, fx: { find: 1 } }],
    ],
    masteries: [['Eats Anything', 'Їсть усе', { hp_pct: 0.1, regen: 0.004 }], ['Shirt of Sailcloth', 'Сорочка з вітрила', { def_pct: 0.1, hp_pct: 0.05 }]],
    crown: { fork: [['Good Neighbour', 'Добрий сусід'], { 'beach:heal': 0.04 }, ['No Neighbours', 'Без сусідів'], { 'tide:calm': 0.08 }],
      grow: [['Days on the Rock', 'Дні на скелі'], { hp_pct: 0.09 }, 'long', 120, 10, ['You go back there sometimes. To rest from people.', 'Іноді ви туди повертаєтеся. Відпочити від людей.']],
      ring: { 'beach:heal': 0.01 }, cap: ['King of a Small Island', 'Король малого острова'], high: [['The Goat Remembers You', 'Коза вас пам\'ятає'], ['It was a hard goodbye. The goat was quite cheerful.', 'Прощатися було важко. Коза, щоправда, раділа.']],
      last: [['Message in a Bottle', 'Лист у пляшці'], { 'beach:more': 1, 'beach:heal': 0.03 }, ['You threw it in years ago. It says: do not come, it is lovely.', 'Ви кинули його ще тоді. Там написано: не приїздіть, тут чудово.']] } },
  { id: 'crabber', role: 'shorewalker', name: ['Crabber', 'Краболов'], look: ['#e2694a', 'scale', 'shield'], lead: ['def_pct', 'thorns'],
    desc: ['You and the crabs have an agreement. They read it differently.', 'У вас із крабами угода. Вони її читають інакше.'],
    skills: [
      ['Pinch', 'Щипок', P, 'physical', 'It is friendly. It also takes a finger.', 'Це дружньо. Але пальця нема.', { mult: 0.6, hits: 3 }],
      ['Sideways', 'Бочком', S, 'physical', 'Nobody expects it. You do not expect it either.', 'Ніхто такого не чекає. Ви самі не чекали.', { guard: true, shield: 0.14, fx: { counter: 0.5 } }],
      ['Boiling Water', 'Окріп', P, 'fire', 'It was meant for dinner. Dinner can wait.', 'Він був на вечерю. Вечеря зачекає.', { mult: 1.6, dot: [0.35, 3] }],
      ['The Pot Is Full', 'Повен кошик', P, 'physical', 'You tip it over. All of them have had a bad day.', 'Ви його перекидаєте. У всіх там був поганий день.', { mult: 0.6, hits: 4, fx: { low: 0.6 } }],
    ],
    masteries: [['Hard Outside', 'Зовні твердо', { def_pct: 0.1, thorns: 0.08 }], ['Soft Inside', 'Усередині м\'яко', { hp_pct: 0.1, res_all: 0.03 }]],
    crown: { fork: [['Two Big Claws', 'Дві великі клешні'], { 'beach:dmg': 0.35 }, ['Eight Small Legs', 'Вісім малих ніг'], { 'tide:call': 1 }],
      grow: [['Shells Outgrown', 'Тісні панцирі'], { def_pct: 0.08 }, 'long', 120, 10, ['You keep them all. The small one has a curtain.', 'Ви зберігаєте всі. На найменшому навіть завіска.']],
      ring: { 'tide:calm': 0.02 }, cap: ['Nobody Moves House Like You', 'Ніхто так не переїздить'], high: [['An Old Score with a Lobster', 'Рахунки з омаром'], ['It was about a rock. It is still about the rock.', 'Ішлося про камінь. І досі про нього.']],
      last: [['The Big One Under the Pier', 'Той великий під пірсом'], { 'tide:calm': 0.08, 'pocket:max': 1 }, ['It has a name. The harbour does not say it after dark.', 'Він має ім\'я. У порту його не кажуть потемки.']] } },
  { id: 'smuggler', role: 'shorewalker', name: ['Smuggler', 'Перемитник'], look: ['#8a86c2', 'moon', 'mask'], lead: ['dodge', 'double_strike'],
    desc: ['There is nothing in the barrel. There is nothing in the second barrel either.', 'У бочці нічого немає. У другій бочці теж нічого.'],
    skills: [
      ['Nothing to See', 'Тут нічого немає', P, 'shadow', 'You say it before anybody has looked.', 'Ви кажете це, поки ніхто ще й не глянув.', { mult: 1.5, dot: [0.35, 3] }],
      ['Two Lanterns for the Sea', 'Два ліхтарі, якщо морем', P, 'fire', 'It was three this time. That was a mistake, and it is burning.', 'Цього разу їх три. Це помилка, і вона горить.', { mult: 1.6, fx: { swell: 1 } }],
      ['False Bottom', 'Подвійне дно', P, 'physical', 'They fall through it. It is what it is for.', 'Вони провалюються. Для того воно й є.', { mult: 1.7, stun: true }],
      ['The Customs Officer Is Asleep', 'Митник спить', P, 'shadow', 'You have checked. You check once more, a bit harder.', 'Ви перевіряли. Перевіряєте ще раз, трохи дужче.', { mult: 0.65, hits: 4 }],
    ],
    masteries: [['Knows Every Cave', 'Знає кожну печеру', { dodge: 0.04, loot_pct: 0.1 }], ['A Coat with Forty Pockets', 'Плащ на сорок кишень', { double_strike: 0.04, atk_pct: 0.05 }]],
    crown: { fork: [['Deep Pockets', 'Глибокі кишені'], { 'pocket:max': 1 }, ['Quick Hands', 'Меткі пальці'], { 'pocket:dmg': 0.012 }],
      grow: [['Nights Without a Moon', 'Ночі без місяця'], { dodge: 0.05 }, 'night', 60, 10, ['You asked it to stay away. It owed you something.', 'Ви просили його не виходити. Він був вам винен.']],
      ring: { 'pocket:dmg': 0.004 }, cap: ['Fell off a Ship', 'Випало з корабля'], high: [['The Tunnel Under the Church', 'Хід під церквою'], ['The priest knows. The priest likes the brandy.', 'Священник знає. Священникові смакує бренді.']],
      last: [['Everybody\'s Cousin', 'Усім кузен'], { 'pocket:max': 1, 'pocket:dmg': 0.01 }, ['You have eleven surnames. Three of them are wanted.', 'У вас одинадцять прізвищ. Три з них у розшуку.']] } },
  { id: 'pearldiver', role: 'shorewalker', name: ['Pearl Diver', 'Нирець'], look: ['#d9e6ea', 'drop', 'coin'], lead: ['crit', 'crit_dmg'],
    desc: ['You can hold your breath longer than most people can hold a thought.', 'Подих ви тримаєте довше, ніж інші думку.'],
    skills: [
      ['One Long Breath', 'Один довгий подих', S, 'physical', 'You take all of it. Nobody else gets any.', 'Ви берете все повітря. Іншим не лишається.', { buff: ['crit', 0.18, 3], fx: { swell: 1 } }],
      ['Pressure', 'Тиск', P, 'frost', 'It is only water. There is just a lot of it, and it is all above them.', 'Це лише вода. Просто її багато, і вся вона згори.', { mult: 1.6, weak: [0.2, 3] }],
      ['The Oyster Objects', 'Устриця проти', P, 'physical', 'You had a knife ready for that argument.', 'На такий аргумент ви мали ножа.', { mult: 1.7, dot: [0.35, 3] }],
      ['Black Pearl', 'Чорна перлина', P, 'shadow', 'There is one in every hundred. You show them the other ninety-nine first.', 'Одна на сотню. Спершу ви показуєте ті дев\'яносто дев\'ять.', { mult: 2.0, fx: { pour: 0.25 } }],
    ],
    masteries: [['Eyes Open Under Water', 'Очі розплющені й під водою', { crit: 0.04, acc: 0.03 }], ['Shining Things', 'Усе, що блищить', { crit_dmg: 0.25, gold_pct: 0.08 }]],
    crown: { fork: [['Deeper', 'Глибше'], { 'swell:cap': 1 }, ['Longer', 'Довше'], { 'tide:long': 1 }],
      grow: [['Pearls on a String', 'Перли на нитці'], { crit: 0.05 }, 'crits', 500, 10, ['One is not a pearl. You have not told the others.', 'Одна з них не перлина. Іншим ви не кажете.']],
      ring: { 'swell:start': 1 }, cap: ['Where the Light Stops', 'Де кінчається світло'], high: [['Something Smiled Back', 'Щось усміхнулося у відповідь'], ['It had very good teeth. You came up slowly, as one should.', 'Зуби були чудові. Випливали ви повільно, як і годиться.']],
      last: [['The Bottom of It', 'На самому дні'], { 'tide:low': 0.08, 'swell:cap': 1 }, ['There is a chair. Somebody had been waiting a while.', 'Там стоїть стілець. Хтось довго чекав.']] } },
  // ------------------------------------------------------------------ Moonherd
  { id: 'fogkeeper', role: 'moonherd', name: ['Fogkeeper', 'Туманник'], look: ['#aebfc6', 'feather', 'wind'], lead: ['weaken', 'dodge'],
    desc: ['You keep it in jars. The big one is for Sundays.', 'Ви тримаєте його в банках. Велика на неділю.'],
    skills: [
      ['Where Are You?', 'Де ви?', M, 'frost', 'Here. No, here. This goes on for a while.', 'Тут. Ні, тут. І так чималенько.', { mult: 1.5, weak: [0.25, 3] }],
      ['The Lid Comes Off', 'Знімаємо кришку', M, 'frost', 'It was a good vintage. It smells of ships.', 'Добрий був рік. Пахне кораблями.', { mult: 1.5, dot: [0.35, 3] }],
      ['Foghorn', 'Туманний горн', M, 'lightning', 'It means: here is a rock. You are holding the rock.', 'Він каже: тут скеля. Скелю тримаєте ви.', { mult: 1.7, stun: true }],
      ['Nobody Saw the Coast', 'Берега ніхто не бачив', M, 'shadow', 'It was where it always is. That is the sad part.', 'Він був там, де й завжди. Оце й сумно.', { mult: 2.0, weak: [0.3, 3], fx: { lune: 1 } }],
    ],
    masteries: [['Walks Around Corners', 'Обходить кути', { dodge: 0.04, hp_pct: 0.05 }], ['Speaks Quietly', 'Говорить тихо', { weaken: 0.08, skill_pct: 0.05 }]],
    crown: { fork: [['Thick Fog', 'Густий туман'], { 'tide:calm': 0.08 }, ['Thin Fog', 'Рідкий туман'], { 'moon:dmg': 0.008 }],
      grow: [['Ships That Asked the Way', 'Кораблі, що питали дорогу'], { weaken: 0.07 }, 'long', 120, 10, ['You told them the truth. Slowly, and with pauses.', 'Ви казали правду. Повільно й з паузами.']],
      ring: { 'tide:calm': 0.02 }, cap: ['White on Every Side', 'Біло з усіх боків'], high: [['A Bell with No Buoy', 'Дзвін без буя'], ['You have looked for the buoy. The bell has looked for you.', 'Буй ви шукали. А дзвін шукав вас.']],
      last: [['The Morning It Did Not Lift', 'Ранок, коли він не розвіявся'], { 'tide:calm': 0.07, 'moon:start': 1 }, ['People got used to it. They are nicer to each other now.', 'Люди звикли. І стали одне до одного чемніші.']] } },
  { id: 'lightkeeper', role: 'moonherd', name: ['Lightkeeper', 'Маячник'], look: ['#ffd873', 'star', 'star'], lead: ['skill_pct', 'crit'],
    desc: ['Two hundred and twelve steps. You have never met anybody at the top, and still you say good evening.', 'Двісті дванадцять сходинок. Нагорі ще ніколи нікого не було, та ви щоразу вітаєтеся.'],
    skills: [
      ['The Beam Comes Round', 'Промінь обертається', M, 'arcane', 'It comes round every nine seconds. Nobody has ever been ready.', 'Щодев\'ять секунд. Ще ніхто не встигав приготуватися.', { mult: 1.6, fx: { high: 0.5 } }],
      ['Lamp Oil', 'Лампова олія', M, 'fire', 'You carry it up. It comes down much faster.', 'Нагору її несете ви. Униз вона йде сама й куди швидше.', { mult: 1.5, dot: [0.35, 3] }],
      ['Three Short, Three Long', 'Три коротких, три довгих', M, 'arcane', 'It is a signal. It means that this will hurt.', 'Це сигнал. Він означає, що буде боляче.', { mult: 0.55, hits: 4 }],
      ['The Lamp Goes Out', 'Лампа гасне', M, 'shadow', 'Only for a moment. You wanted to see what it does.', 'Лише на мить. Вам було цікаво, що буде.', { mult: 2.0, stun: true, fx: { lune: 1 } }],
    ],
    masteries: [['Never Sleeps Before Dawn', 'Не спить до світанку', { skill_pct: 0.1, mregen: 0.01 }], ['Polished Glass', 'Протерте скло', { crit: 0.04, crit_dmg: 0.08 }]],
    crown: { fork: [['Clear Light', 'Ясне світло'], { 'tide:high': 0.12 }, ['Red Light', 'Червоне світло'], { 'wave:dmg': 0.5 }],
      grow: [['Nights on Duty', 'Нічні чергування'], { skill_pct: 0.08 }, 'night', 60, 10, ['The logbook says: nothing. Every night, in a different hand.', 'У журналі: нічого. Щоночі іншим почерком.']],
      ring: { 'tide:high': 0.05 }, cap: ['Two Hundred and Thirteen', 'Двісті тринадцять'], high: [['A Moth the Size of a Cat', 'Метелик завбільшки з кота'], ['You have given it a name and a chair.', 'Він має ім\'я і стілець.']],
      last: [['The Last Lamp on the Coast', 'Останній вогонь на березі'], { 'tide:high': 0.1, 'moon:long': 1 }, ['The ships are gone. You leave it on for the moon.', 'Кораблів уже нема. Ви світите місяцеві.']] } },
  { id: 'jellyherd', role: 'moonherd', name: ['Jellyherd', 'Медузник'], look: ['#e59ad8', 'drop', 'drop'], lead: ['lifesteal', 'hp_pct'],
    desc: ['They have no brain and no bones, and they always know where they are going. You follow.', 'У них нема ні мозку, ні кісток, а куди пливти, знають завжди. Ви йдете слідом.'],
    skills: [
      ['Do Not Rub It', 'Тільки не терти', M, 'poison', 'They rub it. Everybody rubs it.', 'Вони труть. Усі труть.', { mult: 1.4, dot: [0.4, 3] }],
      ['A Long Pink Arm', 'Довга рожева рука', M, 'poison', 'Whose arm it is, nobody has found out in time.', 'Чия то рука, ще ніхто не встиг дізнатися.', { mult: 1.6, drain: 0.25 }],
      ['Soft Parade', 'М\'який парад', M, 'lightning', 'Two thousand of them. They glow in time.', 'Їх дві тисячі. Світяться в такт.', { mult: 0.55, hits: 4 }],
      ['It Was Not a Balloon', 'То була не кулька', M, 'poison', 'You had said so. Twice.', 'Ви ж казали. Двічі.', { mult: 1.9, dot: [0.45, 3], fx: { high: 0.4 } }],
    ],
    masteries: [['No Bones About It', 'Без жодної кісточки', { hp_pct: 0.1, res_all: 0.04 }], ['Drinks Through the Skin', 'П\'є крізь шкіру', { lifesteal: 0.04, hp_pct: 0.05 }]],
    crown: { fork: [['Warm Current', 'Тепла течія'], { 'ebb:heal': 0.015 }, ['Icy Current', 'Крижана течія'], { 'wave:dmg': 0.5 }],
      grow: [['The Herd', 'Отара'], { hp_pct: 0.09 }, 'wins', 400, 10, ['You count them every evening. It is always the wrong number.', 'Ви рахуєте їх щовечора. Число завжди не те.']],
      ring: { 'ebb:heal': 0.004 }, cap: ['See-Through', 'Наскрізь'], high: [['Older Than Fish', 'Старші за рибу'], ['They mention it whenever they can.', 'І згадують про це за кожної нагоди.']],
      last: [['One of Them Glows Back', 'Одна світить у відповідь'], { 'ebb:heal': 0.01, 'swell:start': 1 }, ['You have been practising. It was three short, one long.', 'Ви довго вчилися. Три коротких, один довгий.']] } },
  { id: 'deepspeaker', role: 'moonherd', name: ['Deepspeaker', 'Глибинник'], look: ['#4b6fb8', 'eye', 'eye'], lead: ['spen', 'skill_pct'],
    desc: ['There is something at the bottom. You write to each other.', 'На дні хтось є. Ви листуєтеся.'],
    skills: [
      ['Dear Friend', 'Дорогий друже', M, 'shadow', 'You read the letter aloud. The foe understands more of it than you do.', 'Ви читаєте лист уголос. Ворог розуміє його краще за вас.', { mult: 1.5, dot: [0.35, 3] }],
      ['It Waves', 'Воно махає', M, 'physical', 'With all of them. You wave back.', 'Усіма одразу. Ви махаєте у відповідь.', { mult: 0.55, hits: 4 }],
      ['Forty Fathoms', 'Сорок сажнів', M, 'frost', 'You let them have a look. They did not ask to.', 'Ви даєте їм глянути. Вони не просили.', { mult: 1.7, weak: [0.25, 3], fx: { high: 0.5 } }],
      ['It Is Coming Up', 'Воно піднімається', M, 'shadow', 'It has bought a hat for the occasion.', 'З такої нагоди воно купило капелюха.', { mult: 2.1, fx: { held: 0.12 } }],
    ],
    masteries: [['Reads Between the Bubbles', 'Читає між бульбашками', { spen: 0.05, skill_pct: 0.05 }], ['Pressure in the Ears', 'Закладає вуха', { skill_pct: 0.1, res_all: 0.03 }]],
    crown: { fork: [['A Reply', 'Відповідь'], { 'moon:dmg': 0.008 }, ['No Reply', 'Без відповіді'], { 'swell:cap': 1 }],
      grow: [['Letters Sent', 'Надіслані листи'], { skill_pct: 0.08 }, 'combos', 300, 10, ['It answers all of them. In one letter, once a year, in the dark.', 'Воно відповідає на всі. Одним листом, раз на рік, потемки.']],
      ring: { 'moon:dmg': 0.003 }, cap: ['Best Regards from Below', 'Вітання знизу'], high: [['You Have Seen Its Handwriting', 'Ви бачили його почерк'], ['It is lovely. It goes on for miles.', 'Чудовий. І тягнеться на милі.']],
      last: [['Come and Visit', 'Приїздіть у гості'], { 'moon:long': 1, 'moon:dmg': 0.005 }, ['You have packed. You unpack every morning.', 'Ви вже спакувалися. Щоранку розпаковуєтеся.']] } },
  { id: 'saltmender', role: 'moonherd', name: ['Saltmender', 'Солезнай'], look: ['#f2f0e6', 'petal', 'heart'], lead: ['heal_power', 'hp_pct'],
    desc: ['Everything heals in the sea. Some of it heals into something else.', 'У морі гоїться все. Дещо загоюється в щось інше.'],
    skills: [
      ['A Pinch of It', 'Дрібка', S, 'frost', 'On the tongue, over the shoulder, into the wound. In that order.', 'На язик, через плече, в рану. Саме так, по черзі.', { heal: 0.18, fx: { lune: 1 } }],
      ['Bathing Day', 'Купальний день', S, 'frost', 'Everybody in. The water is dreadful.', 'Усі у воду. Вода жахлива.', { shield: 0.2, fx: { cleanse: 1, swell: 1 } }],
      ['Dried Out', 'Висушено', M, 'frost', 'It keeps for years that way. You did not say what does.', 'Так зберігається роками. Що саме, ви не кажете.', { mult: 1.6, dot: [0.35, 3] }],
      ['Good for the Joints', 'Помагає суглобам', M, 'frost', 'Yours, mainly.', 'Здебільшого вашим.', { mult: 1.8, drain: 0.3, fx: { high: 0.4 } }],
    ],
    masteries: [['White Hands', 'Білі руки', { heal_power: 0.1, hp_pct: 0.05 }], ['Nothing Goes Bad', 'Ніщо не псується', { hp_pct: 0.1, res_all: 0.03 }]],
    crown: { fork: [['Coarse Salt', 'Груба сіль'], { 'ebb:heal': 0.015 }, ['Fine Salt', 'Дрібна сіль'], { 'tide:high': 0.1 }],
      grow: [['Sacks Emptied', 'Спорожнені мішки'], { heal_power: 0.08 }, 'wins', 400, 10, ['The sea sends you a bill for it. It is always the same sum: a little.', 'Море надсилає за це рахунок. Сума завжди та сама: трішки.']],
      ring: { 'ebb:heal': 0.004 }, cap: ['The Dead Sea Was Only Tired', 'Мертве море просто втомилося'], high: [['Tears Are the Same Stuff', 'Сльози з того самого'], ['You have weighed them. You have weighed a lot of them.', 'Ви їх зважували. І чимало.']],
      last: [['Back to the Water', 'Назад у воду'], { 'ebb:heal': 0.01, 'tide:long': 1 }, ['We all came from there. You left the door open.', 'Усі ми звідти. А двері ви лишили відчинені.']] } },
];

export const ANSWERS = [
  { id: 'wet_but_alive', name: ['Wet, but Alive', 'Мокрі, та живі'], when: ['a blow wounds you', null], what: ['You strike back for 60% of your attack, and a shield worth 6% of your health goes up.', 'Ви б\'єте у відповідь на 60% вашої атаки, і здіймається щит у 6% здоров\'я.'],
    line: ['A Tidecaller shakes off the water, and the shaking hurts.', 'Хвилеклич обтрушується, і від цього теж боляче.'], trig: ['hit'], level: 12, cd: 4, dtype: 'frost', fx: { hit: 0.6, shield: 0.06 } },
  { id: 'under_the_wave', name: ['Under the Wave', 'Під хвилю'], when: ['an announced blow comes', null], what: ['The blow is halved, the foe is left Off balance and you recover 5% of your health.', 'Удар удвічі слабший, ворог лишається у стані «Втрата рівноваги», а ви відновлюєте 5% здоров\'я.'],
    line: ['Nobody dives in the middle of a field. That is why it works.', 'Посеред поля ніхто не пірнає. Тому й діє.'], trig: ['heavy'], level: 18, cd: 6, dtype: 'physical', fx: { brace: true, heal: 0.05, opens: 'offbalance' } },
  { id: 'washed_ashore', name: ['Washed Ashore', 'Викинуло на берег'], when: ['a blow would kill you', null], what: ['Once a fight: you stay alive with 12% of your health and recover 10% of your mana.', 'Раз на бій: ви лишаєтеся живі з 12% здоров\'я й відновлюєте 10% мани.'],
    line: ['The sea has a look at this one and puts it back.', 'Море розглядає цю знахідку й кладе на місце.'], trig: ['death'], level: 24, cd: 999, dtype: 'frost', fx: { save: 0.12, mana: 0.1 } },
];

export const COMPANION = {
  titles: ['Shorewalker', 'Moonherd'],
  a: [
    [['Lives in a Helmet', 'Живе в шоломі'], ['+3% to your armor per rank while it fights beside you.', null], 3, 'minor', { h_def_pct: 0.03 }],
    [['Picks Up Everything', 'Підбирає все'], ['+4% attack per rank.', null], 3, 'minor', { atk_pct: 0.04 }],
    [['Holds the Other End', 'Тримає другий кінець'], ['+2% to your attack and spell power per rank while it fights beside you.', null], 3, 'minor', { h_atk_pct: 0.02 }],
    [['Digs for Water', 'Докопується до води'], ['Heals you 0.4% of your max HP every turn, per rank.', null], 2, 'minor', { heal: 0.004 }],
    [['Three Pinches and a Bite', 'Три щипки й один кусь'], ['Every 4th hit deals 60% more.', null], 1, 'notable', { every4: 0.6 }],
    [['Brings You a Shell', 'Приносить вам мушлю'], ['Skill, every 5 turns: brings you a shell to listen to and heals you for 10%.', 'Уміння, кожні 5 ходів: приносить мушлю, щоб ви послухали, і зцілює вас на 10%.'], 1, 'skill', { sk_tidecaller_a: 1 }],
    [['Moved into a Bigger House', 'Переїзд у більшу хату'], ['Keystone: +25% to all its stats.', null], 1, 'key', { all_pct: 0.25 }],
  ],
  b: [
    [['Looks at the Moon', 'Дивиться на місяць'], ['+3% critical chance per rank.', null], 3, 'minor', { crit: 0.03 }],
    [['Glows in the Dark', 'Світиться в темряві'], ['Ignores 4% of the foe\'s resistance per rank.', null], 2, 'minor', { pen: 0.04 }],
    [['Left, Then Right', 'Ліворуч, тоді праворуч'], ['+4% chance to strike twice, per rank.', null], 3, 'minor', { dbl: 0.04 }],
    [['Taps on the Glass', 'Стукає по склу'], ['+1% to your critical chance per rank while it fights beside you.', null], 3, 'minor', { h_crit: 0.01 }],
    [['Will Not Let Go', 'Не відпустить'], ['While you are under 35% HP it deals 30% more damage.', null], 1, 'notable', { rally: 0.3 }],
    [['Rides the Wave', 'Їде на хвилі'], ['Skill, every 5 turns: comes in on a wave for 200% damage.', 'Уміння, кожні 5 ходів: прибуває на хвилі на 200% шкоди.'], 1, 'skill', { sk_tidecaller_b: 1 }],
    [['The Tide Knows Its Name', 'Вода знає його ім\'я'], ['Keystone: +25% to all its stats.', null], 1, 'key', { all_pct: 0.25 }],
  ],
};
export const COMPANION_SKILLS = { cols: 'id, every, kind, mult, n, pct, self_pct, name', rows: [['tidecaller_a', 5, 'mend', null, null, 0.1, null, 'Brings You a Shell'], ['tidecaller_b', 5, 'blow', 2.0, 1, null, null, 'Rides the Wave']] };
export const MERCENARY = { id: 'teacup_crab', name: ['Crab in a Teacup', 'Краб у чашці'], icon: '🦀', role: 'fighter', dmg_type: 'physical', verb: 'pinches', hp_share: 0.5, atk_share: 0.55, def_share: 0.55, heal_pct: 0, taunt: false, min_level: 13, base_cost: 2900, level_cost: 570,
  blurb: ['It could not find a shell. It says that it was not looking for one.', 'Мушлі не знайшлося. Краб каже, що й не шукав.'], sort: 14 };

// No first task: nobody is taught this. She only looks after those who come back from there with wet boots.
export const TRAINER = { name: ['Nan Saltmarrow', 'Нен Солонокіст'], spot: ['The upturned boat', 'Перевернутий човен'], at: [16, 5, 9], fac_at: [22, 90, 46], fac: ['An old boat with its keel to the sky, and a chimney in it. Nan Saltmarrow lives inside and still says "below deck" about the pantry.', 'Старий човен кілем догори, а в ньому димар. Нен Солонокіст живе всередині й досі каже на комору «трюм».'] };

export const WEAPON = { wtype: 'trident', prof: 'tridents', starter: 'pitchfork_of_the_sea', hands: 2, reach: 3, stun: 0, crit: 0.02, speed: 1, scale: 'agi', attrs: ['agi', 'intellect'], req: ['agi', 0.9], sort: 27, profSort: 37,
  shop: 'weaponsmith', craft: 'smithing', station: 'melee', recipeSort: 620, inputs: "jsonb_build_object('ingot_' || r.tier, 4, 'plank_' || r.tier, 2)", tierName: ([en, uk]) => [`${en} Trident`, `${uk} тризуб`], name: ['Trident', 'Тризуб'], profName: ['Tridents', 'Тризуби'],
  blurb: ['Two-handed: three points on a long shaft, for blows and for calling the water. It hits with your Agility and half of your Intellect. +2% critical chance. Reach 3.',
    'Дворучна: три вістря на довгому держаку, і бити, і кликати воду. Б\'є вашою Спритністю й половиною Інтелекту. +2% до шансу критичного удару. Досяжність 3.'],
  profBlurb: ['Tridents. The Weaponsmith forges them as forks and does not ask.', 'Тризуби. Зброяр кує їх як вила й не питає навіщо.'],
  starterName: ['Pitchfork of the Sea', 'Морські вила'], starterFlavor: ['It came in with the tide and stood up in the sand by itself. You looked around. There was nobody else.', 'Прибились із припливом і самі стали сторч у піску. Ви озирнулися. Більше нікого не було.'],
  tiers: [['Fisher\'s', 'Рибальський'], ['Harbour', 'Портовий'], ['Barnacled', 'Оброслий'], ['Eel-Tooth', 'Вугровий'], ['Coral', 'Кораловий'], ['Stormglass', 'Штормовий'], ['Drowned', 'Утоплений'], ['Moonsilver', 'Місячний'], ['Admiral\'s', 'Адміральський'], ['Abyssal', 'Безодній']] };
export const SHOP_SORT = 9;
export const HEADGEAR = { id: 'souwester', attrs: ['agi', 'intellect'], req: ['agi', 0.5], recipeSort: 90, tierName: ([en, uk]) => [`${en} Sou'wester`, `${uk} зюйдвестка`], tiers: [['Patched', 'Латана'], ['Oiled', 'Промащена'], ['Yellow', 'Жовта'], ['Salt-Stiff', 'Солона'], ['Pilot\'s', 'Лоцманська'], ['Whaler\'s', 'Китобійна'], ['Sealskin', 'Тюленяча'], ['Stormproof', 'Штормова'], ['Captain\'s', 'Капітанська'], ['Never-Wet', 'Суха']],
  flavor: ['The rain runs off it at the back. That was the whole idea.', 'Дощ стікає ззаду. Оце й увесь задум.'] };
export const NAMED = [
  [7, 'common', 'Something for the Hay', 'Дещо для сіна', 'The farmer has asked for it back. He did not say how it got into the sea.', 'Фермер просив повернути. Як воно опинилося в морі, він не сказав.', 'keel_crab'],
  [12, 'uncommon', 'Fork for a Very Large Dish', 'Виделка до великої страви', 'Somebody has already set the table. It is under water.', 'Хтось уже накрив стіл. Під водою.', 'pearl_hoarder_crab'],
  [16, 'common', 'Not for Import', 'Не ввозити', 'It is written on it in four languages. The fifth one says please.', 'Так на ньому написано чотирма мовами. П\'ятою: будь ласка.', 'cove_smuggler'],
  [20, 'uncommon', 'Dry End Up', 'Сухим кінцем догори', 'That is the whole manual.', 'Оце і вся інструкція.', 'brine_elemental'],
  [26, 'common', 'Kelp Rake', 'Граблі на водорості', 'The kelp raked back.', 'Водорості загребли у відповідь.', 'kelp_horror_greymere'],
  [30, 'rare', 'Signed in Ink', 'Підписано чорнилом', 'You cannot read the name. It has eight handles.', 'Імені не розібрати. Зате видно вісім розчерків.', 'ink_horror_saltabyss'],
  [36, 'uncommon', 'Long Conversation with an Eel', 'Довга розмова з вугром', 'It is still warm where the eel made its point.', 'Де вугор наводив аргументи, досі тепло.', 'abyssal_eel_greytrench'],
  [41, 'uncommon', 'The Spare Harpoon', 'Запасний гарпун', 'The first one is in a whale. The whale is doing well.', 'Основний у киті. Кит почувається добре.', 'harpoon_thrower_legion_wreck_coast'],
  [46, 'rare', 'Crab\'s Opinion', 'Думка краба', 'It was a strong opinion. It took two men to lift it out.', 'Це була тверда думка. Витягали її вдвох.', 'reef_crusher_crab_cairn_wreck_coast'],
  [54, 'uncommon', 'Caught the Storm', 'Спіймана буря', 'It was not the plan. You hold it away from your hair.', 'Такого плану не було. Тримайте подалі від волосся.', 'storm_elemental_glass_thunder_mesas'],
  [60, 'rare', 'The Sea Was Here', 'Тут було море', 'It says so on the shaft. All around is desert.', 'Так вирізано на держаку. А довкола пустеля.', 'deep_wurm_saltpit'],
  [67, 'rare', 'Last Fish in the World', 'Остання риба на світі', 'There is one more. It has asked you not to say where.', 'Є ще одна. Вона просила не казати де.', 'weeping_bride_bramblecrown'],
];

/** Effects that exist from this update on (src/lib/whenfx.ts has their words). */
export const NEW_EFFECTS = ['tide:low', 'tide:high', 'tide:calm', 'tide:long', 'tide:call', 'swell:cap', 'swell:start', 'wave:dmg', 'ebb:heal', 'beach:dmg', 'beach:more', 'beach:heal', 'pocket:dmg', 'pocket:max', 'moon:dmg', 'moon:start', 'moon:long'];
