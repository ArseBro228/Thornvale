// v0.35.6: the Augur. Everything about the class that is data, English and Ukrainian side by side.
// Certainty = Певність, omen = прикмета (comes true = справджується), hand = рука, deck = колода, discard = відбій, suit = масть, It Is Written = Так написано,
// Double or Nothing = Подвійно або нічого, Another Three = Ще три, deck of cards = колода карт, veil = вуаль, Doomreader = Лиховісник, Fatebinder = Долеплет.
import { P, S } from './lib.mjs';

export const CLASS = { id: 'augur', prefix: 'au', name: ['Augur', null] };
const C = ['Certainty', 'Певності', 'вся ваша Певність'];
export const RES = { doomreader: C, fatebinder: C, class: C };

// ---- skills of the class: [level, mana, cooldown, tome, gold (null = by level), points]
export const CLASS_SLOTS = [[1, 10, 4], [5, 15, 5], [10, 20, 6], [15, 24, 6], [22, 30, 7], [30, 50, 8, true], [38, 45, 9, true], [45, 60, 7, false, 7000, 2], [55, 65, 9, false, 10500, 2], [65, 95, 10, false, 15000, 2]];
export const CLASS_SKILLS = [
  ['Cut the Deck', 'Зняти колоду', P, 'physical', 'You cut the deck. The foe was standing behind it.', 'Ви знімаєте колоду. За нею стояв ворог.', { mult: 1.5 }],
  ['Two of Blades', 'Двійка клинків', P, 'physical', 'There are two of them. It says so on the card.', 'Їх двоє. На карті так і написано.', { mult: 0.85, hits: 2 }],
  ['A Good Feeling About This', 'Добре передчуття', S, 'arcane', 'You get it about twice a year. Once it was only the soup.', 'Таке буває разів зо два на рік. Одного разу то була просто юшка.', { buff: ['atk', 0.18, 3], fx: { sure: 1 } }],
  ['Reading the Tea Leaves', 'Ворожіння на чаї', S, 'arcane', 'First you have to drink the tea. That is the part that works.', 'Спершу чай треба випити. Оце й помагає.', { heal: 0.18, fx: { sure: 1 } }],
  ['You Will Meet a Stranger', 'Чекайте на гостя', P, 'arcane', 'Tall and dark, and coming from the left.', 'Високий, темний. Надійде зліва.', { mult: 1.5, weak: [0.2, 3] }],
  ['The Hanged Man', 'Повішений', P, 'shadow', 'He says that the view is better from there.', 'Каже, що звідти краще видно.', { mult: 1.3, dot: [0.35, 3] }],
  ['I Told You So', 'Хто б сумнівався', P, 'arcane', 'You did not. But you were just about to.', 'Усі сумнівалися. Ви найдужче.', { mult: 1.6, fx: { held: 0.14 } }],
  ['The Tower', 'Вежа', P, 'lightning', 'Somebody always lives on the top floor.', 'На горішньому поверсі завжди хтось живе.', { mult: 1.9, stun: true }],
  ['Pick a Card', 'Виберіть карту', P, 'arcane', 'Any card. Not that one.', 'Будь-яку. Тільки не цю.', { mult: 1.9, fx: { dice: [0.6, 1.9] } }],
  ['The World', 'Світ', P, 'arcane', 'The last card in the deck. It is larger than it looks.', 'Остання карта в колоді. Вона більша, ніж здається.', { mult: 2.0, fx: { pour: 0.35 } }],
];

// ---- what the class carries besides its skills: always at hand, in no slot (scope 'kit'). The first two are cards: they fill up a deck that is still thin.
export const KIT = [
  { id: 'the_fool', level: 1, mana: 0, cd: 1, sk: ['The Fool', 'Блазень', P, 'physical', 'He walks off the cliff every time. Every time he is fine.', 'Щоразу сходить з кручі. І щоразу йому нічого.', { mult: 1.15, fx: { plain: 1 } }] },
  { id: 'the_full_cup', level: 1, mana: 0, cd: 1, sk: ['The Full Cup', 'Повна чаша', S, 'arcane', 'It is full because nobody has dared to try it.', 'Повна, бо ніхто не зважився скуштувати.', { heal: 0.06, mana: 0.05, fx: { plain: 1 } }] },
  { id: 'it_is_written', level: 10, role: 'doomreader', mana: 0, cd: 8, sk: ['It Is Written', 'Так написано', S, 'arcane', 'In small letters, and by you. But it is written.', 'Дрібними літерами, і вашою рукою. Але ж написано.', { fx: { written: 1 },
    text: ['Every omen that waits comes true at once, whatever the foe does, at 70% of its worth. It costs no turn.', 'Кожна прикмета, що чекає, справджується негайно, хоч що робить ворог, але на 70% своєї сили. Не забирає ходу.'] }] },
  { id: 'double_or_nothing', level: 10, role: 'fatebinder', mana: 0, cd: 3, sk: ['Double or Nothing', 'Подвійно або нічого', S, 'arcane', 'A coin has two sides. You have seen one of them.', 'У монети два боки. Один із них ви бачили.', { fx: { toss: 1 },
    text: ['You toss a coin. If you win, your blows are doubled until the turn ends. If you lose, they are worth nothing, and all your Certainty is gone. You win 50% of the time, and 6% more often for each Certainty. It costs no turn.',
      'Ви кидаєте монету. Виграли: до кінця ходу ваші удари подвоєні. Програли: вони не варті нічого, і вся ваша Певність зникає. Шанс виграти 50%, і ще 6% за кожну одиницю Певності. Не забирає ходу.'] }] },
  { id: 'another_three', level: 10, role: 'fatebinder', mana: 0, cd: 3, sk: ['Another Three', 'Ще три', S, 'arcane', 'These three were not yours. You felt it at once.', 'Ці три були не ваші. Ви одразу це відчули.', { fx: { redeal: 1 },
    text: ['You throw away your hand and draw a new one. It costs no turn.', 'Ви скидаєте всі карти з руки й берете нові. Не забирає ходу.'] }] },
];

