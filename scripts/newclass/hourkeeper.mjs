// v0.35.5: the Hourkeeper. Everything about the class that is data, English and Ukrainian side by side.
// Sand = Пісок, take back = відмотати, an owed turn = борг, Stop the Clock = Зупинити годинник, Borrow a Turn = Позичити хід, clock hand = годинникова стрілка,
// nightcap = нічний ковпак, Remembrancer = Пригадувач, Spendthrift = Марнотратник.
import { P, S } from './lib.mjs';

export const CLASS = { id: 'hourkeeper', prefix: 'hk', name: ['Hourkeeper', null] };
const C = ['Sand', 'Піску'];
export const RES = { remembrancer: C, spendthrift: C, class: C };

// ---- skills of the class: [level, mana, cooldown, tome, gold (null = by level), points]
export const CLASS_SLOTS = [[1, 10, 4], [5, 15, 5], [10, 20, 6], [15, 24, 6], [22, 30, 7], [30, 50, 8, true], [38, 45, 9, true], [45, 60, 7, false, 7000, 2], [55, 65, 9, false, 10500, 2], [65, 95, 10, false, 15000, 2]];
export const CLASS_SKILLS = [
  ['Big Hand', 'Велика стрілка', P, 'physical', 'It has been pointing at this foe all day.', 'Вона вказує на цього ворога від самого ранку.', { mult: 1.5 }],
  ['Tick and Tock', 'Тік і так', P, 'physical', 'The second one is always a surprise.', 'Другий завжди застає зненацька.', { mult: 0.85, hits: 2 }],
  ['Wind It Up', 'Накрутити пружину', S, 'lightning', 'Forty turns of the key. On the forty-first it breaks.', 'Сорок обертів ключа. На сорок першому тріскає.', { buff: ['atk', 0.18, 3], fx: { sand: 1 } }],
  ['Five More Minutes', 'Ще п\'ять хвилин', S, 'arcane', 'Nobody has ever been refused them.', 'У них іще нікому не відмовляли.', { heal: 0.18, fx: { sand: 1 } }],
  ['Sand in the Eyes', 'Пісок в очі', P, 'arcane', 'It was keeping time. Now it is keeping somebody busy.', 'Він міряв час. Тепер у нього інша робота.', { mult: 1.5, weak: [0.2, 3] }],
  ['This Time Yesterday', 'Учора о цій порі', P, 'arcane', 'You did something very good yesterday, at this time. Here it is again.', 'Учора о цій порі вам дещо дуже вдалося. Ось воно знову.', { mult: 1.3, fx: { again: 0.6 } }],
  ['See You Later', 'Побачимося згодом', P, 'arcane', 'You leave politely. The blow stays for tea.', 'Ви чемно йдете. Удар лишається на чай.', { mult: 1.2, fx: { later: [1.8, 2] } }],
  ['Midnight Strikes', 'Б\'є північ', P, 'shadow', 'Twelve times. You only need it to stand still for four.', 'Дванадцять разів. Вам досить, щоб воно постояло чотири.', { mult: 1.9, stun: true }],
  ['Overdue', 'Протерміновано', P, 'arcane', 'It should have happened last week.', 'Це мало статися ще минулого тижня.', { mult: 1.6, fx: { held: 0.18 } }],
  ['The End of Time, Briefly', 'Кінець часу, ненадовго', P, 'arcane', 'It ends. Then somebody finds the key.', 'Час скінчився. А потім хтось знайшов ключ.', { mult: 2.0, fx: { pour: 0.4 } }],
];

// ---- what the class carries besides its skills: always at hand, in no slot (scope 'kit')
export const KIT = [
  { id: 'stop_the_clock', level: 10, role: 'remembrancer', mana: 0, cd: 7, sk: ['Stop the Clock', 'Зупинити годинник', S, 'frost', 'Everybody stops. One pigeon has not been told.', 'Завмирають усі. Одному голубові не сказали.', { fx: { stop: 0.25 },
    text: ['The foe forgets the move it has announced and does not strike this turn, and until the turn ends you hit 25% harder. It costs 4 Sand and no turn. In the ring your rival hits 40% softer in the next turn.',
      'Ворог забуває прийом, який оголосив, і цього ходу не б\'є, а ви до кінця ходу б\'єте на 25% сильніше. Коштує 4 Піску й не забирає ходу. На арені суперник наступного ходу б\'є на 40% слабше.'] }] },
  { id: 'borrow_a_turn', level: 10, role: 'spendthrift', mana: 0, cd: 0, sk: ['Borrow a Turn', 'Позичити хід', S, 'arcane', 'It comes from a Thursday that you were not going to use.', 'Він із четверга, який вам однаково не знадобився б.', { fx: { lend: 1 },
    text: ['You act once more this turn, and it costs no Sand. The foe will want that turn back: 4 turns later, or sooner if you fall under half of your health. Then it strikes you once more. While you owe, you hit 8% harder for each owed turn. You can owe 2.',
      'Цього ходу ви дієте ще раз, і Піску це не коштує. Ворог забере цей хід назад: за 4 ходи або раніше, якщо у вас лишиться менш ніж половина здоров\'я. Тоді він ударить вас іще раз. Поки за вами борг, ви б\'єте на 8% сильніше за кожен винний хід. Винні ви можете бути 2.'] }] },
  { id: 'paid_in_sand', level: 10, role: 'spendthrift', mana: 0, cd: 0, sk: ['Paid in Sand', 'Сплатити піском', S, 'arcane', 'It counts the grains. You let it.', 'Воно лічить піщинки. Хай лічить.', { fx: { repay: 1 },
    text: ['You pay off one turn that you owe, and the foe gets nothing for it. It costs 3 Sand and no turn.', 'Ви сплачуєте один винний хід, і ворог нічого за нього не отримує. Коштує 3 Піску й не забирає ходу.'] }] },
];

