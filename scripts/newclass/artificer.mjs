// v0.35.1: the Artificer. Everything about the class that is data, English and Ukrainian side by side.
// Pressure = Тиск, boiler = котел, to vent = випустити пару, burst = вибух, machine = машина, part = деталь, vial = склянка, reagent = реагент,
// mixture = суміш, Siegewright = Облоговий майстер, Flaskmaster = Зіллєвар.
import { P, S } from './lib.mjs';

export const CLASS = { id: 'artificer', prefix: 'af', name: ['Artificer', 'Механік'] };
const press = (pet) => Object.assign(['Pressure', 'Тиску'], { pet });
const MACHINE = ['if a machine of yours is standing; it is used up', 'якщо стоїть ваша машина; вона розлітається'];
export const RES = { siegewright: press(MACHINE), flaskmaster: press(MACHINE), class: press(MACHINE) };

// ---- skills of the class: [level, mana, cooldown, tome, gold (null = by level), points]
export const CLASS_SLOTS = [[1, 10, 4], [5, 15, 5], [10, 20, 6], [15, 26, 6], [22, 30, 7], [30, 50, 8, true], [38, 45, 9, true], [45, 60, 7, false, 7000, 2], [55, 65, 9, false, 10500, 2], [65, 95, 10, false, 15000, 2]];
export const CLASS_SKILLS = [
  ['Bolt Turret', 'Стрілкова турель', S, 'physical', 'Three legs and one opinion.', 'Три ноги й одна думка.', { summon: ['Bolt Turret', 'Стрілкова турель'], dot: [0.45, 6], fx: { machine: 1 } }],
  ['Glowing Rivet', 'Розпечена заклепка', P, 'fire', 'It was still hot when you loaded it.', 'Вона ще не охолола, коли ви її зарядили.', { mult: 1.3, dot: [0.25, 3] }],
  ['Folding Wall', 'Розкладна стіна', S, 'physical', 'It was a door once. It still does not like visitors.', 'Колись це були двері. Гостей вони не люблять і досі.', { summon: ['Folding Wall', 'Розкладна стіна'], dot: [0.15, 6], shield: 0.08, fx: { machine: 1 } }],
  ['Pull the Lever', 'Смикнути важіль', P, 'physical', 'Everybody says do not. Nobody says why.', 'Усі кажуть не чіпати. Ніхто не каже чому.', { mult: 2.0, fx: { steam: 2 } }],
  ['Oil Everything', 'Змастити все', S, 'physical', 'Including the parts that were fine.', 'Навіть те, що й так працювало.', { buff: ['atk', 0.2, 3], mana: 0.08, fx: { work: 1 } }],
  ['Hail of Bolts', 'Град болтів', P, 'physical', 'You turned the handle. You kept turning it.', 'Ви крутнули ручку. І крутите досі.', { mult: 0.62, hits: 6 }],
  ['Emergency Valve', 'Аварійний клапан', S, 'physical', 'The one part you always build first.', 'Єдина деталь, яку ви завжди робите першою.', { shield: 0.3, fx: { cool: 4 } }],
  ['Lightning Coil', 'Громова котушка', S, 'lightning', 'It hums. It hums louder when you walk away.', 'Вона гуде. Коли ви відходите, вона гуде гучніше.', { summon: ['Lightning Coil', 'Громова котушка'], dot: [0.75, 6], fx: { machine: 1 } }],
  ['Past the Last Number', 'За останньою поділкою', P, 'lightning', 'The needle is not supposed to do that.', 'Стрілка так робити не повинна.', { mult: 3.4, fx: { steam: 3 } }],
  ['The Grand Contraption', 'Велика штукенція', P, 'physical', 'Nobody asked what it does. You would have had to lie.', 'Ніхто не спитав, що вона робить. Довелося б збрехати.', { mult: 2.2, summon: ['Grand Contraption', 'Велика штукенція'], dot: [1.2, 6], fx: { machine: 1 } }],
];

// ---- what the class carries besides its skills: always at hand, in no slot (scope 'kit')
export const KIT = [
  { id: 'vent', level: 1, mana: 0, cd: 2, sk: ['Vent the Boiler', 'Випустити пару', P, 'fire', 'You open the valve and step to the side.', 'Ви відкручуєте клапан і відступаєте вбік.', { mult: 0.4, fx: { vent: 1 },
    text: ['Lets all the steam out in one blow: 40% fire damage for each Pressure. It takes 3 Pressure at least, and it costs no mana.', 'Випускає всю пару одним ударом: 40% шкоди вогнем за кожну одиницю Тиску. Потрібно щонайменше 3 Тиску, мана не витрачається.'] }] },
];
// The four reagents of a Flaskmaster: e(mber salt), h(oar glass), b(og water), q(uicksilver).
export const MIXES = [
  ['ee', ['Dragon\'s Cough', 'Кашель дракона', P, 'fire', 'It clears the throat. It clears the room as well.', 'Прочищає горло. Кімнату теж прочищає.', { mult: 2.6 }]],
  ['hh', ['Deep Winter', 'Глуха зима', P, 'frost', 'One jar. Enough for a small lake.', 'Одна склянка. На невелике озеро вистачить.', { mult: 1.8, weak: [0.25, 3] }]],
  ['bb', ['Slow Goodbye', 'Повільне прощання', P, 'poison', 'It says it feels fine. Give it a moment.', 'Воно каже, що почувається добре. Заждіть трохи.', { mult: 0.8, dot: [0.6, 4] }]],
  ['qq', ['Jar of Thunder', 'Грім у склянці', P, 'lightning', 'Keep it away from spoons.', 'Тримати подалі від ложок.', { mult: 0.62, hits: 4 }]],
  ['eh', ['Steam Bath', 'Парова лазня', P, 'fire', 'Good for the skin, up to a point.', 'Корисно для шкіри. До певної межі.', { mult: 1.5, weak: [0.2, 2], fx: { steam: 2 } }]],
  ['eb', ['Marsh Lights', 'Болотяні вогники', P, 'fire', 'Everyone follows them. Once.', 'За ними йдуть усі. Один раз.', { mult: 1.8, exec: 0.35, emult: 3.3 }]],
  ['eq', ['Flash Powder', 'Сліпучий порошок', P, 'lightning', 'You close your eyes. You are the only one who knew to.', 'Ви заплющуєте очі. Про це знали тільки ви.', { mult: 1.4, stun: true }]],
  ['hb', ['Cold Medicine', 'Холодні ліки', S, 'frost', 'It tastes exactly the way it looks.', 'На смак точнісінько таке, як на вигляд.', { heal: 0.24, fx: { cleanse: 1 } }]],
  ['hq', ['Mirror Varnish', 'Лак для дзеркал', S, 'frost', 'Two coats. Do not touch until dry.', 'У два шари. Не торкатися, доки не висохне.', { shield: 0.22, buff: ['ward', 0.1, 3] }]],
  ['bq', ['Royal Water', 'Царська вода', P, 'poison', 'It eats gold. It starts with everything else.', 'Вона їсть золото. Починає з усього іншого.', { mult: 1.3, fx: { pierce: 1, mark: [0.12, 3] } }]],
];