// ---- subclasses
export const ROLES = [
  { id: 'doomreader', name: ['Doomreader', 'Лиховісник'], role: ['Always expects the worst', 'Завжди чекає найгіршого'],
    blurb: ['It will end badly. You say so every time, and one day all of it will be true.', 'Усе скінчиться погано. Ви кажете це щоразу, і колись справдиться геть усе.'],
    effects: { dmg_pct: 0.05, crit: 0.03, mregen: 0.01 }, lead: 'skill_pct',
    drill: [['Bad News Before Breakfast', 'Погана новина натще'], ['Doomreader only. Stronger skills.', 'Лише для Лиховісника. Сильніші вміння.'], 'skill_pct', 0.02],
    skills: [
      ['It Gets Worse', 'Далі буде гірше', P, 'shadow', 'You do not say what. You only nod.', 'Що саме, ви не кажете. Лише киваєте.', { mult: 1.6, dot: [0.3, 3] }],
      ['The Bad News First', 'Спершу погана новина', P, 'arcane', 'There is no good news. It is only a manner of speaking.', 'Доброї немає. Це так лише кажуть.', { mult: 1.4, fx: { omen: 0.35 } }],
      ['Cold Reading', 'Холодне читання', P, 'frost', 'You have suffered a loss. No? Then you will.', 'Ви пережили втрату. Ні? То переживете.', { mult: 1.5, weak: [0.2, 3] }],
      ['Mark My Words', 'Згадаєте моє слово', P, 'arcane', 'The foe does. They are heavy words.', 'Ворог згадує. Слово важке.', { mult: 1.3, fx: { mark: [0.12, 3], sure: 1 } }],
    ],
    trunk: {
      fork: [['Far Sight', 'Далекий зір'], { 'omen:far': 0.3 }, ['You see it from a long way off. It does not get better as it comes closer.', 'Ви бачите це здалеку. Ближче воно не кращає.'],
        ['Plain Sight', 'На видноті'], { 'omen:dmg': 0.12 }, ['It was on the table the whole time.', 'Воно весь час лежало на столі.']],
      combo: [['Everything Means Something', 'Усе щось та означає'], { 'combo:dmg': 0.05, 'omen:dmg': 0.08 }, ['The crow. The spoon. The other crow.', 'Ворона. Ложка. Друга ворона.']],
      curse: [['Nobody Invites You Any More', 'Вас більше не запрошують'], { 'sure:dmg': 0.03, 'omen:dmg': 0.15, hp_pct: -0.1 }, ['You told one bride the truth. Only one.', 'Ви сказали правду одній нареченій. Лише одній.']] } },
  { id: 'fatebinder', name: ['Fatebinder', 'Долеплет'], role: ['Leaves nothing to chance', 'Нічого не лишає на випадок'],
    blurb: ['Luck comes with practice. Yours comes out of your sleeve.', 'Удача приходить із досвідом. Ваша приходить із рукава.'],
    effects: { dmg_pct: 0.05, hp_pct: 0.04, dodge: 0.02 }, lead: 'atk_pct',
    drill: [['An Honest Face', 'Чесне обличчя'], ['Fatebinder only. More attack.', 'Лише для Долеплета. Більше атаки.'], 'atk_pct', 0.02],
    skills: [
      ['Up the Sleeve', 'З рукава', P, 'physical', 'You have four aces. Then you have four more.', 'У вас чотири тузи. А потім ще чотири.', { mult: 1.4, fx: { draw: 1 } }],
      ['One for You, One for Me', 'Одна вам, одна мені', P, 'physical', 'And one in the eye.', 'І одна в око.', { mult: 0.55, hits: 3 }],
      ['A Lucky Coin', 'Щаслива монета', S, 'arcane', 'It has stopped three arrows. It has never bought anything.', 'Спинила три стріли. Не купила ще нічого.', { shield: 0.12, fx: { sure: 1 } }],
      ['The Wheel Turns', 'Колесо крутиться', P, 'lightning', 'It lands on red. So does the foe.', 'Випадає червоне. Ворогові теж.', { mult: 1.7, dot: [0.3, 3], fx: { dice: [0.6, 1.7] } }],
    ],
    trunk: {
      fork: [['Long Fingers', 'Довгі пальці'], { 'hand:size': 1 }, ['They are in the deck before the deck is open.', 'Вони вже в колоді, а колоду ще не відкрили.'],
        ['Quick Fingers', 'Швидкі пальці'], { 'row:dmg': 0.12 }, ['Nobody saw it. You are not sure yourself.', 'Ніхто не помітив. Ви й самі не певні.']],
      combo: [['Three of a Kind', 'Три однакові'], { 'combo:dmg': 0.05, 'row:dmg': 0.08 }, ['The third one is from another deck. Do not turn it over.', 'Третя з іншої колоди. Не перевертайте її.']],
      curse: [['The House Always Wins', 'Заклад не програє'], { 'toss:odds': 0.08, 'row:dmg': 0.15, def_pct: -0.12 }, ['It was not your house. You know that now.', 'Заклад був не ваш. Тепер ви це знаєте.']] } },
];
export const ROLE_SLOTS = [[10, 20, 6], [13, 20, 6], [16, 24, 6], [19, 26, 7]];

// ---- masteries: the four of the class, then two in each specialization
export const MASTERIES = [
  ['It Is All in Your Face', 'Усе на обличчі написано', { skill_pct: 0.12, crit: 0.03 }],
  ['Stayed at Home That Day', 'Того дня краще вдома', { hp_pct: 0.14, dodge: 0.02 }],
  ['Nothing Left to Lose', 'Втрачати вже нічого', { atk_pct: 0.15, crit_dmg: 0.15, heal_power: -0.1 }],
  ['Cross My Palm', 'Позолотіть ручку', { loot_pct: 0.3, gold_pct: 0.15, xp_pct: 0.08 }],
];
export const TRUNK_MASTERIES = { first: 'm_it_is_all_in_your_face', m10: 'm_stayed_at_home_that_day', m15: 'm_nothing_left_to_lose', m25: 'm_cross_my_palm', dark: 'm_nothing_left_to_lose' };