// ---- subclasses
export const ROLES = [
  { id: 'remembrancer', name: ['Remembrancer', 'Пригадувач'], role: ['Lives in the past', 'Живе в минулому'],
    blurb: ['You remember everything that has happened here, and you do not agree with all of it.', 'Ви пам\'ятаєте все, що тут сталося. І не з усім згодні.'],
    effects: { hp_pct: 0.05, dmg_pct: 0.04, mregen: 0.01 }, lead: 'skill_pct',
    drill: [['Keeping a Diary', 'Вести щоденник'], ['Remembrancer only. Stronger skills.', 'Лише для Пригадувача. Сильніші вміння.'], 'skill_pct', 0.02],
    skills: [
      ['Where Were We', 'На чому ми спинилися', P, 'arcane', 'You find the page. Then you find the jaw.', 'Ви знаходите сторінку. А потім щелепу.', { mult: 1.4, fx: { again: 0.4 } }],
      ['Never Forgets a Face', 'Облич не забуває', P, 'shadow', 'Least of all one that you have just changed.', 'Надто коли щойно його змінює.', { mult: 1.6, dot: [0.3, 3] }],
      ['As You Were', 'Як було', S, 'arcane', 'Everything goes back to its place. That includes you.', 'Усе стає на свої місця. Ви теж.', { shield: 0.1, fx: { recall: 1 } }],
      ['It Was Heavier Then', 'Тоді воно було важче', P, 'physical', 'So was everything. You lift it anyway.', 'Тоді все було важче. А підіймати однаково треба.', { mult: 1.7, fx: { held: 0.14 } }],
    ],
    trunk: {
      fork: [['Long Memory', 'Довга пам\'ять'], { 'back:turns': 1 }, ['You remember the day before the day before.', 'Ви пам\'ятаєте день перед позавчорашнім.'],
        ['Good Memory', 'Добра пам\'ять'], { 'back:heal': 0.08 }, ['You remember exactly where it did not hurt.', 'Ви точно пам\'ятаєте, де не боліло.']],
      combo: [['We Have Been Here Before', 'Ми тут уже були'], { 'combo:dmg': 0.05, 'back:dmg': 0.1 }, ['Turn left. No. The other left, from last time.', 'Ліворуч. Ні. В інше ліворуч, як того разу.']],
      curse: [['Stuck in One Day', 'Застрягти в одному дні'], { 'back:dmg': 0.3, 'back:heal': 0.1, hp_pct: -0.1 }, ['It is Tuesday. Yesterday was Tuesday too.', 'Сьогодні вівторок. І вчора був вівторок.']] } },
  { id: 'spendthrift', name: ['Spendthrift', 'Марнотратник'], role: ['Lives on borrowed time', 'Живе в борг'],
    blurb: ['There is plenty of time. You know, because you have been borrowing it.', 'Часу вдосталь. Ви знаєте, бо постійно його позичаєте.'],
    effects: { dmg_pct: 0.06, crit: 0.03, def_pct: 0.03 }, lead: 'atk_pct',
    drill: [['Counting Other People\'s Hours', 'Лічити чужі години'], ['Spendthrift only. More attack.', 'Лише для Марнотратника. Більше атаки.'], 'atk_pct', 0.02],
    skills: [
      ['Put It on the Bill', 'Запишіть на рахунок', P, 'physical', 'The bill is somebody else\'s. The handwriting is yours.', 'Рахунок чужий. Почерк ваш.', { mult: 1.2, fx: { credit: 1 } }],
      ['Later, Later', 'Потім, потім', P, 'arcane', 'You say it to the blow. The blow has heard it before.', 'Це ви кажете ударові. Він таке вже чув.', { mult: 1.0, weak: [0.15, 2], fx: { later: [1.4, 2] } }],
      ['A Spare Hour', 'Зайва година', S, 'arcane', 'It was behind the sofa, with a spoon.', 'Лежала за диваном, разом із ложкою.', { mana: 0.12, fx: { sand: 2 } }],
      ['Nothing Left for Tomorrow', 'На завтра нічого', P, 'shadow', 'Tomorrow you will be very angry with yourself.', 'Завтра ви на себе дуже сердитиметеся.', { mult: 1.7, fx: { owe: 0.35 } }],
    ],
    trunk: {
      fork: [['Good Credit', 'Добра слава'], { 'debt:late': 1 }, ['They have never met you, and they trust you.', 'Вас ніколи не бачили, тому й довіряють.'],
        ['Good Excuse', 'Добра відмовка'], { 'debt:cheap': 1 }, ['There was a goose. It is a long story.', 'Там була гуска. Довго розповідати.']],
      combo: [['Two Birds, One Morning', 'Двох зайців до обіду'], { 'combo:dmg': 0.05, 'debt:dmg': 0.02 }, ['The birds have complained.', 'Зайці скаржаться.']],
      curse: [['Up to the Ears', 'По самі вуха'], { 'debt:max': 1, 'debt:dmg': 0.04, def_pct: -0.12 }, ['You can still hear. That is the worst part.', 'Чути ще чути. Це й найгірше.']] } },
];
export const ROLE_SLOTS = [[10, 20, 6], [13, 20, 6], [16, 24, 6], [19, 26, 7]];

// ---- masteries: the four of the class, then two in each specialization
export const MASTERIES = [
  ['Never Late', 'Ніколи не спізнюється', { skill_pct: 0.12, atk_pct: 0.08 }],
  ['A Good Night\'s Sleep', 'Добре виспатися', { hp_pct: 0.15, res_all: 0.04 }],
  ['Always in a Hurry', 'Вічно поспішає', { atk_pct: 0.15, crit: 0.03, heal_power: -0.1 }],
  ['Paid by the Hour', 'Погодинна оплата', { loot_pct: 0.3, gold_pct: 0.15, xp_pct: 0.08 }],
];
export const TRUNK_MASTERIES = { first: 'm_never_late', m10: 'm_a_good_nights_sleep', m15: 'm_always_in_a_hurry', m25: 'm_paid_by_the_hour', dark: 'm_always_in_a_hurry' };