// ---- subclasses
export const ROLES = [
  { id: 'siegewright', name: ['Siegewright', 'Облоговий майстер'], role: ['Machines', 'Машини'],
    blurb: ['Your machines stay until somebody breaks them, and every part you add makes them stronger. Pressure drives all of them. Keep it high, and let the steam out before the boiler decides for you.',
      'Ваші машини стоять, доки їх хтось не зламає, і кожна додана деталь робить їх сильнішими. Усі вони працюють від Тиску. Тримайте його високим і випускайте пару, доки котел не вирішив за вас.'],
    effects: { dmg_pct: 0.14, def_pct: 0.06, pet: 0.1 }, lead: 'pet',
    drill: [['Blueprints', 'Креслення'], ['Siegewright only. Your machines and creatures hit harder.', 'Лише для Облогового майстра. Ваші машини й істоти б\'ють сильніше.'], 'pet', 0.05],
    skills: [
      ['Battering Ram', 'Таран', P, 'physical', 'You push it once. After that, stay out of its way.', 'Ви штовхаєте його раз. Далі просто не стійте на дорозі.', { mult: 1.1, summon: ['Battering Ram', 'Таран'], dot: [0.6, 6], fx: { machine: 1 } }],
      ['Spare Parts', 'Запасні деталі', S, 'physical', 'You knew this box would be good for something.', 'Ви знали, що ця коробка колись згодиться.', { shield: 0.1, fx: { fit: 1 } }],
      ['Double Shift', 'Подвійна зміна', P, 'physical', 'Nobody asked the turret.', 'Турелі ніхто не питав.', { mult: 1.0, fx: { work: 1 } }],
      ['Noble Sacrifice', 'Шляхетна жертва', P, 'fire', 'Some machines retire. This one will not.', 'Деякі машини йдуть на спочинок. Ця не піде.', { mult: 1.7, fx: { scrap: 0.6 } }],
    ],
    trunk: {
      fork: [['Room for One More', 'Ще одна стане'], { 'mach:count': 1 }, ['You move the chair. You did not need the chair.', 'Ви відсуваєте стілець. Стілець вам і не був потрібен.'],
        ['What Is This Bit For', 'А це для чого'], { 'mach:parts': 1 }, ['It was left over. Now it is not.', 'Деталь була зайва. Тепер уже ні.']],
      combo: [['Measured Twice', 'Відміряно двічі'], { 'combo:shield': 0.03, 'pet:dmg': 0.04 }, ['Cut once. Hit twice.', 'Відріж один раз. Удар двічі.']],
      curse: [['No Safety Rail', 'Без поруччя'], { 'mach:pow': 0.25, hp_pct: -0.12 }, ['It was in the way.', 'Воно заважало.']] } },
  { id: 'flaskmaster', name: ['Flaskmaster', 'Зіллєвар'], role: ['Mixtures', 'Суміші'],
    blurb: ['Four reagents hang from your belt. Throw any two of them together: ten mixtures wait to be found, and one empty vial fills up again every turn. Pressure makes all of them stronger.',
      'На вашому поясі чотири реагенти. Кидайте будь-які два разом: на вас чекають десять сумішей, а одна порожня склянка щоходу наповнюється знову. Тиск робить їх усі сильнішими.'],
    effects: { dmg_pct: 0.06, mregen: 0.01, tenacity: 0.06 }, lead: 'skill_pct',
    drill: [['Clean Glass', 'Чисте скло'], ['Flaskmaster only. More skill damage.', 'Лише для Зіллєвара. Більше шкоди від умінь.'], 'skill_dmg', 0.03],
    skills: [
      ['Shake Well', 'Добре збовтати', S, 'arcane', 'The label says so. You wrote the label.', 'Так написано на етикетці. Етикетку писали ви.', { buff: ['crit', 0.1, 3], fx: { brew: 3 } }],
      ['Rag and Bottle', 'Ганчірка й пляшка', P, 'fire', 'Not every recipe is in the book.', 'Не кожен рецепт є в книжці.', { mult: 1.4, dot: [0.3, 3] }],
      ['Taste It First', 'Спершу скуштувати', S, 'arcane', 'Somebody has to.', 'Хтось же мусить.', { heal: 0.14, buff: ['atk', 0.15, 3] }],
      ['The Whole Shelf', 'Уся полиця', P, 'poison', 'You will sort it later.', 'Розберете потім.', { mult: 0.58, hits: 4, fx: { brew: 2 } }],
    ],
    trunk: {
      fork: [['Deeper Pockets', 'Глибші кишені'], { 'vial:cap': 1 }, ['One of them is on the inside. That one is for you.', 'Одна з них ізсередини. Та для вас.'],
        ['A Drop Is Enough', 'Вистачить і краплі'], { 'vial:free': 0.2 }, ['It was always enough. You just liked pouring.', 'Її завжди вистачало. Вам просто подобалося лити.']],
      combo: [['Chain Reaction', 'Ланцюгова реакція'], { 'combo:mana': 0.03, 'dot:dmg': 0.06 }, ['The first one was on purpose.', 'Перша була навмисна.']],
      curse: [['Fumes', 'Випари'], { skill_pct: 0.24, res_all: -0.10 }, ['You stopped smelling them years ago. Other people have not.', 'Ви вже багато років їх не чуєте. Інші чують.']] } },
];
export const ROLE_SLOTS = [[10, 20, 6], [13, 20, 6], [16, 24, 6], [19, 26, 7]];