export const SPEC_SLOTS = [[20, 22, 5], [26, 34, 6], [33, 46, 7], [40, 65, 9, true]];
export const SPECS = [
  // ------------------------------------------------------------------ Doomreader
  { id: 'nightreader', role: 'doomreader', name: ['Nightreader', 'Сновида'], look: ['#7566c4', 'moon', 'eye'], lead: ['skill_pct', 'lifesteal'],
    desc: ['You read by the light of things that should not glow.', 'Ви читаєте при світлі того, що світитися не мало б.'],
    skills: [
      ['The Moon, Upside Down', 'Місяць догори дном', P, 'shadow', 'Whatever was in it falls out.', 'З нього все повипадало.', { mult: 1.6, drain: 0.25 }],
      ['A Page in the Dark', 'Сторінка в темряві', P, 'shadow', 'You cannot read it. It is reading you.', 'Прочитати її не можна. Це вона читає вас.', { mult: 1.4, dot: [0.4, 3] }],
      ['Somebody Is Standing There', 'Там хтось стоїть', P, 'shadow', 'Behind the foe. No, it has moved.', 'За спиною у ворога. Ні, вже не там.', { mult: 1.8, weak: [0.25, 3] }],
      ['Everybody Dreams of It', 'Це сниться всім', P, 'shadow', 'Tonight it is awake.', 'Цієї ночі воно не спить.', { mult: 2.1, fx: { await: 0.35 } }],
    ],
    masteries: [['Black Coffee', 'Чорна кава', { skill_pct: 0.1, mana_pct: 0.08 }], ['Sleeps with One Eye', 'Спить одним оком', { lifesteal: 0.04, dodge: 0.02 }]],
    crown: { fork: [['Open Window', 'Відчинене вікно'], { 'night:dmg': 0.12 }, ['Drawn Curtains', 'Запнуті штори'], { 'omen:heal': 0.04 }],
      grow: [['Nights Without Sleep', 'Ночі без сну'], { skill_pct: 0.08 }, 'night', 60, 10, ['You counted sheep. One of them counted you.', 'Ви лічили овець. Одна з них лічила вас.']],
      ring: { 'omen:heal': 0.02 }, cap: ['Bedtime Story', 'Казка на ніч'], high: [['The Lamp Is Out', 'Лампа згасла'], ['You can still see the page. That is not the lamp.', 'Сторінку й далі видно. Але це не лампа.']],
      last: [['Wake Up', 'Прокидайтеся'], { 'omen:dmg': 0.12, 'night:dmg': 0.1 }, ['You have told everybody this. Nobody was asleep.', 'Ви казали це всім. Ніхто й не спав.']] } },
  { id: 'stargazer', role: 'doomreader', name: ['Stargazer', 'Звіздар'], look: ['#8fb4e8', 'star', 'star'], lead: ['skill_pct', 'crit'],
    desc: ['The stars are far away and they do not care. You take it personally.', 'Зорі далеко, і їм байдуже. Ви це сприймаєте особисто.'],
    skills: [
      ['Make a Wish', 'Загадайте бажання', P, 'arcane', 'Quickly. And lower your head.', 'Швидше. І пригніться.', { mult: 1.5, fx: { omen: 0.5 } }],
      ['Mercury Again', 'Знову Меркурій', P, 'lightning', 'It is always Mercury.', 'Завжди це він.', { mult: 1.5, dot: [0.3, 3] }],
      ['Nine Planets in a Row', 'Дев\'ять планет у ряд', P, 'arcane', 'There are eight. The ninth is new.', 'Їх вісім. Дев\'ята нова.', { mult: 0.5, hits: 4 }],
      ['Somebody Put Out the Sun', 'Хтось погасив сонце', P, 'fire', 'It will be back. It has always come back.', 'Воно повернеться. Досі завжди поверталося.', { mult: 2.0, stun: true }],
    ],
    masteries: [['A Stiff Neck', 'Затерпла шия', { skill_pct: 0.1, res_all: 0.04 }], ['Born Under It', 'Під нею й народжені', { crit: 0.04, crit_dmg: 0.1 }]],
    crown: { fork: [['Next Year', 'Наступного року'], { 'omen:far': 0.3 }, ['Next Week', 'Наступного тижня'], { 'omen:mana': 0.05 }],
      grow: [['Charted Stars', 'Записані зорі'], { crit: 0.05 }, 'crits', 500, 10, ['You have named all of them after the same person.', 'Усі ви назвали на честь однієї людини.']],
      ring: { 'omen:far': 0.15 }, cap: ['It Was in the Stars', 'Так стояли зорі'], high: [['A Hole in the Roof', 'Діра в даху'], ['Now it is an observatory.', 'Тепер це обсерваторія.']],
      last: [['The Last One Blinked', 'Остання кліпнула'], { 'omen:count': 1 }, ['You waved. It is polite.', 'Ви помахали. Так чемно.']] } },
  { id: 'bonecaster', role: 'doomreader', name: ['Bonecaster', 'Кісткокид'], look: ['#d8cfb4', 'bone', 'bone'], lead: ['crit_dmg', 'atk_pct'],
    desc: ['You ask the bones. They used to belong to somebody who knew.', 'Ви питаєте в кісток. Колись вони належали тому, хто знав.'],
    skills: [
      ['Throw a Six', 'Викинути шістку', P, 'physical', 'It has six sides. You have never seen the fifth.', 'У неї шість боків. П\'ятого ви ще не бачили.', { mult: 1.7, fx: { dice: [0.6, 1.8] } }],
      ['Knuckle by Knuckle', 'Кісточка за кісточкою', P, 'physical', 'Three of them are yours. Were yours.', 'Три з них ваші. Були ваші.', { mult: 0.6, hits: 3 }],
      ['It Says No', 'Каже, що ні', P, 'shadow', 'You had not asked it anything yet.', 'Ви ще нічого й не питали.', { mult: 1.6, weak: [0.2, 3] }],
      ['The Long Bone', 'Довга кістка', P, 'physical', 'It has never been wrong. It has never been polite either.', 'Вона ще не помилялася. Чемною теж не була.', { mult: 2.0, dot: [0.35, 3] }],
    ],
    masteries: [['Grandfather\'s Teeth', 'Дідусеві зуби', { crit_dmg: 0.25, crit: 0.02 }], ['Rattles When You Walk', 'Торохтить на ходу', { atk_pct: 0.1, res_all: 0.04 }]],
    crown: { fork: [['Weighted', 'Зі свинцем'], { 'dice:low': 0.25 }, ['Hollow', 'Порожниста'], { 'dice:dmg': 0.15 }],
      grow: [['Bones in the Bag', 'Кістки в торбі'], { crit_dmg: 0.2 }, 'wins', 400, 10, ['One of them hums. You have stopped looking for it.', 'Одна з них наспівує. Ви вже не шукаєте яка.']],
      ring: { 'dice:dmg': 0.08 }, cap: ['Ask Nicely', 'Питайте чемно'], high: [['Two of Them Agree', 'Дві згодні'], ['It has not happened before. You put the others away.', 'Такого ще не було. Решту ви сховали.']],
      last: [['They Asked You Back', 'Вони питають у відповідь'], { 'dice:dmg': 0.15, 'dice:low': 0.2 }, ['You did not know either.', 'Ви теж не знали.']] } },
  { id: 'doomsayer', role: 'doomreader', name: ['Doomsayer', 'Накликайло'], look: ['#e0623c', 'flame', 'flame'], lead: ['atk_pct', 'crit'],
    desc: ['You shout it in the market every morning. Today they are listening.', 'Щоранку ви кричите це на ринку. Сьогодні вас слухають.'],
    skills: [
      ['The End Is Near', 'Кінець близько', P, 'fire', 'About six steps.', 'Кроків шість.', { mult: 1.5, dot: [0.35, 3] }],
      ['Say It Louder', 'Гучніше', S, 'fire', 'The ones at the back have not heard that they are doomed.', 'Задні не розчули, що їм кінець.', { buff: ['atk', 0.2, 3], fx: { sure: 2 } }],
      ['It Was in Small Print', 'Там було дрібним', P, 'fire', 'At the bottom, under the part about the refund.', 'Унизу, під тим, що про повернення грошей.', { mult: 1.7, fx: { held: 0.15 } }],
      ['Today, Then', 'То сьогодні', P, 'fire', 'You kept moving the date. That is over now.', 'Ви весь час переносили дату. Годі.', { mult: 2.0, fx: { pour: 0.4 } }],
    ],
    masteries: [['A Voice Like a Gate', 'Голос як брама', { atk_pct: 0.1, res_all: 0.04 }], ['Right Once a Year', 'Раз на рік має рацію', { crit: 0.04, skill_pct: 0.05 }]],
    crown: { fork: [['No Doubt About It', 'Жодного сумніву'], { 'sure:dmg': 0.03 }, ['Told You at Breakfast', 'Казали ще за сніданком'], { 'sure:start': 2 }],
      grow: [['Ends of the World', 'Кінці світу'], { atk_pct: 0.08 }, 'combos', 300, 10, ['You have announced eleven. This one is the good one.', 'Ви оголосили одинадцять. Цей справжній.']],
      ring: { 'sure:dmg': 0.01 }, cap: ['Any Minute Now', 'Ось-ось'], high: [['An Empty Market', 'Порожній ринок'], ['They have all gone home to pack. You are a little proud.', 'Усі пішли додому складатися. Вам трохи приємно.']],
      last: [['As Announced', 'Як і було оголошено'], { 'sure:cap': 1, 'sure:dmg': 0.01 }, ['It was on a Tuesday. You had said Wednesday.', 'У вівторок. Ви казали, що в середу.']] } },
  { id: 'hexturner', role: 'doomreader', name: ['Hexturner', 'Відведилихо'], look: ['#7fae8a', 'thorn', 'shield'], lead: ['def_pct', 'thorns'],
    desc: ['You turn bad luck away. It goes to the neighbours.', 'Ви відводите лихо. Воно йде до сусідів.'],
    skills: [
      ['Salt over the Shoulder', 'Сіль через плече', P, 'physical', 'The left one. Somebody is standing there.', 'Через ліве. Там хтось стоїть.', { mult: 1.5, weak: [0.2, 3] }],
      ['Knock on Wood', 'Постукати по дереву', S, 'physical', 'You knock. Something in there knocks back.', 'Ви стукаєте. Зсередини стукають у відповідь.', { guard: true, shield: 0.16, fx: { sure: 1 } }],
      ['Twice That to You', 'І вам удвічі більше', P, 'shadow', 'You say it kindly. That is what makes it work.', 'Ви кажете це лагідно. Тому й діє.', { mult: 1.7, drain: 0.2 }],
      ['Return to Sender', 'Повернути відправнику', P, 'arcane', 'It had the wrong address. It has the right one now.', 'Адреса була не та. Тепер та.', { mult: 1.9, stun: true, heal: 0.08 }],
    ],
    masteries: [['A Horseshoe in the Hat', 'Підкова в капелюсі', { def_pct: 0.1, hp_pct: 0.06 }], ['Nettles in the Pocket', 'Кропива в кишені', { thorns: 0.15, res_all: 0.03 }]],
    crown: { fork: [['Crossed Fingers', 'Схрещені пальці'], { 'omen:shield': 0.06 }, ['Crossed Toes', 'Схрещені пальці ніг'], { 'omen:keep': 1 }],
      grow: [['Broken Mirrors', 'Розбиті дзеркала'], { def_pct: 0.08 }, 'long', 120, 10, ['Seven years each. You have booked four centuries.', 'По сім років за кожне. У вас розписано на чотири століття.']],
      ring: { 'omen:shield': 0.03 }, cap: ['Spit Three Times', 'Тричі сплюнути'], high: [['The Neighbours Have Moved', 'Сусіди виїхали'], ['They left a note. It is about you.', 'Лишили записку. Вона про вас.']],
      last: [['Nothing Ever Happens Here', 'Тут ніколи нічого не стається'], { 'omen:shield': 0.05, 'hurt:taken': -0.08 }, ['You work very hard for that.', 'Ви для цього тяжко працюєте.']] } },
  // ------------------------------------------------------------------ Fatebinder
  { id: 'gambler', role: 'fatebinder', name: ['Gambler', 'Азартник'], look: ['#e2bd4a', 'scale', 'coin'], lead: ['crit', 'crit_dmg'],
    desc: ['You can stop whenever you want. You have never wanted to.', 'Ви можете спинитися, коли схочете. Ви ще ні разу не хотіли.'],
    skills: [
      ['All In', 'Ва-банк', P, 'physical', 'The horse, the house and the other horse.', 'Кінь, хата і другий кінь.', { mult: 1.8, fx: { dice: [0.5, 1.9] } }],
      ['The Last Coin', 'Остання монета', P, 'physical', 'It is the fourth last coin this week.', 'Це вже четверта остання за тиждень.', { mult: 1.6, weak: [0.2, 3] }],
      ['Lucky Socks', 'Щасливі шкарпетки', S, 'arcane', 'They have never been washed. It would be a risk.', 'Їх ніколи не прали. Надто ризиковано.', { heal: 0.12, fx: { sure: 2 } }],
      ['Do Not Count It Yet', 'Ще не лічіть', P, 'shadow', 'Not at the table. Not at home either.', 'Не за столом. І вдома теж не варто.', { mult: 2.0, dot: [0.35, 3] }],
    ],
    masteries: [['One More Round', 'Ще одну партію', { crit: 0.04, crit_dmg: 0.1 }], ['Has Lost a Boot Before', 'Уже програвали чобіт', { atk_pct: 0.1, hp_pct: 0.05 }]],
    crown: { fork: [['Two-Headed Coin', 'Монета з двома орлами'], { 'toss:odds': 0.08 }, ['Borrowed Coin', 'Позичена монета'], { 'toss:dmg': 0.3 }],
      grow: [['Lucky Nights', 'Щасливі ночі'], { crit: 0.05 }, 'crits', 500, 10, ['You remember all six.', 'Ви пам\'ятаєте всі шість.']],
      ring: { 'toss:odds': 0.03 }, cap: ['One More and I Go Home', 'Ще раз, і додому'], high: [['Somebody Else\'s Horse', 'Чужий кінь'], ['You won it fairly. It does not believe you.', 'Ви виграли його чесно. Він вам не вірить.']],
      last: [['Home by Morning', 'Удома до ранку'], { 'toss:dmg': 0.3, 'toss:odds': 0.05 }, ['It is somebody else\'s home. You won that too.', 'Дім чужий. Його ви теж виграли.']] } },
  { id: 'croupier', role: 'fatebinder', name: ['Croupier', 'Круп\'є'], look: ['#4fa583', 'leaf', 'palm'], lead: ['skill_pct', 'double_strike'],
    desc: ['Place your bets. You take yours back while nobody is looking.', 'Робіть ставки. Свою ви забираєте, поки ніхто не бачить.'],
    skills: [
      ['Cards on the Table', 'Карти на стіл', P, 'physical', 'All of them, and quickly, and one after another.', 'Усі, швидко й одну за одною.', { mult: 0.6, hits: 3 }],
      ['A New Deck', 'Нова колода', S, 'arcane', 'You break the seal. You had closed it yourself.', 'Ви зриваєте печатку. Самі ж її й ставили.', { mana: 0.12, fx: { draw: 2 } }],
      ['Burn a Card', 'Спалити карту', P, 'fire', 'It is a rule of the game. Nobody said whose card.', 'Таке правило гри. Чию саме карту, ніхто не казав.', { mult: 1.6, dot: [0.35, 3], fx: { draw: 1 } }],
      ['No More Bets', 'Ставок більше немає', P, 'arcane', 'Hands off the table. That one was a hand.', 'Руки зі столу. А то чия рука?', { mult: 1.9, stun: true }],
    ],
    masteries: [['White Gloves', 'Білі рукавички', { skill_pct: 0.1, mana_pct: 0.08 }], ['Deals with Both Hands', 'Здає обома руками', { double_strike: 0.05, atk_pct: 0.05 }]],
    crown: { fork: [['Six Decks at Once', 'Шість колод разом'], { 'deck:dmg': 0.02 }, ['A Thin Deck', 'Тонка колода'], { 'hand:back': 0.15 }],
      grow: [['Cards Dealt', 'Роздані карти'], { skill_pct: 0.08 }, 'blows', 500, 10, ['Nobody has complained. Nobody has come back either.', 'Ніхто не скаржився. Ніхто й не повертався.']],
      ring: { 'hand:back': 0.07 }, cap: ['The House Pays', 'Платить заклад'], high: [['The Chair Is Warm', 'Стілець іще теплий'], ['Somebody has just lost everything on it. Sit down.', 'На ньому щойно програли все. Сідайте.']],
      last: [['Closing Time', 'Зачиняємося'], { 'hand:size': 1 }, ['You turn the sign over. It is an ace.', 'Ви перевертаєте табличку. Там туз.']] } },
  { id: 'highroller', role: 'fatebinder', name: ['High Roller', 'Козир'], look: ['#b88ad0', 'petal', 'glass'], lead: ['atk_pct', 'pen'],
    desc: ['You sit only at tables where the chairs are nailed down.', 'Ви сідаєте лише за ті столи, де стільці прибито.'],
    skills: [
      ['Raise', 'Підняти ставку', P, 'physical', 'You raise it over your head first.', 'Спершу ви піднімаєте її над головою.', { mult: 1.7, fx: { held: 0.12 } }],
      ['And Raise Again', 'І ще підняти', P, 'lightning', 'Nobody asked you to. That is why it hurts.', 'Вас ніхто не просив. Тому й болить.', { mult: 1.5, dot: [0.3, 3], fx: { sure: 1 } }],
      ['Look at These Cuffs', 'Гляньте на манжети', S, 'arcane', 'While they are looking, there is nothing in them.', 'Поки на них дивляться, там нічого немає.', { buff: ['crit', 0.15, 3], fx: { sure: 1 } }],
      ['Everything on Black', 'Усе на чорне', P, 'shadow', 'Then you paint the wheel.', 'А тоді ви фарбуєте колесо.', { mult: 2.1, fx: { pour: 0.38 } }],
    ],
    masteries: [['Tips the Doorman', 'Дає на чай швейцарові', { atk_pct: 0.1, gold_pct: 0.1 }], ['A Diamond Pin', 'Шпилька з діамантом', { pen: 0.06, crit: 0.02 }]],
    crown: { fork: [['Three Aces', 'Три тузи'], { 'row:same': 0.35 }, ['A Bit of Everything', 'Усього потроху'], { 'row:mix': 0.2 }],
      grow: [['Tables Closed', 'Зачинені столи'], { atk_pct: 0.08 }, 'wins', 400, 10, ['They see you coming and put the chairs up.', 'Щойно вас побачать, піднімають стільці на столи.']],
      ring: { 'row:dmg': 0.05 }, cap: ['Keep the Change', 'Решти не треба'], high: [['A Room Without a Number', 'Кімната без номера'], ['It is free. It has been free for you since the fire.', 'Безкоштовна. Для вас вона безкоштовна відтоді, як сталася пожежа.']],
      last: [['The Last Table', 'Останній стіл'], { 'row:dmg': 0.15, 'row:same': 0.2 }, ['You are the only one at it. You are losing.', 'За ним лише ви. І ви програєте.']] } },
  { id: 'trickhand', role: 'fatebinder', name: ['Trickhand', 'Шулер'], look: ['#d66f8c', 'feather', 'mask'], lead: ['dodge', 'crit'],
    desc: ['Your right hand does not know what the left one is doing. It has been told not to ask.', 'Права рука не знає, що робить ліва. Їй веліли не питати.'],
    skills: [
      ['The Fifth Ace', 'П\'ятий туз', P, 'physical', 'There are four in a deck. Everybody is too polite to say it.', 'У колоді їх чотири. Усі надто чемні, щоб сказати.', { mult: 1.5, crit: true }],
      ['Marked Cards', 'Крапані карти', P, 'physical', 'Now the foe is marked too.', 'Тепер крапаний і ворог.', { mult: 1.4, fx: { mark: [0.12, 3], draw: 1 } }],
      ['Is That a Bird', 'Це що, птах', P, 'arcane', 'It looks up. They always look up.', 'Воно дивиться вгору. Усі дивляться.', { mult: 1.6, weak: [0.25, 3] }],
      ['Beneath the Tablecloth', 'Під скатертиною', P, 'physical', 'That is where the game is really played.', 'Там і йде справжня гра.', { mult: 2.0, dot: [0.35, 3] }],
    ],
    masteries: [['Sits by the Door', 'Сідає біля дверей', { dodge: 0.03, res_all: 0.04 }], ['Eleven Fingers', 'Одинадцять пальців', { crit: 0.04, atk_pct: 0.05 }]],
    crown: { fork: [['Out the Window', 'Через вікно'], { 'evade:dmg': 0.15 }, ['Down the Drainpipe', 'По ринві'], { 'omen:back': 0.4 }],
      grow: [['Taverns You Cannot Enter', 'Шинки, куди вам зась'], { dodge: 0.05 }, 'clean', 250, 10, ['There is a drawing of you by the door. It is not even a good one.', 'Біля дверей висить ваш портрет. Ще й невдалий.']],
      ring: { 'hand:back': 0.06 }, cap: ['It Was Never There', 'Її там і не було'], high: [['A Card Behind the Ear', 'Карта за вухом'], ['It is not your ear.', 'Вухо не ваше.']],
      last: [['Nobody Is Dealing', 'Ніхто не здає'], { 'hand:back': 0.12, 'row:dmg': 0.08 }, ['And still everybody has cards.', 'А карти в усіх є.']] } },
  { id: 'weirdkeeper', role: 'fatebinder', name: ['Weirdkeeper', 'Ниткар'], look: ['#8fc9c4', 'wave', 'heart'], lead: ['heal_power', 'hp_pct'],
    desc: ['Three old women spin the thread. You hold the ball of wool.', 'Три бабусі прядуть нитку. Ви тримаєте клубок.'],
    skills: [
      ['A Knot in the Thread', 'Вузол на нитці', P, 'arcane', 'It was a very straight life until you.', 'До вас це було дуже рівне життя.', { mult: 1.5, weak: [0.2, 3] }],
      ['Spun Double', 'Пряжа вдвоє', S, 'arcane', 'It will hold. They have used it for worse.', 'Витримає. Вона й не таке тримала.', { heal: 0.16, party: true }],
      ['Cut It Here', 'Різати тут', P, 'physical', 'They are arguing where. You have the scissors.', 'Вони сперечаються де. А ножиці у вас.', { mult: 1.7, exec: 0.3, emult: 2.6 }],
      ['They Dropped a Stitch', 'Пропустили петлю', P, 'arcane', 'Somebody has just fallen through it.', 'Хтось саме крізь неї провалився.', { mult: 1.9, heal: 0.14 }],
    ],
    masteries: [['Tea with Three Sugars', 'Чай із трьома ложками', { heal_power: 0.14, mana_pct: 0.06 }], ['A Very Long Scarf', 'Дуже довгий шарф', { hp_pct: 0.1, res_all: 0.04 }]],
    crown: { fork: [['Long Thread', 'Довга нитка'], { 'row:heal': 0.06 }, ['Strong Thread', 'Міцна нитка'], { 'row:shield': 0.08 }],
      grow: [['Yards of Wool', 'Сажні вовни'], { heal_power: 0.12 }, 'party', 60, 10, ['The cat has been told. The cat has its own view.', 'Котові казали. У кота своя думка.']],
      ring: { 'row:heal': 0.03 }, cap: ['Not That Thread', 'Не ту нитку'], high: [['The Fourth Chair', 'Четвертий стілець'], ['They have kept it for you. You are in no hurry.', 'Його тримають для вас. Ви не поспішаєте.']],
      last: [['End of the Ball', 'Кінець клубка'], { 'row:heal': 0.05, 'hurt:taken': -0.08 }, ['You find another one in your pocket.', 'У кишені знаходиться ще один.']] } },
];