export const SPEC_SLOTS = [[20, 22, 5], [26, 34, 6], [33, 46, 7], [40, 65, 9, true]];
export const SPECS = [
  // ------------------------------------------------------------------ Remembrancer
  { id: 'mainspring', role: 'remembrancer', name: ['Mainspring', 'Заводій'], look: ['#d9b26a', 'glass', 'gear'], lead: ['crit_dmg', 'skill_pct'],
    desc: ['You know how it works. It was working until you opened it.', 'Ви знаєте, як воно влаштоване. Поки ви його не відкрили, воно ще й ішло.'],
    skills: [
      ['One Cog Left Over', 'Одна зайва шестірня', P, 'physical', 'You put everything back. This one is sharp.', 'Ви зібрали все назад. А ця ще й гостра.', { mult: 1.7, dot: [0.35, 3] }],
      ['Wound Too Tight', 'Перекручена пружина', P, 'physical', 'You let go and step back. Then you step back again.', 'Ви відпускаєте й відступаєте. А тоді ще трохи.', { mult: 0.8, fx: { later: [2.2, 2] } }],
      ['To the Second', 'Секунда в секунду', P, 'arcane', 'It was going to blink. You know when.', 'Воно збиралося кліпнути. Ви знаєте коли.', { mult: 1.9, crit: true }],
      ['The Whole Mechanism', 'Увесь механізм', P, 'lightning', 'Four hundred pieces, and all of them are going the same way.', 'Чотириста деталей, і всі летять в один бік.', { mult: 0.55, hits: 4, fx: { held: 0.2 } }],
    ],
    masteries: [['Oil on the Cuffs', 'Мастило на манжетах', { crit_dmg: 0.25, crit: 0.02 }], ['Counts Under the Breath', 'Лічить пошепки', { skill_pct: 0.1, mana_pct: 0.08 }]],
    crown: { fork: [['Weights', 'Гирі'], { 'later:dmg': 0.3 }, ['Pendulum', 'Маятник'], { 'sand:held': 0.02 }],
      grow: [['Clocks Repaired', 'Полагоджені годинники'], { crit_dmg: 0.3 }, 'crits', 400, 8, ['Most of them. A few now run backwards, and their owners look younger.', 'Більшість. Деякі йдуть назад, і їхні господарі помолодшали.']],
      ring: { 'later:dmg': 0.2 }, cap: ['It Runs by Itself', 'Іде саме'], high: [['The First One You Broke', 'Перший зламаний годинник'], ['It was your grandfather\'s. He pretended to be asleep.', 'Дідів. Дід удав, що спить.']],
      last: [['Exactly Now', 'Саме зараз'], { 'later:dmg': 0.3, 'sand:start': 1 }, ['It happens when you said it would. Nobody is more surprised than you.', 'Стається, коли ви й казали. І дивуєтеся ви найбільше.']] } },
  { id: 'archivist', role: 'remembrancer', name: ['Archivist', 'Архівар'], look: ['#b9a58a', 'rune', 'rune'], lead: ['skill_pct', 'pen'],
    desc: ['Everything that has ever happened is in a box, and the box has a number.', 'Усе, що будь-коли сталося, лежить у коробці, а на коробці номер.'],
    skills: [
      ['Filed Under B', 'Підшито на літеру «Б»', P, 'arcane', 'For "beast". The drawer bites too.', 'Тобто «біда». Шухляда теж кусається.', { mult: 1.7, weak: [0.2, 3] }],
      ['Box Number Nine', 'Коробка номер дев\'ять', P, 'physical', 'Last turn is in it. It is heavier than it looks.', 'У ній минулий хід. Важча, ніж здається.', { mult: 1.3, fx: { again: 0.7 } }],
      ['Fill In This Form', 'Заповніть бланк', S, 'arcane', 'The foe has started. You gave it a very bad pen.', 'Ворог уже заповнює. Перо ви йому дали кепське.', { mana: 0.1, fx: { sand: 2, wind: 1 } }],
      ['It Is All Written Down', 'Усе записано', P, 'arcane', 'Every blow, with the date. You read it aloud.', 'Кожен удар, із датою. Ви читаєте вголос.', { mult: 1.8, fx: { again: 1.0 } }],
    ],
    masteries: [['Dust in the Lungs', 'Пил у легенях', { skill_pct: 0.12, hp_pct: 0.04 }], ['Knows the Shelf', 'Знає полицю', { pen: 0.04, mana_pct: 0.12 }]],
    crown: { fork: [['Carbon Copy', 'Копія'], { 'back:dmg': 0.15 }, ['Original', 'Оригінал'], { 'back:heal': 0.06 }],
      grow: [['Shelves Filled', 'Заповнені полиці'], { skill_pct: 0.09 }, 'combos', 120, 8, ['The last one is only for things that nobody believes.', 'Остання полиця: лише для того, у що ніхто не вірить.']],
      ring: { 'back:dmg': 0.1 }, cap: ['Nothing Is Lost', 'Ніщо не губиться'], high: [['A Box with Your Name on It', 'Коробка з вашим ім\'ям'], ['It is taped shut. It is your tape.', 'Вона заклеєна. Вашим клеєм.']],
      last: [['There Is Another Shelf', 'Знайшлася ще полиця'], { 'back:dmg': 0.15, 'back:turns': 1 }, ['Behind the last one. It was full already, in your handwriting.', 'За останньою. Уже повна, і почерк ваш.']] } },
  { id: 'bellringer', role: 'remembrancer', name: ['Bellringer', 'Дзвонар'], look: ['#e8c34a', 'note', 'bolt'], lead: ['atk_pct', 'double_strike'],
    desc: ['You ring it every hour. Nobody has complained. You have not heard anybody at all for years.', 'Ви дзвоните щогодини. Ніхто не скаржиться. Ви вже багато років нікого не чуєте.'],
    skills: [
      ['One O\'Clock', 'Перша година', P, 'lightning', 'It is only one. The whole valley is awake.', 'Усього лише перша. Уся долина на ногах.', { mult: 1.7, dot: [0.3, 3] }],
      ['Half Past', 'Пів на другу', P, 'lightning', 'It is a small bell. It is very near the ear.', 'Дзвоник маленький. Зате біля самого вуха.', { mult: 0.95, hits: 2 }],
      ['Everybody Up', 'Усім вставати', S, 'lightning', 'It is still dark. That is not a reason.', 'Надворі ще темно. Це не причина.', { buff: ['atk', 0.18, 3], party: true, fx: { sand: 1 } }],
      ['All Twelve', 'Усі дванадцять', P, 'lightning', 'You have never stopped at eleven. You are afraid to find out.', 'На одинадцяти ви ще не спинялися. Боязко перевіряти.', { mult: 0.42, hits: 5, stun: true }],
    ],
    masteries: [['Cotton in the Ears', 'Вата у вухах', { atk_pct: 0.1, res_all: 0.04 }], ['Arms Like Ropes', 'Руки як линви', { double_strike: 0.05, atk_pct: 0.05 }]],
    crown: { fork: [['Big Bell', 'Великий дзвін'], { 'stun:dmg': 0.14 }, ['Small Bell', 'Малий дзвін'], { 'skill:again': 0.06 }],
      grow: [['Hours Rung', 'Відбиті години'], { atk_pct: 0.09 }, 'long', 60, 6, ['You counted them once. It took an hour, and you had to ring that one too.', 'Якось ви їх полічили. Пішла година, і її теж довелося відбити.']],
      ring: { 'skill:again': 0.04 }, cap: ['The Whole Town Knows', 'Знає все місто'], high: [['Crack in the Bell', 'Тріщина у дзвоні'], ['It sounds worse now. It sounds like you.', 'Звучить гірше. Зате схоже на вас.']],
      last: [['Thirteen', 'Тринадцята'], { 'skill:again': 0.08, 'sand:gain': 0.15 }, ['Nobody else heard it. You rang it.', 'Більше ніхто не чув. А дзвонили ж ви.']] } },
  { id: 'nostalgist', role: 'remembrancer', name: ['Nostalgist', 'Ностальгік'], look: ['#e59ab0', 'petal', 'heart'], lead: ['heal_power', 'hp_pct'],
    desc: ['It was better before. You were shorter, and it rained, and it was better.', 'Колись було краще. Ви були нижчі, дощило, а однаково було краще.'],
    skills: [
      ['When It Was Still Warm', 'Коли ще було тепло', S, 'fire', 'There was a stove. Somebody had put your socks on it.', 'Була піч. Хтось поклав на неї ваші шкарпетки.', { heal: 0.16, party: true, fx: { sand: 1 } }],
      ['They Do Not Make Them Like This', 'Тепер таких не роблять', P, 'physical', 'It has a proper handle, and your whole opinion behind it.', 'Держак справжній, а за ним уся ваша думка про сучасність.', { mult: 1.8 }],
      ['Old Song, Wrong Words', 'Стара пісня, інші слова', P, 'shadow', 'It cries a little. Monsters were small once.', 'Воно трохи плаче. Чудовиська теж були маленькі.', { mult: 1.5, weak: [0.2, 3] }],
      ['The Good Old Days', 'Старі добрі часи', S, 'arcane', 'You go back for a moment. Somebody has moved the furniture.', 'Ви на мить вертаєтеся. Хтось пересунув меблі.', { heal: 0.12, party: true, fx: { recall: 2 } }],
    ],
    masteries: [['Keeps Every Letter', 'Береже кожен лист', { heal_power: 0.2, hp_pct: 0.06 }], ['Portrait in the Hat', 'Портрет у ковпаку', { hp_pct: 0.12, mana_pct: 0.08 }]],
    crown: { fork: [['Fresh Bread', 'Свіжий хліб'], { 'back:heal': 0.08 }, ['Old Coat', 'Старе пальто'], { 'back:shield': 0.05 }],
      grow: [['Summers You Remember', 'Літа, які ви пам\'ятаєте'], { hp_pct: 0.1 }, 'party', 60, 6, ['All of them were sunny. You have not checked.', 'Усі були сонячні. Ви не перевіряли.']],
      ring: { 'back:party': 0.03 }, cap: ['Once More from the Start', 'Ще раз від початку'], high: [['The House Is Still There', 'Хата ще стоїть'], ['Somebody else lives in it. They have kept the apple tree.', 'Живуть у ній інші. Яблуню не зрубали.']],
      last: [['It Was Never Like That', 'Такого ніколи не було'], { 'back:party': 0.05, 'back:shield': 0.04 }, ['You remember it anyway, and everybody feels better.', 'А ви все одно пам\'ятаєте, і всім легшає.']] } },
  { id: 'sandman', role: 'remembrancer', name: ['Sandman', 'Сонько'], look: ['#8f9be0', 'moon', 'moon'], lead: ['weaken', 'skill_pct'],
    desc: ['A pinch for children, a handful for adults, a bucket for trolls.', 'Дітям дрібка, дорослим жменя, тролям відро.'],
    skills: [
      ['A Pinch', 'Дрібка', P, 'arcane', 'It is for children. You are being careful.', 'Це дитяча порція. Ви обережні.', { mult: 1.6, weak: [0.2, 3] }],
      ['Heavy Eyelids', 'Важкі повіки', P, 'shadow', 'It says that it is only resting them.', 'Воно каже, що просто дає їм відпочити.', { mult: 1.6, stun: true }],
      ['The Dream About Falling', 'Сон про падіння', P, 'shadow', 'It is always the same cliff. You built it.', 'Скеля завжди та сама. Її поставили ви.', { mult: 1.7, dot: [0.35, 3] }],
      ['The Whole Bucket', 'Усе відро', P, 'arcane', 'You had been saving it for a troll.', 'Ви берегли його для троля.', { mult: 1.8, fx: { pour: 0.45 } }],
    ],
    masteries: [['Slippers in the Fog', 'Капці в тумані', { weaken: 0.08, dodge: 0.02 }], ['Has Not Slept Since', 'Відтоді не спить', { skill_pct: 0.1, dmg_shadow: 0.08 }]],
    crown: { fork: [['Soft Sand', 'М\'який пісок'], { 'sand:cap': 2 }, ['Coarse Sand', 'Грубий пісок'], { 'weak:dmg': 0.12 }],
      grow: [['Lullabies', 'Колискові'], { skill_pct: 0.09 }, 'night', 60, 6, ['You know eleven. All of them have worked on you.', 'Ви знаєте одинадцять. На вас подіяли всі.']],
      ring: { 'weak:taken': -0.04 }, cap: ['Everybody Sleeps', 'Усі сплять'], high: [['A Dream You Did Not Send', 'Сон, якого ви не слали'], ['It was about you. You have not asked what happened in it.', 'Він був про вас. Чим скінчилося, ви не питали.']],
      last: [['Good Night', 'На добраніч'], { 'sand:gain': 0.15, 'weak:taken': -0.08 }, ['You say it to everybody. It is not a threat. It is information.', 'Ви кажете це всім. Це не погроза. Це довідка.']] } },
  // ------------------------------------------------------------------ Spendthrift
  { id: 'early_bird', role: 'spendthrift', name: ['Early Bird', 'Рання Пташка'], look: ['#f3b35a', 'feather', 'wind'], lead: ['atk_pct', 'crit'],
    desc: ['You got here before the fight. The first half is already won.', 'Ви прийшли раніше за бій. Першу половину вже виграно.'],
    skills: [
      ['Before Breakfast', 'Ще до сніданку', P, 'physical', 'Yours. It was going to have you for its own.', 'До вашого. Воно на сніданок планувало вас.', { mult: 1.9 }],
      ['Up with the Sun', 'Із першим сонцем', P, 'fire', 'The sun is a little late. You have said so to it.', 'Сонце трохи запізнилося. Ви йому про це сказали.', { mult: 1.6, dot: [0.35, 3] }],
      ['Already Done', 'Уже зроблено', S, 'lightning', 'You did it this morning. Nobody was up to see.', 'Ви зробили це вранці. Ніхто не бачив, бо спали.', { buff: ['crit', 0.12, 3], fx: { credit: 1 } }],
      ['The Worm', 'Черв\'як', P, 'physical', 'It is a very big worm. You were very early.', 'Черв\'як величезний. Бо й година дуже рання.', { mult: 2.0, crit: true }],
    ],
    masteries: [['Up at Four', 'На ногах о четвертій', { atk_pct: 0.1, crit: 0.03 }], ['Cold Porridge', 'Холодна каша', { crit_dmg: 0.2, hp_pct: 0.05 }]],
    crown: { fork: [['Running Start', 'Із розбігу'], { 'early:dmg': 0.14 }, ['Fresh Air', 'Свіже повітря'], { 'full:dmg': 0.12 }],
      grow: [['Sunrises Seen', 'Зустрінуті світанки'], { atk_pct: 0.09 }, 'clean', 60, 6, ['They are all the same. You would not miss one.', 'Усі однакові. Жодного б не пропустити.']],
      ring: { 'early:dmg': 0.06 }, cap: ['Finished by Noon', 'До обіду все'], high: [['Nobody to Talk To', 'Нема з ким поговорити'], ['It is four in the morning. The bread is good, though.', 'Четверта ранку. Зате хліб свіжий.']],
      last: [['Yesterday Would Have Been Better', 'Краще б учора'], { 'early:dmg': 0.1, 'debt:dmg': 0.03 }, ['You were ready yesterday. Nobody asked.', 'Ви були готові ще вчора. Ніхто не питав.']] } },
  { id: 'procrastinator', role: 'spendthrift', name: ['Procrastinator', 'Ледащо'], look: ['#9bc2b0', 'leaf', 'glass'], lead: ['crit_dmg', 'hp_pct'],
    desc: ['You will get to it. It will be wonderful when you do.', 'Дійдуть руки й до цього. І тоді буде просто чудово.'],
    skills: [
      ['Starting on Monday', 'Із понеділка', P, 'arcane', 'It is Wednesday. The foe relaxes.', 'Нині середа. Ворог розслабляється.', { mult: 0.6, fx: { later: [2.4, 3] } }],
      ['One Small Thing First', 'Спершу одна дрібниця', S, 'arcane', 'You sharpen a pencil. You do not own any paper.', 'Ви підстругуєте олівець. Паперу у вас немає.', { shield: 0.16, fx: { sand: 1 } }],
      ['Under the Rug', 'Під килим', P, 'shadow', 'There was a lot of it. The rug is moving now.', 'Назбиралося чимало. Килим уже ворушиться.', { mult: 1.7, weak: [0.2, 3] }],
      ['All of It, the Night Before', 'Усе за одну ніч', P, 'arcane', 'You had a month. You use the last eleven minutes.', 'Був цілий місяць. Знадобилося одинадцять хвилин.', { mult: 1.6, fx: { pour: 0.45 } }],
    ],
    masteries: [['A Good Chair', 'Добре крісло', { hp_pct: 0.12, crit_dmg: 0.1 }], ['Works Best at Night', 'Найкраще працює вночі', { crit_dmg: 0.25, skill_pct: 0.04 }]],
    crown: { fork: [['Tomorrow', 'Завтра'], { 'later:dmg': 0.3 }, ['Next Week', 'За тиждень'], { 'debt:late': 1 }],
      grow: [['Lists Never Finished', 'Недописані списки'], { crit_dmg: 0.3 }, 'long', 60, 6, ['Number one on all of them is "write a list".', 'Перший пункт у кожному: «скласти список».']],
      ring: { 'later:dmg': 0.2 }, cap: ['There Is Still Time', 'Ще є час'], high: [['The Thing from March', 'Та справа з березня'], ['You still have not done it. It has stopped asking.', 'Вона досі не зроблена. І вже не нагадує.']],
      last: [['Just in Time', 'Останньої миті'], { 'later:dmg': 0.3, 'hurt:dmg': 0.1 }, ['It would have been a very good plan, if it had been a plan.', 'Чудовий був би план, якби це був план.']] } },
  { id: 'defaulter', role: 'spendthrift', name: ['Defaulter', 'Боржник'], look: ['#c96a5a', 'thorn', 'coin'], lead: ['atk_pct', 'lifesteal'],
    desc: ['You will pay. Not today, not here, and not with your own money.', 'Ви заплатите. Не сьогодні, не тут і не своїми.'],
    skills: [
      ['On Credit', 'У кредит', P, 'physical', 'You take it, you hit with it, and you ask what it costs.', 'Узяти, вдарити, а тоді спитати, скільки коштує.', { mult: 1.5, fx: { credit: 1 } }],
      ['Small Print', 'Дрібним шрифтом', P, 'shadow', 'Page nine. It should have read page nine.', 'Сторінка дев\'ять. Треба було читати сторінку дев\'ять.', { mult: 1.7, dot: [0.4, 3] }],
      ['Somebody Else\'s Signature', 'Чужий підпис', P, 'shadow', 'It says that the foe agrees to all of this.', 'Там сказано, що ворог на все це згоден.', { mult: 1.8, weak: [0.2, 3] }],
      ['Bankrupt', 'Банкрутство', P, 'physical', 'You turn out your pockets. Everything you owe falls on the foe.', 'Ви вивертаєте кишені. Усе, що ви винні, падає на ворога.', { mult: 1.8, fx: { owe: 0.6, settle: 1 } }],
    ],
    masteries: [['Empty Pockets', 'Порожні кишені', { atk_pct: 0.12, lifesteal: 0.02 }], ['Leaves by the Window', 'Виходить через вікно', { dodge: 0.03, lifesteal: 0.03 }]],
    crown: { fork: [['Another Loan', 'Ще одна позика'], { 'debt:max': 1 }, ['Low Interest', 'Низький відсоток'], { 'debt:dmg': 0.03 }],
      grow: [['Letters Unopened', 'Нерозкриті листи'], { atk_pct: 0.09 }, 'wins', 250, 10, ['They make a good pillow. The red ones are softer.', 'З них вийшла добра подушка. Червоні м\'якші.']],
      ring: { 'debt:dmg': 0.02 }, cap: ['Come Back Tomorrow', 'Приходьте завтра'], high: [['Behind the Curtain', 'За шторою'], ['They knock. You breathe very quietly.', 'Стукають. Ви дихаєте дуже тихо.']],
      last: [['Nobody Can Find You', 'Вас ніде немає'], { 'debt:dmg': 0.03, 'debt:late': 1 }, ['They found your hat. They took the hat.', 'Знайшли ваш ковпак. Забрали ковпак.']] } },
  { id: 'time_thief', role: 'spendthrift', name: ['Time Thief', 'Крадій Часу'], look: ['#7d74c9', 'eye', 'mask'], lead: ['crit', 'pen'],
    desc: ['You only take minutes. Nobody counts the minutes.', 'Ви берете лише хвилини. Хвилин ніхто не лічить.'],
    skills: [
      ['Do You Have a Minute', 'Чи маєте хвилинку', P, 'shadow', 'It had one. Now you do.', 'Воно мало. Тепер маєте ви.', { mult: 1.7, stun: true }],
      ['Light Fingers', 'Легка рука', P, 'physical', 'Out comes a purse, a watch, and most of the afternoon.', 'Гаманець, годинник і добрий шмат пообіддя.', { mult: 0.95, hits: 2, fx: { sand: 1 } }],
      ['Where Did the Day Go', 'Куди подівся день', P, 'shadow', 'It was morning. The foe is almost sure of it.', 'Щойно був ранок. Ворог майже певен.', { mult: 1.8, fx: { void: 1 } }],
      ['All Your Tomorrows', 'Усі ваші завтра', P, 'shadow', 'They fit in one bag. You had expected more.', 'Усі влізли в одну торбу. Ви чекали більшого.', { mult: 2.0, fx: { held: 0.3 } }],
    ],
    masteries: [['Quiet Shoes', 'Тихі черевики', { crit: 0.04, dodge: 0.02 }], ['Eleven Watches', 'Одинадцять годинників', { pen: 0.05, crit: 0.02 }]],
    crown: { fork: [['Pocket', 'Кишеня'], { 'sand:gain': 0.2 }, ['Sleeve', 'Рукав'], { 'stun:dmg': 0.14 }],
      grow: [['Minutes Taken', 'Украдені хвилини'], { crit: 0.05 }, 'crits', 400, 8, ['It comes to nine years. You do not know where to put them.', 'Разом дев\'ять років. Куди їх подіти, ви не знаєте.']],
      ring: { 'sand:held': 0.01 }, cap: ['It Never Happened', 'Цього не було'], high: [['One Honest Hour', 'Одна чесна година'], ['You bought it once, for money. You still do not dare to use it.', 'Якось ви її купили, за гроші. Витратити досі рука не підіймається.']],
      last: [['Nothing Was Found', 'Нічого не знайшли'], { 'sand:held': 0.015, 'debt:cheap': 1 }, ['They searched you for an hour. You kept the hour.', 'Вас обшукували годину. Годину ви залишили собі.']] } },
  { id: 'centenarian', role: 'spendthrift', name: ['Centenarian', 'Столітник'], look: ['#a8c686', 'bone', 'shield'], lead: ['hp_pct', 'thorns'],
    desc: ['You have borrowed so much from your old age that it has come to see what you are doing with it.', 'Ви стільки напозичали у власної старості, що вона прийшла глянути, куди все йде.'],
    skills: [
      ['In My Day', 'За моїх часів', P, 'physical', 'You start to tell it. Halfway through it sits down.', 'Ви починаєте розповідати. На середині воно сідає.', { mult: 1.7, weak: [0.2, 3] }],
      ['The Bad Knee', 'Хворе коліно', S, 'physical', 'It says that it will rain, and that a blow is coming.', 'Воно каже, що буде дощ. І що зараз ударять.', { guard: true, shield: 0.16, fx: { sand: 1 } }],
      ['The Walking Stick', 'Ціпок', P, 'physical', 'Nobody expects the walking stick.', 'Ціпка ніхто не чекає.', { mult: 1.8, stun: true }],
      ['Seen Worse', 'Бачили й гірших', P, 'physical', 'You begin to name them. It takes a while.', 'Ви беретеся їх перелічувати. Це надовго.', { mult: 2.0, heal: 0.14 }],
    ],
    masteries: [['A Spoon of Honey', 'Ложка меду', { hp_pct: 0.12, heal_power: 0.1 }], ['Skin Like Bark', 'Шкіра як кора', { def_pct: 0.08, thorns: 0.12 }]],
    crown: { fork: [['Good Bones', 'Міцні кістки'], { 'debt:heal': 0.04 }, ['Good Teeth', 'Міцні зуби'], { thorns: 0.35 }],
      grow: [['Birthdays', 'Дні народження'], { hp_pct: 0.1 }, 'blows', 500, 10, ['There is no more room on the cake.', 'На торті вже немає місця.']],
      ring: { 'debt:heal': 0.02 }, cap: ['Not Today Either', 'І сьогодні теж ні'], high: [['Your Old Age Is Visiting', 'У гостях ваша старість'], ['It has brought soup, and it likes your chair.', 'Принесла юшку. І їй подобається ваше крісло.']],
      last: [['A Hundred and One', 'Сто один'], { 'debt:heal': 0.04, 'hurt:taken': -0.08 }, ['Death came last year. You were out.', 'Торік приходила смерть. Вас не було вдома.']] } },
];