// ---- masteries: the four of the class, then two in each specialization
export const MASTERIES = [
  ['Steady Hands', 'Тверда рука', { atk_pct: 0.12, skill_pct: 0.1 }],
  ['Leather Apron', 'Шкіряний фартух', { hp_pct: 0.15, def_pct: 0.06 }],
  ['Singed Eyebrows', 'Обсмалені брови', { crit: 0.06, crit_dmg: 0.3, hp_pct: -0.06 }],
  ['Pockets Full of Screws', 'Повні кишені гвинтів', { loot_pct: 0.3, gold_pct: 0.15, xp_pct: 0.08 }],
];
export const TRUNK_MASTERIES = { first: 'm_steady_hands', m10: 'm_leather_apron', m15: 'm_singed_eyebrows', m25: 'm_pockets_full_of_screws', dark: 'm_singed_eyebrows' };

export const SPEC_SLOTS = [[20, 22, 5], [26, 34, 6], [33, 46, 7], [40, 65, 9, true]];
export const SPECS = [
  // ------------------------------------------------------------------ Siegewright
  { id: 'turretmaster', role: 'siegewright', name: ['Turretmaster', 'Турельник'], look: ['#c9a26b', 'bolt', 'arrow'], lead: ['pet', 'atk_pct'],
    desc: ['One turret is company. Three are an argument.', 'Одна турель це товариство. Три це вже аргумент.'],
    skills: [
      ['Repeater', 'Скоростріл', S, 'physical', 'It does not aim. It does not need to.', 'Він не цілиться. Йому це ні до чого.', { summon: ['Repeater', 'Скоростріл'], dot: [0.68, 6], fx: { machine: 1 } }],
      ['Range Finder', 'Далекомір', P, 'physical', 'You lick a finger, hold it up, and write down a number.', 'Ви слините палець, підносите його вгору й записуєте число.', { mult: 1.5, fx: { mark: [0.12, 3], opens: 'marked' } }],
      ['Crossfire', 'Перехресний вогонь', P, 'physical', 'The left one first. Then the other left one.', 'Спершу ліва. Потім друга ліва.', { mult: 0.6, hits: 3, fx: { work: 1 } }],
      ['Siege Ballista', 'Облогова баліста', P, 'physical', 'It was built for castles. There is no castle here. Pity.', 'Її будували для замків. Замку тут немає. Шкода.', { mult: 1.9, summon: ['Siege Ballista', 'Облогова баліста'], dot: [1.15, 6], fx: { machine: 1 } }],
    ],
    masteries: [['Ammunition Belt', 'Патронташ', { pet: 0.25, atk_pct: 0.06 }], ['Good Sight Lines', 'Добрий огляд', { pet: 0.15, crit: 0.04 }]],
    crown: { fork: [['More Barrels', 'Більше стволів'], { 'mach:pow': 0.16 }, ['Thicker Plate', 'Товстіша броня'], { 'pet:taken': -0.10 }],
      grow: [['Notches on the Stock', 'Карби на ложі'], { pet: 0.16 }, 'wins', 200, 10, ['You stopped counting. The turret did not.', 'Ви лічити перестали. Турель ні.']],
      ring: { 'pet:dmg': 0.09 }, cap: ['Field of Fire', 'Сектор обстрілу'], high: [['It Turned to Look at You', 'Вона обернулася на вас'], ['Only for a second.', 'Лише на мить.']],
      last: [['Lights in Every Window', 'Світло в кожному вікні'], { 'mach:pow': 0.12, 'start:shield': 0.06 }, ['There are no windows. There are only turrets.', 'Вікон немає. Є тільки турелі.']] } },
  { id: 'ironclad', role: 'siegewright', name: ['Ironclad', 'Панцерник'], look: ['#93a3b5', 'scale', 'shield'], lead: ['def_pct', 'hp_pct'],
    desc: ['The best machine is the one you are standing in.', 'Найкраща машина та, в якій ви стоїте.'],
    skills: [
      ['Bolt Yourself In', 'Загвинтитися зсередини', S, 'physical', 'It weighs more than you do. You have stopped arguing.', 'Воно важче за вас. Ви вже не сперечаєтеся.', { shield: 0.28, buff: ['ward', 0.1, 3], fx: { steam: 1 } }],
      ['Piston Fist', 'Поршневий кулак', P, 'physical', 'A short arm and a long hiss.', 'Короткий замах і довге шипіння.', { mult: 1.9, weak: [0.2, 3] }],
      ['Walking Fortress', 'Рухома фортеця', S, 'physical', 'You do not step. You arrive.', 'Ви не ступаєте. Ви прибуваєте.', { guard: true, shield: 0.25, fx: { counter: 1.0 } }],
      ['Doors Open Inward', 'Двері відчиняються досередини', P, 'physical', 'You are not going around.', 'Обходити ви не збираєтеся.', { mult: 3.0, shield: 0.3, fx: { steam: 2 } }],
    ],
    masteries: [['Double Riveting', 'Подвійне клепання', { def_pct: 0.15, hp_pct: 0.1 }], ['Padded Inside', 'М\'яко зсередини', { res_all: 0.08, tenacity: 0.1 }]],
    crown: { fork: [['Heavier', 'Важче'], { 'shield:taken': -0.10 }, ['Hotter', 'Гарячіше'], { thorns: 0.35 }],
      grow: [['Dents With Names', 'Вм\'ятини з іменами'], { def_pct: 0.14 }, 'blows', 500, 10, ['That one is Harold.', 'Оця зветься Гарольд.']],
      ring: { 'shield:dmg': 0.09 }, cap: ['Sealed Hatch', 'Задраєний люк'], high: [['You Can Hear Rain on It', 'Чути, як по ньому дощ'], ['It is the best part of the day.', 'Це найкраще за весь день.']],
      last: [['The Door Is Decorative', 'Двері тут для краси'], { 'turn:shield': 0.02 }, ['Nobody has found the real one. That includes you.', 'Справжніх ще ніхто не знайшов. Ви теж.']] } },
  { id: 'clockmaker', role: 'siegewright', name: ['Clockmaker', 'Годинникар'], look: ['#e6c25a', 'moon', 'gear'], lead: ['skill_pct', 'pet'],
    desc: ['Small wheels, wound tight. Everything comes round again, and sooner than it should.', 'Маленькі коліщата, туго накручені. Усе повертається, і швидше, ніж мало б.'],
    skills: [
      ['Tin Soldiers', 'Олов\'яні солдатики', S, 'physical', 'Six of them. One walks in circles, and nobody has the heart to fix him.', 'Їх шестеро. Один ходить колами, і лагодити його ні в кого не стає духу.', { summon: ['Tin Soldiers', 'Олов\'яні солдатики'], many: true, dot: [0.6, 6], fx: { machine: 1 } }],
      ['Wind It Again', 'Накрутити ще', S, 'physical', 'Click, click, click.', 'Клац, клац, клац.', { mana: 0.08, fx: { wind: 2 } }],
      ['Cuckoo', 'Зозуля', P, 'physical', 'It comes out on the hour. It is always the hour.', 'Вона вискакує щогодини. Година завжди саме та.', { mult: 1.8, stun: true }],
      ['Midnight', 'Північ', P, 'physical', 'Twelve times. You may count.', 'Дванадцять разів. Можете лічити.', { mult: 0.3, hits: 12, fx: { wind: 1 } }],
    ],
    masteries: [['Fine Tweezers', 'Тонкий пінцет', { skill_pct: 0.16, crit: 0.04 }], ['Always on Time', 'Завжди вчасно', { skill_pct: 0.1, pet: 0.15 }]],
    crown: { fork: [['Runs Fast', 'Поспішає'], { 'skill:again': 0.10 }, ['Runs Slow', 'Відстає'], { 'long:dmg': 0.16 }],
      grow: [['Collected Seconds', 'Зібрані секунди'], { skill_pct: 0.09 }, 'long', 60, 6, ['People leave them everywhere.', 'Люди розкидають їх де завгодно.']],
      ring: { 'multi:dmg': 0.10 }, cap: ['Perfect Movement', 'Досконалий хід'], high: [['It Ticks at Night', 'Воно цокає вночі'], ['You would notice if it stopped.', 'Ви б помітили, якби воно стало.']],
      last: [['Thirteen O\'Clock', 'Тринадцята година'], { 'skill:again': 0.08 }, ['It is not on the dial. You put it in.', 'На циферблаті її немає. Її додали ви.']] } },
  { id: 'saboteur', role: 'siegewright', name: ['Saboteur', 'Диверсант'], look: ['#d9644a', 'thorn', 'thorn'], lead: ['atk_pct', 'crit'],
    desc: ['You build things so that they come apart. Preferably next to somebody.', 'Ви будуєте речі, щоб вони розліталися. Бажано біля когось.'],
    skills: [
      ['Powder Keg', 'Бочка пороху', S, 'fire', 'It says Flour on the side.', 'Збоку написано «Борошно».', { summon: ['Powder Keg', 'Бочка пороху'], dot: [0.3, 6], fx: { machine: 1, fuse: 1 } }],
      ['Loose Screw', 'Відкручений гвинт', P, 'physical', 'You only took one. It was a good one.', 'Ви взяли лише один. Зате важливий.', { mult: 1.5, weak: [0.2, 2], fx: { seal: 1 } }],
      ['Cut the Rope', 'Перерізати мотузку', P, 'fire', 'It was holding something up.', 'Вона щось тримала.', { mult: 1.6, fx: { scrap: 0.8 } }],
      ['Everything Must Go', 'Геть усе', P, 'fire', 'You count to three. You skip two.', 'Ви лічите до трьох. Двійку пропускаєте.', { mult: 1.8, fx: { scrap: 0.7, all: 1 } }],
    ],
    masteries: [['Short Memory for Faces', 'Погана пам\'ять на обличчя', { atk_pct: 0.1, crit_dmg: 0.2 }], ['Long Fuse', 'Довгий гніт', { crit: 0.05, dmg_fire: 0.1 }]],
    crown: { fork: [['Nails in the Mix', 'З цвяхами'], { 'mach:scrap': 0.25 }, ['Quiet Exit', 'Тихий відхід'], { 'single:dmg': 0.14 }],
      grow: [['Souvenirs', 'Сувеніри'], { atk_pct: 0.09 }, 'crits', 400, 8, ['One small piece of each. You can name them all.', 'По шматочку від кожного. Ви назвете їх усі.']],
      ring: { 'hi:dmg': 0.09 }, cap: ['Structural Weakness', 'Слабке місце'], high: [['You Were Never Here', 'Вас тут не було'], ['There is a hole to prove it.', 'Доказ цьому діра в стіні.']],
      last: [['Load-Bearing', 'Тримальна стіна'], { 'crit:mana': 0.04, 'mach:scrap': 0.15 }, ['You know which one it is. You always know.', 'Ви знаєте, котра. Ви завжди знаєте.']] } },
  { id: 'boilermaker', role: 'siegewright', name: ['Boilermaker', 'Котляр'], look: ['#ef7b45', 'flame', 'flame'], lead: ['hp_pct', 'atk_pct'],
    desc: ['Everyone else is afraid of the red part of the dial. You painted it.', 'Усі бояться червоної частини циферблата. Її намалювали ви.'],
    skills: [
      ['Stoke', 'Підкинути вугілля', S, 'fire', 'It can take more. It said so.', 'Він витримає ще. Він сам сказав.', { heal: 0.12, buff: ['atk', 0.15, 3], fx: { steam: 3 } }],
      ['Belly Burner', 'Жар із топки', P, 'fire', 'You open the little door and point it at them.', 'Ви відчиняєте маленькі дверцята й повертаєте їх до ворога.', { mult: 1.5, dot: [0.4, 3], fx: { steam: 1 } }],
      ['Sit on the Valve', 'Сісти на клапан', S, 'fire', 'It wants out. You are heavier.', 'Воно проситься назовні. Ви важчі.', { shield: 0.35, fx: { steam: 3 } }],
      ['Let It Blow', 'Хай вибухає', P, 'fire', 'You put your fingers in your ears. Nobody else knew to.', 'Ви затуляєте вуха. Більше ніхто не здогадався.', { mult: 1.6, fx: { burst: 1 } }],
    ],
    masteries: [['Thick Boiler Skin', 'Груба котельна шкіра', { hp_pct: 0.15, dmg_fire: 0.08 }], ['Warm to the Touch', 'Теплий на дотик', { atk_pct: 0.08, regen: 0.01 }]],
    crown: { fork: [['Stand Behind Me', 'Станьте за мною'], { 'press:safe': 0.5 }, ['Stand Back', 'Відійдіть'], { 'press:burst': 0.25 }],
      grow: [['Patches on the Boiler', 'Латки на котлі'], { hp_pct: 0.10 }, 'close', 40, 8, ['There is more patch than boiler now.', 'Латок уже більше, ніж котла.']],
      ring: { 'press:burst': 0.20 }, cap: ['Past the Red Line', 'За червоною рискою'], high: [['Everybody Moved Away', 'Усі відсунулися'], ['You have a whole table to yourself.', 'Тепер увесь стіл ваш.']],
      last: [['Hear It in the Next Valley', 'Чути в сусідній долині'], { 'press:safe': 0.25, 'press:burst': 0.20 }, ['They thought it was a festival.', 'Там подумали, що свято.']] } },
  // ------------------------------------------------------------------ Flaskmaster
  { id: 'bombardier', role: 'flaskmaster', name: ['Bombardier', 'Бомбардир'], look: ['#ff8a4a', 'flame', 'flame'], lead: ['skill_pct', 'crit'],
    desc: ['If it is worth doing, it is worth doing from over there, with a bang.', 'Якщо щось варто робити, то здалеку й з гуркотом.'],
    skills: [
      ['Short Fuse', 'Короткий гніт', P, 'fire', 'You throw it a little early. This time.', 'Ви кидаєте трохи зарано. Цього разу.', { mult: 1.8, fx: { steam: 1 } }],
      ['Bigger Bottle', 'Більша пляшка', S, 'fire', 'The idea came to you in the night.', 'Ідея прийшла до вас уночі.', { buff: ['atk', 0.2, 3], fx: { brew: 2 } }],
      ['Carpet of Fire', 'Вогняний килим', P, 'fire', 'It does not go with the curtains. It goes with the curtains now.', 'До штор він не пасував. Тепер пасує.', { mult: 0.85, hits: 3, fx: { steam: 1 } }],
      ['The Last Bottle', 'Остання пляшка', P, 'fire', 'You kept it for a special day.', 'Ви берегли її для особливого дня.', { mult: 3.5, fx: { steam: 3 } }],
    ],
    masteries: [['Good Throwing Arm', 'Добрий замах', { skill_pct: 0.14, dmg_fire: 0.1 }], ['Ringing Ears', 'Дзвін у вухах', { crit: 0.05, crit_dmg: 0.2 }]],
    crown: { fork: [['Bigger Hole', 'Більша яма'], { 'single:dmg': 0.14 }, ['More Holes', 'Більше ям'], { 'multi:dmg': 0.16 }],
      grow: [['Craters', 'Кратери'], { dmg_fire: 0.12 }, 'wins', 160, 8, ['Frogs live in the first one now.', 'У першому тепер живуть жаби.']],
      ring: { 'mix:pow': 0.10 }, cap: ['Loudest in the Guild', 'Найгучніший у гільдії'], high: [['What Did You Say', 'Що ви сказали'], ['Never mind. You nod.', 'Та нічого. Ви киваєте.']],
      last: [['One for the Road', 'На доріжку'], { 'kill:cds': 1, 'mix:pow': 0.06 }, ['There is not much road left.', 'Доріжки лишилося небагато.']] } },
  { id: 'distiller', role: 'flaskmaster', name: ['Distiller', 'Винокур'], look: ['#8fd6c2', 'drop', 'drop'], lead: ['heal_power', 'hp_pct'],
    desc: ['Clear, strong and good for you. The whole party swears by it, and some of them at it.', 'Прозоре, міцне й корисне. Увесь загін ним присягається, а дехто через нього лається.'],
    skills: [
      ['House Spirit', 'Домашній міцний', S, 'arcane', 'Forty percent. It does not say of what.', 'Сорок відсотків. Чого саме, не сказано.', { heal: 0.15, party: true }],
      ['Second Run', 'Друга перегонка', S, 'arcane', 'The first one was for the drains.', 'Перша пішла в канаву.', { mana: 0.1, fx: { brew: 4 } }],
      ['Clear Water', 'Чиста вода', S, 'arcane', 'The hardest recipe there is.', 'Найскладніший з усіх рецептів.', { heal: 0.14, buff: ['ward', 0.12, 3], party: true, fx: { cleanse: 1 } }],
      ['A Barrel for Everyone', 'Бочка на всіх', S, 'arcane', 'You bring the barrel. They bring the reason.', 'З вас бочка. З них привід.', { heal: 0.2, shield: 0.16, buff: ['atk', 0.12, 3], party: true }],
    ],
    masteries: [['Copper Pipes', 'Мідні труби', { heal_power: 0.25, hp_pct: 0.06 }], ['Aged in Oak', 'Витримано в дубі', { heal_power: 0.12, ally_hp: 0.06 }]],
    crown: { fork: [['Stronger', 'Міцніше'], { 'heal:shield': 0.30 }, ['Smoother', 'М\'якше'], { 'bless:taken': -0.08 }],
      grow: [['Dusty Labels', 'Запилені етикетки'], { heal_power: 0.12, ally_hp: 0.05 }, 'party', 60, 6, ['Every one of them is a year somebody remembers.', 'Кожна з них це рік, який хтось пам\'ятає.']],
      ring: { 'vial:free': 0.10 }, cap: ['Angel\'s Share', 'Частка янголів'], high: [['The Recipe Is in Your Head', 'Рецепт у вас у голові'], ['Both halves. They used to be in two heads.', 'Обидві половини. Раніше вони були у двох головах.']],
      last: [['Last Round', 'Останнє коло'], { 'save:once': 0.25 }, ['Nobody ever leaves after the last round.', 'Після останнього кола ще ніхто не йшов.']] } },
  { id: 'mutagenist', role: 'flaskmaster', name: ['Mutagenist', 'Мутагеніст'], look: ['#a6d85a', 'eye', 'eye'], lead: ['lifesteal', 'hp_pct'],
    desc: ['You drink your own work. It has been going very well. It has been going out through the sleeves.', 'Ви п\'єте власні вироби. Справи йдуть чудово. Вони вже лізуть із рукавів.'],
    skills: [
      ['Third Arm', 'Третя рука', S, 'poison', 'It is not strong. It is very helpful.', 'Вона не дуже сильна. Зате дуже помічна.', { heal: 0.06, buff: ['atk', 0.25, 3] }],
      ['Bitter Kiss', 'Гіркий цілунок', P, 'poison', 'You taste of something. It is not something nice.', 'Ви маєте присмак. Не з приємних.', { mult: 1.5, drain: 0.45 }],
      ['Growth Spurt', 'Ви підросли', S, 'poison', 'You will need a new coat. And a new door.', 'Вам потрібне нове пальто. І нові двері.', { shield: 0.25, heal: 0.1, fx: { steam: 1 } }],
      ['Not Quite You', 'Не зовсім ви', P, 'poison', 'It will wear off. Some of it already has.', 'Це мине. Дещо вже минуло.', { mult: 0.85, hits: 4, drain: 0.35 }],
    ],
    masteries: [['Acquired Taste', 'Справа смаку', { lifesteal: 0.06, dmg_poison: 0.1 }], ['Extra Stomach', 'Запасний шлунок', { hp_pct: 0.12, lifesteal: 0.03 }]],
    crown: { fork: [['More Teeth', 'Більше зубів'], { 'drain:more': 0.45 }, ['More Skin', 'Більше шкіри'], { 'any:taken': -0.05 }],
      grow: [['Shoe Sizes', 'Розміри взуття'], { hp_pct: 0.10 }, 'long', 60, 6, ['You keep the old pairs. You may shrink.', 'Старі пари ви бережете. Раптом зменшитеся.']],
      ring: { 'crit:heal': 0.02 }, cap: ['Improved Model', 'Покращена модель'], high: [['It Answers to Your Name', 'Воно відгукується на ваше ім\'я'], ['So do you. Usually first.', 'Ви теж. Зазвичай першими.']],
      last: [['New and Different', 'Нове й інакше'], { 'low:shield': 0.20, 'hurt:dmg': 0.10 }, ['The mirror has asked you to stop.', 'Дзеркало просило вас припинити.']] } },
  { id: 'smokemaker', role: 'flaskmaster', name: ['Smokemaker', 'Димороб'], look: ['#a5a0b8', 'wave', 'wind'], lead: ['dodge', 'weaken'],
    desc: ['They cannot hit what they cannot see, and they cannot shout with a mouth full of smoke.', 'Не влучиш у те, чого не видно, і не гукнеш, коли повен рот диму.'],
    skills: [
      ['Smoke Pot', 'Димовий горщик', P, 'shadow', 'You drop it. On purpose, this time.', 'Ви його впускаєте. Цього разу навмисно.', { mult: 1.2, weak: [0.3, 2] }],
      ['Somewhere in There', 'Десь отам', S, 'shadow', 'You could be anywhere. You are mostly behind the barrel.', 'Ви можете бути де завгодно. Здебільшого ви за бочкою.', { shield: 0.16, buff: ['crit', 0.15, 3] }],
      ['Choke', 'Задуха', P, 'poison', 'It breathes in. That was the plan.', 'Воно вдихає. Такий і був задум.', { mult: 1.2, dot: [0.5, 3], fx: { seal: 2 } }],
      ['Black Weather', 'Чорна негода', P, 'shadow', 'The town below asks what happened to noon.', 'Містечко внизу питає, що сталося з полуднем.', { mult: 2.6, weak: [0.3, 3], fx: { brew: 2 } }],
    ],
    masteries: [['Soft Soles', 'М\'які підошви', { dodge: 0.05, crit: 0.03 }], ['Soot in Every Pocket', 'Сажа в кожній кишені', { weaken: 0.08, dmg_shadow: 0.1 }]],
    crown: { fork: [['Thicker', 'Густіше'], { 'weak:taken': -0.09 }, ['Thinner', 'Рідше'], { 'evade:dmg': 0.25 }],
      grow: [['Quiet Exits', 'Тихі виходи'], { dodge: 0.05 }, 'clean', 60, 6, ['Three doors, two windows and a chimney.', 'Троє дверей, двоє вікон і димар.']],
      ring: { 'evade:shield': 0.04 }, cap: ['Nobody There', 'Там нікого'], high: [['They Hit the Coat Rack', 'Вони вдарили вішак'], ['It had it coming.', 'Він сам напросився.']],
      last: [['Smoke Without Fire', 'Дим без вогню'], { 'first:taken': -0.40, 'weak:dmg': 0.08 }, ['People say there is no such thing. You sell it by the jar.', 'Кажуть, такого не буває. Ви торгуєте ним на розлив.']] } },
  { id: 'gilder', role: 'flaskmaster', name: ['Gilder', 'Позолотник'], look: ['#f3cf5b', 'scale', 'coin'], lead: ['skill_pct', 'def_pct'],
    desc: ['Lead into gold took years. Foes into gold was an accident, and it pays better.', 'Свинець на золото забрав роки. Вороги на золото вийшли випадково, і платять за них краще.'],
    skills: [
      ['Gold Leaf', 'Сусальне золото', P, 'arcane', 'Very thin. It sticks to everything.', 'Дуже тонке. Липне до всього.', { mult: 1.4, fx: { mark: [0.12, 3] } }],
      ['Gilded Shell', 'Позолочена шкаралупа', S, 'arcane', 'Cheap underneath. Nobody has checked.', 'Під нею дешеве. Ніхто не перевіряв.', { shield: 0.3, fx: { brew: 1 } }],
      ['The Weight of It', 'Тягар золота', P, 'arcane', 'It is rich now. It can hardly move.', 'Тепер воно багате. Ледве ворушиться.', { mult: 2.3, stun: true }],
      ['Everything He Touched', 'Усе, чого він торкнувся', P, 'arcane', 'The king asked for it to stop. The king was very specific the first time.', 'Король просив припинити. А спершу король висловився дуже точно.', { mult: 2.7, exec: 0.35, emult: 4.4, fx: { mark: [0.15, 3] } }],
    ],
    masteries: [['Assay Office', 'Пробірна палата', { skill_pct: 0.14, gold_pct: 0.2 }], ['Coin Under the Tongue', 'Монета під язиком', { def_pct: 0.1, res_all: 0.06 }]],
    crown: { fork: [['Pure', 'Чисте'], { 'full:dmg': 0.12 }, ['Plated', 'Позолота'], { 'shield:taken': -0.09 }],
      grow: [['A Purse for Each Year', 'Гаманець на кожен рік'], { gold_pct: 0.3, skill_pct: 0.05 }, 'wins', 250, 10, ['You have not opened them. You like the sound.', 'Ви їх не відкривали. Вам подобається звук.']],
      ring: { 'start:shield': 0.10 }, cap: ['Royal Warrant', 'Королівський патент'], high: [['Even the Spoons', 'Навіть ложки'], ['Soup has been difficult.', 'Із супом тепер непросто.']],
      last: [['Statue Garden', 'Сад статуй'], { 'kill:shield': 0.10, 'mix:pow': 0.08 }, ['They look so surprised.', 'У них такий здивований вигляд.']] } },
];