export const ANSWERS = [
  { id: 'just_as_i_thought', name: ['Just as I Thought', 'Так і думалося'], when: ['a blow wounds you', null], what: ['You strike back for 60% of your attack and recover 5% of your health.', 'Ви б\'єте у відповідь на 60% вашої атаки й відновлюєте 5% здоров\'я.'],
    line: ['A card was already in the air.', 'Карта вже була в повітрі.'], trig: ['hit'], level: 12, cd: 4, dtype: 'arcane', fx: { hit: 0.6, heal: 0.05 } },
  { id: 'the_card_for_that', name: ['A Card for That', 'На це є карта'], when: ['an announced blow comes', null], what: ['The blow is halved, the foe is left Cursed and you recover 6% of your mana.', 'Удар удвічі слабший, ворог лишається у стані «Прокляття», а ви відновлюєте 6% мани.'],
    line: ['It lands on the card. The card has seen this before.', 'Удар влучає в карту. Карта таке вже бачила.'], trig: ['heavy'], level: 18, cd: 6, dtype: 'shadow', fx: { brace: true, mana: 0.06, opens: 'cursed' } },
  { id: 'not_in_the_cards', name: ['Not in the Cards', 'Карти такого не кажуть'], when: ['a blow would kill you', null], what: ['Once a fight: you stay alive with 12% of your health, and a shield worth 22% goes up.', 'Раз на бій: ви лишаєтеся живі з 12% здоров\'я, і здіймається щит у 22%.'],
    line: ['Death is only a card. This one goes back into the deck.', 'Смерть — це лише карта. Оця йде назад у колоду.'], trig: ['death'], level: 24, cd: 999, dtype: 'arcane', fx: { save: 0.12, shield: 0.22 } },
];