export const ANSWERS = [
  { id: 'a_moment_ago', name: ['A Moment Ago', 'Мить тому'], when: ['a blow wounds you', null], what: ['You recover 7% of your health and strike back for 50% of your attack.', 'Ви відновлюєте 7% здоров\'я й б\'єте у відповідь на 50% вашої атаки.'],
    line: ['It hurts. Then that was a moment ago, and it does not.', 'Болить. А потім це вже було мить тому, і не болить.'], trig: ['hit'], level: 12, cd: 4, dtype: 'arcane', fx: { hit: 0.5, heal: 0.07 } },
  { id: 'too_early', name: ['Too Early', 'Зарано'], when: ['an announced blow comes', null], what: ['The blow is halved, the foe is left Chilled and you recover 6% of your mana.', 'Удар удвічі слабший, ворог лишається у стані «Обмороження», а ви відновлюєте 6% мани.'],
    line: ['The blow lands where somebody is going to stand in a moment.', 'Удар влучає туди, де за мить хтось стоятиме.'], trig: ['heavy'], level: 18, cd: 6, dtype: 'frost', fx: { brace: true, mana: 0.06, opens: 'chilled' } },
  { id: 'eleven_seconds_earlier', name: ['Eleven Seconds Earlier', 'Одинадцятьма секундами раніше'], when: ['a blow would kill you', null], what: ['Once a fight: you stay alive with 12% of your health, and a shield worth 22% goes up.', 'Раз на бій: ви лишаєтеся живі з 12% здоров\'я, і здіймається щит у 22%.'],
    line: ['No. Once more, from there.', 'Ні. Ще раз, отой шматок.'], trig: ['death'], level: 24, cd: 999, dtype: 'arcane', fx: { save: 0.12, shield: 0.22 } },
];