export const ANSWERS = [
  { id: 'loose_steam', name: ['Loose Steam', 'Гаряча пара'], when: ['a blow wounds you', null], what: ['A jet of steam hits back for 65% of your attack and leaves the foe Burning.', 'Струмінь пари б\'є у відповідь на 65% вашої атаки, і ворог лишається у стані «Горить».'],
    line: ['Something was going to give. It gave.', 'Щось мало не витримати. Воно не витримало.'], trig: ['hit'], level: 12, cd: 4, dtype: 'fire', fx: { hit: 0.65, opens: 'burning' } },
  { id: 'behind_the_machine', name: ['Behind the Machine', 'За машину'], when: ['an announced blow comes', null], what: ['The blow is halved and a shield worth 16% of your health goes up.', 'Удар удвічі слабший, і здіймається щит у 16% вашого здоров\'я.'],
    line: ['The machine is insured. The rest is not.', 'Машина застрахована. Решта ні.'], trig: ['heavy'], level: 18, cd: 6, dtype: 'physical', fx: { brace: true, shield: 0.16 } },
  { id: 'the_red_button', name: ['The Red Button', 'Червона кнопка'], when: ['you fall below 35% health', 'ваше здоров\'я падає нижче 35%'], what: ['Everything goes off at once: 150% of your attack, and a shield worth 10% of your health.', 'Усе спрацьовує разом: 150% вашої атаки й щит у 10% вашого здоров\'я.'],
    line: ['There was a note next to it. Too late for the note.', 'Поруч була записка. Для записки вже пізно.'], trig: ['low'], level: 24, cd: 10, dtype: 'fire', fx: { hit: 1.5, shield: 0.1 } },
];