export const COMPANION = {
  titles: ['Doomreader', 'Fatebinder'],
  a: [
    [['Crosses the Road First', 'Першою переходить дорогу'], ['+3% to your armor per rank while it fights beside you.', null], 3, 'minor', { h_def_pct: 0.03 }],
    [['Stares at the Corner', 'Дивиться в куток'], ['+4% attack per rank.', null], 3, 'minor', { atk_pct: 0.04 }],
    [['Knew Before the Thunder', 'Знає ще до грому'], ['+2% to your attack and spell power per rank while it fights beside you.', null], 3, 'minor', { h_atk_pct: 0.02 }],
    [['Sits Where It Hurts', 'Лягає, де болить'], ['Heals you 0.4% of your max HP every turn, per rank.', null], 2, 'minor', { heal: 0.004 }],
    [['Howls on the Fourth', 'Виє на четвертий раз'], ['Every 4th hit deals 60% more.', null], 1, 'notable', { every4: 0.6 }],
    [['Hides under the Bed', 'Ховається під ліжко'], ['Skill, every 5 turns: hides, comes back with dust on its nose and heals you for 10%.', 'Уміння, кожні 5 ходів: ховається, вертається з пилюкою на носі й зцілює вас на 10%.'], 1, 'skill', { sk_augur_a: 1 }],
    [['Seen Three Owners Off', 'Пережила трьох хазяїв'], ['Keystone: +25% to all its stats.', null], 1, 'key', { all_pct: 0.25 }],
  ],
  b: [
    [['Born on a Friday', 'Народилася в п\'ятницю'], ['+3% critical chance per rank.', null], 3, 'minor', { crit: 0.03 }],
    [['Knows the Other Deck', 'Знає другу колоду'], ['Ignores 4% of the foe\'s resistance per rank.', null], 2, 'minor', { pen: 0.04 }],
    [['Heads, Then Tails', 'Орел, а тоді решка'], ['+4% chance to strike twice, per rank.', null], 3, 'minor', { dbl: 0.04 }],
    [['Points with Its Nose', 'Показує носом'], ['+1% to your critical chance per rank while it fights beside you.', null], 3, 'minor', { h_crit: 0.01 }],
    [['Bets on Itself', 'Ставить на себе'], ['While you are under 35% HP it deals 30% more damage.', null], 1, 'notable', { rally: 0.3 }],
    [['Knocks Over the Table', 'Перекидає стіл'], ['Skill, every 5 turns: knocks the table over for 200% damage.', 'Уміння, кожні 5 ходів: перекидає стіл на 200% шкоди.'], 1, 'skill', { sk_augur_b: 1 }],
    [['Nine Lives, Some Left', 'Дев\'ять життів, трохи є'], ['Keystone: +25% to all its stats.', null], 1, 'key', { all_pct: 0.25 }],
  ],
};
export const COMPANION_SKILLS = { cols: 'id, every, kind, mult, n, pct, self_pct, name', rows: [['augur_a', 5, 'mend', null, null, 0.1, null, 'Hides under the Bed'], ['augur_b', 5, 'blow', 2.0, 1, null, null, 'Knocks Over the Table']] };
export const MERCENARY = { id: 'unlucky_cat', name: ['Unlucky Cat', 'Безталанний Кіт'], icon: '🐈‍⬛', role: 'fighter', dmg_type: 'physical', verb: 'crosses the path of', hp_share: 0.45, atk_share: 0.6, def_share: 0.4, heal_pct: 0, taunt: false, min_level: 13, base_cost: 2900, level_cost: 570,
  blurb: ['Everybody it has ever met has had bad luck. It would like to say that it was there first.', 'Кожному, кого він зустрічав, не щастило. Кіт просить зауважити, що він там був перший.'], sort: 12 };