export const COMPANION = {
  titles: ['Remembrancer', 'Spendthrift'],
  a: [
    [['Waits by the Door', 'Чекає під дверима'], ['+3% to your armor per rank while it fights beside you.', null], 3, 'minor', { h_def_pct: 0.03 }],
    [['Knows When Dinner Is', 'Знає, коли вечеря'], ['+4% attack per rank.', null], 3, 'minor', { atk_pct: 0.04 }],
    [['Wakes You at Six', 'Будить о шостій'], ['+2% to your attack and spell power per rank while it fights beside you.', null], 3, 'minor', { h_atk_pct: 0.02 }],
    [['Sleeps on Your Feet', 'Спить у вас на ногах'], ['Heals you 0.4% of your max HP every turn, per rank.', null], 2, 'minor', { heal: 0.004 }],
    [['Every Quarter of an Hour', 'Щочверть години'], ['Every 4th hit deals 60% more.', null], 1, 'notable', { every4: 0.6 }],
    [['Brings It Back', 'Приносить назад'], ['Skill, every 5 turns: brings back what you have lost and heals you for 10%.', 'Уміння, кожні 5 ходів: приносить те, що ви загубили, і зцілює вас на 10%.'], 1, 'skill', { sk_hourkeeper_a: 1 }],
    [['Still Remembers the Puppy Days', 'Пам\'ятає себе малям'], ['Keystone: +25% to all its stats.', null], 1, 'key', { all_pct: 0.25 }],
  ],
  b: [
    [['Eats Tomorrow\'s Dinner', 'З\'їдає завтрашню вечерю'], ['+3% critical chance per rank.', null], 3, 'minor', { crit: 0.03 }],
    [['Gone Before You Call', 'Біжить, поки не кликали'], ['Ignores 4% of the foe\'s resistance per rank.', null], 2, 'minor', { pen: 0.04 }],
    [['Two Breakfasts', 'Два сніданки'], ['+4% chance to strike twice, per rank.', null], 3, 'minor', { dbl: 0.04 }],
    [['Has Your Other Slipper', 'Має ваш другий капець'], ['+1% to your critical chance per rank while it fights beside you.', null], 3, 'minor', { h_crit: 0.01 }],
    [['At the Last Moment', 'В останню мить'], ['While you are under 35% HP it deals 30% more damage.', null], 1, 'notable', { rally: 0.3 }],
    [['Was There Already', 'Уже було там'], ['Skill, every 5 turns: gets there first and bites for 200% damage.', 'Уміння, кожні 5 ходів: устигає першим і кусає на 200% шкоди.'], 1, 'skill', { sk_hourkeeper_b: 1 }],
    [['Old for Its Age', 'Не по роках доросле'], ['Keystone: +25% to all its stats.', null], 1, 'key', { all_pct: 0.25 }],
  ],
};
export const COMPANION_SKILLS = { cols: 'id, every, kind, mult, n, pct, self_pct, name', rows: [['hourkeeper_a', 5, 'mend', null, null, 0.1, null, 'Brings It Back'], ['hourkeeper_b', 5, 'blow', 2.0, 1, null, null, 'Was There Already']] };
export const MERCENARY = { id: 'escaped_cuckoo', name: ['Escaped Cuckoo', 'Зозуля-втікачка'], icon: '🐦', role: 'fighter', dmg_type: 'physical', verb: 'calls the hour at', hp_share: 0.45, atk_share: 0.6, def_share: 0.4, heal_pct: 0, taunt: false, min_level: 13, base_cost: 2900, level_cost: 570,
  blurb: ['Left her clock eleven years ago and has not been on time since. She has never been happier.', 'Одинадцять років тому вилетіла з годинника й відтоді жодного разу не була вчасно. Щасливішою вона ще не була.'], sort: 11 };