export const COMPANION = {
  titles: ['Siegewright', 'Flaskmaster'],
  a: [
    [['Bolted Collar', 'Нашийник на заклепках'], ['+3% to your armor per rank while it fights beside you.', null], 3, 'minor', { h_def_pct: 0.03 }],
    [['Carries the Toolbox', 'Носить скриньку'], ['+2% to your attack and spell power per rank while it fights beside you.', null], 3, 'minor', { h_atk_pct: 0.02 }],
    [['Steel Teeth', 'Сталеві зуби'], ['+4% attack per rank.', null], 3, 'minor', { atk_pct: 0.04 }],
    [['Fetches the Hammer', 'Приносить молоток'], ['Every 4th hit deals 60% more.', null], 1, 'notable', { every4: 0.6 }],
    [['Knows the Weak Rivet', 'Знає слабку заклепку'], ['Ignores 4% of the foe\'s resistance per rank.', null], 2, 'minor', { pen: 0.04 }],
    [['Spring in the Step', 'Пружина в кроці'], ['Skill, every 5 turns: a pounce off a spring for 200% damage.', 'Уміння, кожні 5 ходів: стрибок із пружини на 200% шкоди.'], 1, 'skill', { sk_artificer_a: 1 }],
    [['Mostly Original Parts', 'Деталі здебільшого рідні'], ['Keystone: +25% to all its stats.', null], 1, 'key', { all_pct: 0.25 }],
  ],
  b: [
    [['Tested on It First', 'Спершу випробувано на ньому'], ['+3% critical chance per rank.', null], 3, 'minor', { crit: 0.03 }],
    [['It Liked the Green One', 'Йому сподобалося зелене'], ['+4% chance to strike twice, per rank.', null], 3, 'minor', { dbl: 0.04 }],
    [['Glows a Little', 'Трохи світиться'], ['+1% to your critical chance per rank while it fights beside you.', null], 3, 'minor', { h_crit: 0.01 }],
    [['Smells the Wrong Bottle', 'Чує не ту пляшку'], ['While you are under 35% HP it deals 30% more damage.', null], 1, 'notable', { rally: 0.3 }],
    [['Licks the Spoon', 'Облизує ложку'], ['Heals you 0.4% of your max HP every turn, per rank.', null], 2, 'minor', { heal: 0.004 }],
    [['Little Barrel', 'Барильце на шиї'], ['Skill, every 5 turns: brings the little barrel and heals you for 10%.', 'Уміння, кожні 5 ходів: приносить барильце й зцілює вас на 10%.'], 1, 'skill', { sk_artificer_b: 1 }],
    [['Nobody Knows What It Was', 'Ніхто не знає, чим воно було'], ['Keystone: +25% to all its stats.', null], 1, 'key', { all_pct: 0.25 }],
  ],
};
export const COMPANION_SKILLS = { cols: 'id, every, kind, mult, n, pct, self_pct, name', rows: [['artificer_a', 5, 'blow', 2.0, 1, null, null, 'Spring in the Step'], ['artificer_b', 5, 'mend', null, null, 0.1, null, 'Little Barrel']] };
export const MERCENARY = { id: 'brass_porter', name: ['Brass Porter', 'Латунний носій'], icon: '🤖', role: 'guardian', dmg_type: 'physical', verb: 'thumps', hp_share: 0.95, atk_share: 0.3, def_share: 1.0, heal_pct: 0, taunt: true, min_level: 9, base_cost: 2100, level_cost: 440,
  blurb: ['Somebody left it at the inn to pay for a room. It carries bags, opens doors and stands in front of people.', 'Хтось лишив його в корчмі як плату за кімнату. Носить сумки, відчиняє двері й стає перед людьми.'], sort: 6 };