export const TRAINER = { name: ['Madame Perhaps', 'Мадам Мабуть'], spot: ['Augur trainer', 'Наставник авгурів'], at: [-15, 3, 7], fac_at: [70, 24, 44], fac: ['A tent with a lamp in it. You were expected. The tea is cold, so you are late.', 'Намет, у ньому лампа. На вас чекали. Чай холодний, отже, ви спізнилися.'],
  quest: { kind: 'kill', target: 'thornrat', need: 4, title: ['A Bad Sign', 'Лиха ознака'], intro: ['Sit down, I knew that you would come. I say that to everybody, and everybody comes. I am Madame Perhaps. You want to know what will happen. So do I. The rats have eaten my best card, it was the Sun, and since Tuesday every fortune I tell has been cloudy. Find four of them. Do not worry about the card, I can draw another. But watch the rats: before each one jumps, tell yourself what it will do. If you are right, come back and I will give you a deck. If you are wrong, come back too. It is most of the trade.',
    'Сідайте, я знала, що ви прийдете. Я кажу це всім, і всі приходять. Я Мадам Мабуть. Ви хочете знати, що буде. Я теж. Щури з\'їли мою найкращу карту, Сонце, і від вівторка всі мої ворожіння хмарні. Знайдіть чотирьох. За карту не хвилюйтеся, я намалюю іншу. Але дивіться на щурів: перш ніж котрийсь стрибне, скажіть собі, що він зробить. Вгадали, приходьте, і я дам вам колоду. Не вгадали, теж приходьте. З цього здебільшого й складається ремесло.'] } };