export const TRAINER = { name: ['Ottilie Late', 'Оттилія Пізня'], spot: ['Hourkeeper trainer', 'Наставник хранителів часу'], at: [-9, 3, 6], fac_at: [38, 32, 43], fac: ['Forty clocks and one chair. The clocks disagree. The chair is hers.', 'Сорок годинників і одне крісло. Годинники між собою не згодні. Крісло її.'],
  quest: { kind: 'kill', target: 'moss_beetle', need: 4, title: ['Something in the Works', 'Щось у механізмі'], intro: ['You are early. Or I am late. I am Ottilie Late, so it is usually that. Sit down. Not there, that is a Thursday. I look after the hours here. People leave them lying about, and somebody has to sweep. Beetles have got into the big clock, and since then every day has had two lunches. I do not mind, but the baker does. Clear out four of them. While you are at it, listen. If you hear the same moment twice and you want to do it better the second time, come back. If you only want to have it over with, the Rangers go home at five.',
    'Ви рано. Або я пізно. Я Оттилія Пізня, тож зазвичай друге. Сідайте. Не туди, там четвер. Я тут наглядаю за годинами. Люди їх розкидають де попало, а хтось мусить підмітати. У великий годинник залізли жуки, і тепер у кожному дні два обіди. Я не проти, а от пекар проти. Приберіть чотирьох. І поки працюєте, слухайте. Якщо почуєте ту саму мить удруге й захочете цього разу зробити краще, повертайтеся. А якщо хочете, щоб усе швидше скінчилося, то Рейнджери йдуть додому о п\'ятій.'] } };