export const TRAINER = { name: ['Odile Brasswick', 'Оділія Латунь'], spot: ['Artificer trainer', 'Наставник механіків'], at: [-6, 6, 2], fac_at: [75, 80, 39], fac: ['A workshop with thick walls and a thin roof. The roof is cheaper to replace.', 'Майстерня з товстими стінами й тонким дахом. Дах дешевше міняти.'],
  quest: { kind: 'kill', target: 'moss_beetle', need: 3, title: ['Three Good Springs', 'Три добрі пружини'], intro: ['There is a spring inside a moss beetle. Nobody knows why, and I have stopped asking. I need three. Go and get them, and pay attention to how the thing comes apart. If you can see how it comes apart, you can see how it goes together. The rest is screws.',
    'Усередині мохового жука є пружина. Ніхто не знає навіщо, а я вже й не питаю. Мені потрібні три. Ідіть по них і придивіться, як жук розбирається. Хто бачить, як річ розбирається, той бачить, як вона складається. Решта то гвинти.'] } };

export const WEAPON = { wtype: 'crossbow', prof: 'crossbows', starter: 'cracked_crossbow', hands: 2, reach: 4, pierce: 0.2, far: 0, opening: 1, parting: 0.5, speed: 0.95, scale: 'dex', attrs: ['dex', 'intellect'], sort: 20, profSort: 29,
  shop: 'fletcher', craft: 'woodworking', station: 'ranged', recipeSort: 1000, inputs: "jsonb_build_object('plank_' || r.tier, 2, 'ingot_' || r.tier, 1)", tierName: ([en, uk]) => [`${en} Crossbow`, `${uk} арбалет`], name: ['Crossbow', 'Арбалет'], profName: ['Crossbows', 'Арбалети'],
  blurb: ['Two-handed, with bolts of its own. It hits with Dexterity from 4 steps and ignores 20% of physical resistance, 5% slower. You open every fight 1 step further away, and falling back looses a parting bolt at 50%.',
    'Дворучний, болти має свої. Б\'є Вправністю з 4 кроків й ігнорує 20% фізичного опору, на 5% повільніший. Кожен бій ви починаєте на крок далі, а відступаючи, пускаєте прощальний болт на 50%.'],
  profBlurb: ['Crossbows, for the Artificer.', 'Арбалети, для Механіка.'],
  starterName: ['Cracked Crossbow', 'Тріснутий арбалет'], starterFlavor: ['The crack is where the good ideas get in.', 'Крізь тріщину заходять добрі ідеї.'],
  tiers: [['Willow', 'Вербовий'], ['Yew', 'Тисовий'], ['Ironwood', 'Залізодеревний'], ['Bogoak', 'Моренодубовий'], ['Emberwood', 'Жарокорий'], ['Stormwood', 'Громобійний'], ['Thornwood', 'Терновий'], ['Ghostbark', 'Привидокорий'], ['Skyroot', 'Небокореневий'], ['Heartwood', 'Серцевинний']] };