export const WEAPON = { wtype: 'deck', prof: 'decks', starter: 'fifty_one_cards', hands: 2, reach: 4, crit: 0.03, speed: 1, scale: 'spirit', attrs: ['spirit', 'intellect'], req: ['int', 1], sort: 25, profSort: 35,
  shop: 'curios', craft: 'woodworking', station: 'arcane', recipeSort: 550, inputs: "jsonb_build_object('plank_' || r.tier, 3, 'essence_' || r.tier, 1)", tierName: ([en, uk]) => [`${en} Deck`, `${uk} колода`], name: ['Deck of Cards', 'Колода карт'], profName: ['Decks of cards', 'Колоди карт'],
  blurb: ['Two-handed: a deck of cards with sharp edges, thrown one at a time. It hits with your Spirit and half of your Intellect. +3% critical chance, reach 4.',
    'Дворучна: колода карт із гострими краями, які кидають по одній. Б\'є вашим Духом і половиною Інтелекту. +3% до шансу критичного удару, досяжність 4.'],
  profBlurb: ['Decks of cards, for the Augur.', 'Колоди карт, для Авгура.'],
  starterName: ['Fifty-One Cards', 'П\'ятдесят одна карта'], starterFlavor: ['You do not know which one is missing. The deck does.', 'Якої бракує, ви не знаєте. Колода знає.'],
  tiers: [['Tavern', 'Шинкова'], ['Travelling', 'Мандрівна'], ['Painted', 'Мальована'], ['Lacquered', 'Лакована'], ['Gilt-Edged', 'Золотообрізна'], ['Ivory', 'Кістяна'], ['Ebony', 'Ебенова'], ['Moon-Cut', 'Місячна'], ['Prophet\'s', 'Пророча'], ['Final', 'Остаточна']] };