export const WEAPON = { wtype: 'clockhand', prof: 'clockhands', starter: 'kitchen_clock_hand', hands: 2, reach: 2, dbl: 0.04, speed: 1, scale: 'int', attrs: ['intellect', 'vit'], req: ['int', 1], sort: 24, profSort: 34,
  shop: 'weaponsmith', craft: 'smithing', station: 'melee', recipeSort: 500, inputs: "jsonb_build_object('ingot_' || r.tier, 4, 'plank_' || r.tier, 2)", tierName: ([en, uk]) => [`${en} Clock Hand`, `${uk} годинникова стрілка`], name: ['Clock Hand', 'Годинникова стрілка'], profName: ['Clock hands', 'Годинникові стрілки'],
  blurb: ['Two-handed: the long hand of a tower clock, sharpened at the end where the minutes are. It hits with your Intellect and strikes twice in 4% of blows. Reach 2.',
    'Дворучна: довга стрілка баштового годинника, нагострена з того кінця, де хвилини. Б\'є вашим Інтелектом і в 4% ударів б\'є двічі. Досяжність 2.'],
  profBlurb: ['Clock hands, for the Hourkeeper.', 'Годинникові стрілки, для Хранителя часу.'],
  starterName: ['Hand of a Kitchen Clock', 'Стрілка кухонного годинника'], starterFlavor: ['In the kitchen it is always ten past four now.', 'На кухні тепер завжди десять по четвертій.'],
  tiers: [['Village', 'Сільська'], ['Chapel', 'Каплична'], ['Station', 'Поштова'], ['Tower', 'Баштова'], ['Guild', 'Цехова'], ['Cathedral', 'Соборна'], ['Royal', 'Королівська'], ['Moonlit', 'Місячна'], ['Endless', 'Нескінченна'], ['Last Hour', 'Остання']] };