export const SHOP_SORT = 2;
export const HEADGEAR = { id: 'goggles', attrs: ['dex', 'intellect'], recipeSort: 40, tierName: ([en, uk]) => [`${en} Goggles`, `${uk} окуляри`], tiers: [['Tin', 'Бляшані'], ['Copper', 'Мідні'], ['Brass', 'Латунні'], ['Smoked', 'Закопчені'], ['Riveted', 'Клепані'], ['Stormglass', 'Грозоскляні'], ['Quartz', 'Кварцові'], ['Obsidian', 'Обсидіанові'], ['Skyglass', 'Небоскляні'], ['Starlens', 'Зорелінзові']],
  flavor: ['Everything looks a little better through them. Mostly further away.', 'Крізь них усе трохи краще. Здебільшого тому, що далі.'] };
export const NAMED = [
  [6, 'common', 'Scarecrow\'s Argument', 'Аргумент опудала', 'The crows did not believe the hat.', 'Капелюхові ворони не повірили.', 'field_crow'],
  [11, 'uncommon', 'Cellar Door Opener', 'Відмикач льохів', 'Knocking is slower.', 'Стукати довше.', 'cellar_rat'],
  [16, 'common', 'Tax Collector', 'Збирач податків', 'It asks once, from forty paces.', 'Питає один раз, із сорока кроків.', 'briar_ram_briar_downs'],
  [21, 'uncommon', 'Second Opinion', 'Друга думка', 'It usually agrees with the first.', 'Зазвичай вона збігається з першою.', 'dust_devil'],
  [26, 'common', 'Widow\'s Doorbell', 'Удовин дзвінок', 'He came home late. She had been practising.', 'Він прийшов пізно. Вона тренувалася.', 'blind_crawler'],
  [31, 'rare', 'Saint of Small Holes', 'Святий малих дірок', 'Patron of sieves, colanders and people who stood too close.', 'Покровитель сит, друшляків і тих, хто стояв заблизько.', 'brass_automaton_honey_firesands'],
  [36, 'uncommon', 'Letter of Dismissal', 'Лист про звільнення', 'Short, clear, effective at once.', 'Короткий, ясний, чинний негайно.', 'black_acolyte_marlabbey'],
  [42, 'uncommon', 'Harbourmaster\'s No', 'Начальникове «ні»', 'The ship did not dock.', 'Корабель не причалив.', 'corsair_bosun_drowncove'],
  [48, 'rare', 'Argument Against Wings', 'Довід проти крил', 'So far nobody has come down to discuss it.', 'Обговорити це поки що ніхто не спустився.', 'cliff_wyvern_sunkcrag'],
  [54, 'uncommon', 'Kiln Sister', 'Сестра печі', 'The stock is warm. It is always warm.', 'Ложе тепле. Воно завжди тепле.', 'ash_fiend_salt_fire_pits'],
  [60, 'rare', 'Patience of the Deep', 'Терпіння глибин', 'It was loaded before the mountain was.', 'Його зарядили раніше, ніж насипали гору.', 'deep_wurm_saltpit'],
  [66, 'rare', 'Final Draft', 'Остаточна редакція', 'All the earlier versions exploded.', 'Усі попередні версії вибухнули.', 'barbed_seedling_motherbarb'],
];

/** Effects that exist from this update on (src/lib/whenfx.ts has their words). */
export const NEW_EFFECTS = ['press:cap', 'press:keep', 'press:burst', 'press:safe', 'mach:pow', 'mach:parts', 'mach:count', 'mach:scrap', 'vial:cap', 'vial:free', 'mix:pow', 'evade:shield'];
/** The first steps of the shared tree beside the crest: Dexterity is what the crossbow hits with. */
export const WEB_TRAVEL = ['w_p30', 'w_p31'].map((id) => [id, { a_dex: 4 }, 'Dexterity']);