export const SHOP_SORT = 7;
export const HEADGEAR = { id: 'veil', attrs: ['spirit', 'intellect'], req: ['int', 0.5], recipeSort: 75, tierName: ([en, uk]) => [`${en} Veil`, `${uk} вуаль`], tiers: [['Linen', 'Лляна'], ['Muslin', 'Муслінова'], ['Woollen', 'Вовняна'], ['Lace', 'Мереживна'], ['Beaded', 'Бісерна'], ['Velvet', 'Оксамитова'], ['Silken', 'Шовкова'], ['Smoke', 'Димна'], ['Seer\'s', 'Віща'], ['Unseen', 'Невидима']],
  flavor: ['They cannot see your face. It helps when you are guessing.', 'Обличчя під нею не видно. Коли вгадуєш, це помагає.'] };
export const NAMED = [
  [6, 'common', 'Uncle\'s Marked Deck', 'Дядькова крапана колода', 'He marked them so well that he could not read the marks.', 'Дядько крапив так добре, що сам не міг розібрати.', 'briar_hound'],
  [11, 'uncommon', 'Solitaire', 'Пасьянс', 'It has never come out. It will not come out today.', 'Ще ні разу не зійшовся. І сьогодні не зійдеться.', 'spore_bat_lanternglade'],
  [16, 'common', 'Seven Jokers', 'Сім джокерів', 'The rest of the deck does not find it funny.', 'Решті колоди не смішно.', 'mushroom_knight_mossring'],
  [21, 'uncommon', 'The Queen Is Looking Away', 'Дама дивиться вбік', 'In every deck she looks at you. In this one she knows something.', 'У кожній колоді вона дивиться на вас. У цій вона щось знає.', 'gibbet_crow_kingbarrow'],
  [26, 'common', 'Wet Cards', 'Мокрі карти', 'They stick together. That is loyalty.', 'Злипаються. Оце вірність.', 'marsh_leech_drownmist'],
  [31, 'rare', 'What Was Under the Cloth', 'Що було під скатертиною', 'You lifted the corner. You put it down again.', 'Ви підняли кутик. І опустили назад.', 'flagellant_greycloister'],
  [36, 'uncommon', 'A Marriage in Spring', 'Весілля навесні', 'It says so on every card. There are fifty-two weddings.', 'Так написано на кожній карті. Це п\'ятдесят два весілля.', 'humming_moth_geode_hollow'],
  [42, 'uncommon', 'The King Has a Knife', 'У короля ніж', 'He always had. People look at the crown.', 'Він там завжди був. Просто всі дивляться на корону.', 'legion_revenant_pale_barrows'],
  [48, 'rare', 'Thirteen, Thirteen, Thirteen', 'Тринадцять, тринадцять, тринадцять', 'All the other cards have left.', 'Решта карт пішла.', 'cliff_wyvern_sunkcrag'],
  [54, 'uncommon', 'Ashes of a Better Hand', 'Попіл кращої руки', 'Somebody threw it in the fire. It would have won.', 'Хтось кинув карти у вогонь. З ними б виграли.', 'sun_mummy_obsidsands'],
  [60, 'rare', 'The Card Nobody Drew', 'Карта, якої ніхто не витягнув', 'It has been at the bottom for four hundred years. It is not in a hurry.', 'Вона на дні вже чотириста років. І не поспішає.', 'glacier_hulk_thornrime'],
  [66, 'rare', 'The Rest Is Silence and Spades', 'Далі тиша й піки', 'You turn them over, one after another. You stop smiling at the third.', 'Ви перевертаєте одну за одною. На третій перестаєте усміхатися.', 'gorehorn_behemoth_gnarl_old_hunt'],
];

/** Effects that exist from this update on (src/lib/whenfx.ts has their words). */
export const NEW_EFFECTS = ['sure:start', 'sure:cap', 'sure:dmg', 'omen:dmg', 'omen:far', 'omen:count', 'omen:heal', 'omen:mana', 'omen:shield', 'omen:keep', 'omen:back', 'hand:size', 'hand:back', 'deck:dmg', 'row:dmg', 'row:same', 'row:mix', 'row:heal', 'row:shield', 'dice:dmg', 'dice:low', 'toss:odds', 'toss:dmg'];