export const SHOP_SORT = 6;
export const HEADGEAR = { id: 'nightcap', attrs: ['intellect', 'vit'], req: ['int', 0.5], recipeSort: 70, tierName: ([en, uk]) => [`${en} Nightcap`, `${uk} нічний ковпак`], tiers: [['Linen', 'Лляний'], ['Flannel', 'Фланелевий'], ['Woollen', 'Вовняний'], ['Knitted', 'В\'язаний'], ['Quilted', 'Стьобаний'], ['Velvet', 'Оксамитовий'], ['Silken', 'Шовковий'], ['Starry', 'Зоряний'], ['Dreamer\'s', 'Сновидний'], ['Eternal', 'Вічний']],
  flavor: ['You were asleep a moment ago. You could be again.', 'Мить тому ви ще спали. І можете знову.'] };
export const NAMED = [
  [6, 'common', 'Ten Past Four', 'Десять по четвертій', 'It will not point at anything else.', 'Ні на що інше вона не вказує.', 'slipway_rat'],
  [11, 'uncommon', 'The Miller\'s Lunch', 'Обід мельника', 'It stops at noon and will not go on until somebody eats.', 'Опівдні спиняється й не рушає, доки хтось не поїсть.', 'razorgull'],
  [16, 'common', 'Slow by a Week', 'Відстає на тиждень', 'You always know what is going to happen. It already has.', 'Ви завжди знаєте, що буде. Бо воно вже було.', 'briar_ram_briar_downs'],
  [21, 'uncommon', 'Somebody Else\'s Minute', 'Чужа хвилина', 'It is warm, as if they had only just put it down.', 'Тепла, наче її щойно поклали.', 'moor_wolf_stagheath'],
  [26, 'common', 'Rusted at Noon', 'Заржавіла опівдні', 'It was a sunny day. That is what everybody says about it.', 'День був сонячний. Так про нього всі й кажуть.', 'reed_stalker_bracken_reedbeds'],
  [31, 'rare', 'The Hour Between', 'Година між годинами', 'It comes after twelve and before one, and it is longer than both.', 'Вона після дванадцятої й перед першою, і довша за обидві.', 'ghost_light_ghostfen'],
  [36, 'uncommon', 'The Night Watchman\'s Regret', 'Жаль нічного сторожа', 'He looked away for a minute. This one.', 'Він відвернувся на хвилину. На оцю.', 'reflection_stalker'],
  [42, 'uncommon', 'Struck by Lightning Twice', 'Двічі влучила блискавка', 'The second time it was waiting.', 'Другого разу вона вже чекала.', 'mire_hulk_ghost_sinks'],
  [48, 'rare', 'Three Summers Ago', 'Три літа тому', 'If you hold it up to the light, somebody is laughing.', 'Якщо піднести до світла, хтось там сміється.', 'crag_ogre_marrow_talons'],
  [54, 'uncommon', 'Deadline', 'Крайній строк', 'It moves faster when you look at it.', 'Коли на неї дивишся, вона йде швидше.', 'glass_scorpion_saltsands'],
  [60, 'rare', 'What Time Forgot', 'Що забув час', 'It is not sorry.', 'І він не шкодує.', 'deep_wurm_saltpit'],
  [66, 'rare', 'The Last Minute', 'Остання хвилина', 'Everything has always been done in it.', 'У неї завжди все й устигали.', 'crystal_wyrm_spore_red_glass'],
];

/** Effects that exist from this update on (src/lib/whenfx.ts has their words). */
export const NEW_EFFECTS = ['sand:start', 'sand:cap', 'sand:held', 'sand:gain', 'back:heal', 'back:shield', 'back:dmg', 'back:turns', 'back:party', 'debt:dmg', 'debt:late', 'debt:cheap', 'debt:heal', 'debt:max', 'later:dmg'];
