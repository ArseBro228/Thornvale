// v0.35.2: the Oathsworn. Everything about the class that is data, English and Ukrainian side by side.
// oath = клятва, to swear = скласти клятву, to break = порушити, Weight = Вага, seal = печатка, Shame = Ганьба, vowblade = меч клятви,
// Vowkeeper = Словодержець, Forsworn = Зречений.
import { P, S } from './lib.mjs';

export const CLASS = { id: 'oathsworn', prefix: 'os', name: ['Oathsworn', null] };
const W = ['Weight', 'Ваги'];
export const RES = { vowkeeper: W, forsworn: W, class: W };

// ---- skills of the class: [level, mana, cooldown, tome, gold (null = by level), points]
export const CLASS_SLOTS = [[1, 10, 4], [5, 15, 5], [10, 20, 6], [15, 26, 6], [22, 30, 7], [30, 50, 8, true], [38, 45, 9, true], [45, 60, 7, false, 7000, 2], [55, 65, 9, false, 10500, 2], [65, 95, 10, false, 15000, 2]];
export const CLASS_SKILLS = [
  ['First Word', 'Перше слово', P, 'physical', 'You say it with the flat of the blade. It is understood.', 'Ви кажете його пласким боком клинка. Вас розуміють.', { mult: 1.5, fx: { weigh: 1 } }],
  ['No Means No', 'Ні означає ні', P, 'physical', 'You said it politely the first time.', 'Першого разу ви сказали це ввічливо.', { mult: 1.3, weak: [0.2, 2] }],
  ['Your Bit of Ground', 'Ваш клаптик землі', S, 'physical', 'The ground is the same everywhere. This bit is yours.', 'Земля всюди однакова. Цей клаптик ваш.', { shield: 0.18, fx: { weigh: 1 } }],
  ['Heavy Words', 'Важкі слова', P, 'physical', 'They fall slowly. They do land.', 'Падають вони повільно. Але падають.', { mult: 1.4, fx: { heavy: 0.14 } }],
  ['Look Me in the Eye', 'Дивіться мені в очі', P, 'arcane', 'It is hard to look away from somebody who means it.', 'Важко відвести погляд від того, хто каже всерйоз.', { mult: 1.5, fx: { forbid: [0.8, 3] } }],
  ['Bell Without a Tongue', 'Дзвін без язика', P, 'physical', 'Nobody hears it. Everybody turns around.', 'Його ніхто не чує. Усі обертаються.', { mult: 2.2, stun: true }],
  ['Clear Conscience', 'Чисте сумління', S, 'arcane', 'You sleep well. It shows.', 'Ви добре спите. Це помітно.', { heal: 0.24, fx: { cleanse: 1, weigh: 1 } }],
  ['Said Three Times', 'Сказано тричі', P, 'physical', 'The third time is for you.', 'Третій раз це вже для вас.', { mult: 0.95, hits: 3, fx: { weigh: 1 } }],
  ['Here and No Further', 'Досі й не далі', P, 'physical', 'There is no line. They stop at it.', 'Лінії немає. Вони спиняються на ній.', { mult: 2.2, weak: [0.25, 3], shield: 0.15 }],
  ['The Last Promise', 'Остання обіцянка', P, 'physical', 'You kept it for the end. You keep everything.', 'Ви берегли її на кінець. Ви все бережете.', { mult: 2.5, fx: { heavy: 0.22 } }],
];

// ---- what the class carries besides its skills: always at hand, in no slot (scope 'kit')
export const KIT = [
  { id: 'my_word', level: 10, role: 'vowkeeper', mana: 0, cd: 7, sk: ['By My Word', 'Слово честі', S, 'arcane', 'You say it once more, slower.', 'Ви кажете це ще раз, повільніше.', { fx: { sworn: 2 },
    text: ['For this turn and the next every Weight counts double, and nothing you do or suffer breaks your oath. It takes 5 Weight, keeps all of it, and costs no mana and no turn.', 'Цього й наступного ходу кожна одиниця Ваги важить удвічі, і ніщо не порушить вашої клятви. Потрібно 5 Ваги, уся вона лишається з вами. Мана й хід не витрачаються.'] }] },
  { id: 'break_it', level: 10, role: 'forsworn', mana: 0, cd: 2, sk: ['Break It', 'Порушити клятву', P, 'shadow', 'You knew you would. You only waited for the right moment.', 'Ви знали, що так буде. Чекали лише слушної миті.', { mult: 0.35, fx: { breaks: 0.35, snap: 1 },
    text: ['Breaks your own oath on purpose and throws all its Weight at the foe: 35% shadow damage for each Weight, and a tenth more for every seal after the first. It takes 3 Weight at least. No pain, no Shame: you can swear the next oath at once.', 'Навмисно порушує вашу клятву й кидає всю її Вагу на ворога: 35% шкоди темрявою за кожну одиницю Ваги й ще на десяту частину більше за кожну печатку після першої. Потрібно щонайменше 3 Ваги. Ні болю, ні Ганьби: наступну клятву можна скласти одразу.'] }] },
];

// ---- the oaths. breaks: back (falls back), guard (defends), item (anything from the belt), heal, shield (raises one), repeat (the same thing twice in a
// row), alt (two skills in a row), under (health falls below that share), by (the foe still stands after so many turns).
// [id, English, Ukrainian, words en, words uk, rule en, rule uk, breaks, seals, level, specialization]
const eats = ['Broken if you', 'Порушиться, якщо'];
export const OATHS = [
  ['not_one_step', 'Not One Step Back', 'Ні кроку назад', 'I will not take one step back.', 'Я не зроблю ні кроку назад.', `${eats[0]} fall back.`, `${eats[1]} ви відступите.`, { back: 1 }, 1, 1],
  ['open_hands', 'Open Hands', 'Розкриті долоні', 'I will not cover my face.', 'Я не затулю обличчя.', `${eats[0]} Defend, with a skill or without.`, `${eats[1]} ви захищатиметеся, з умінням чи без.`, { guard: 1 }, 1, 1],
  ['dry_lips', 'Dry Lips', 'Сухі губи', 'Not a drop until it is over.', 'Ні краплі, доки це не скінчиться.', `${eats[0]} use anything from your belt.`, `${eats[1]} ви візьмете будь-що з пояса.`, { item: 1 }, 1, 5],
  ['no_mending', 'No Mending', 'Без латок', 'What is torn stays torn.', 'Що порвано, те порвано.', `${eats[0]} heal with a skill or a medicine.`, `${eats[1]} ви зцілитеся вмінням чи ліками.`, { heal: 1 }, 2, 8],
  ['before_the_candle', 'Before the Candle', 'Поки горить свічка', 'It will be over before this candle is.', 'Усе скінчиться раніше, ніж ця свічка.', 'Broken if the foe still stands after 8 turns.', 'Порушиться, якщо за 8 ходів ворог ще стоятиме.', { by: 8 }, 2, 12],
  ['never_twice', 'Never Twice', 'Ніколи двічі', 'I will not do the same thing twice.', 'Я не зроблю того самого двічі.', `${eats[0]} do the same thing twice in a row. Two attacks count too.`, `${eats[1]} ви двічі поспіль зробите те саме. Дві атаки теж рахуються.`, { repeat: 1 }, 3, 16],
  ['always_forward', 'Always Forward', 'Тільки вперед', 'The only way is that way.', 'Шлях лише один, отуди.', `${eats[0]} fall back, Defend, wait or use anything from your belt.`, `${eats[1]} ви відступите, захиститеся, зачекаєте чи візьмете щось із пояса.`, { back: 1, guard: 1, item: 1, wait: 1 }, 2, 22],
  ['head_high', 'Head High', 'З піднятою головою', 'You will not see me kneel.', 'На колінах ви мене не побачите.', `${eats[0]}r health falls below 50%.`, `${eats[1]} ваше здоров'я впаде нижче 50%.`, { under: 0.5 }, 3, 28],
  ['nothing_between', 'Nothing Between Us', 'Нічого між нами', 'There will be nothing between us.', 'Між нами не буде нічого.', `${eats[0]} Defend, raise a shield or fall back.`, `${eats[1]} ви захиститеся, здіймете щит чи відступите.`, { guard: 1, shield: 1, back: 1 }, 3, 36],
  // the great ones: four seals, each behind the keystone of one crown
  ['the_verdict', 'The Verdict', 'Вирок', 'I have heard enough. Six turns.', 'Досить слухати. Шість ходів.', 'Broken if the foe still stands after 6 turns.', 'Порушиться, якщо за 6 ходів ворог ще стоятиме.', { by: 6 }, 4, 35, 'judge'],
  ['bread_and_water', 'Bread and Water', 'Хліб і вода', 'Bread, water and the road.', 'Хліб, вода й дорога.', `${eats[0]} use anything from your belt, raise a shield or Defend.`, `${eats[1]} ви візьмете щось із пояса, здіймете щит чи захиститеся.`, { item: 1, shield: 1, guard: 1 }, 4, 35, 'pilgrim'],
  ['silence', 'Silence', 'Мовчання', 'I will not use two words where one will do.', 'Де вистачить одного слова, я не скажу двох.', `${eats[0]} use two skills in a row. Strike between them, or wait.`, `${eats[1]} ви застосуєте два вміння поспіль. Ударте між ними або зачекайте.`, { alt: 1 }, 4, 35, 'silentiary'],
  ['let_it_bleed', 'Let It Bleed', 'Нехай кровить', 'I will carry it as it is.', 'Я понесу це таким, як воно є.', `${eats[0]} heal, raise a shield or Defend.`, `${eats[1]} ви зцілитеся, здіймете щит чи захиститеся.`, { heal: 1, shield: 1, guard: 1 }, 4, 35, 'martyr'],
  ['not_past_me', 'Not Past Me', 'Не повз мене', 'Nobody goes past me.', 'Повз мене не пройде ніхто.', `${eats[0]} fall back, or if your health falls below 40%.`, `${eats[1]} ви відступите або ваше здоров'я впаде нижче 40%.`, { back: 1, under: 0.4 }, 4, 35, 'gatewarden'],
  ['the_whole_truth', 'The Whole Truth', 'Уся правда', 'The truth, the whole truth and so on.', 'Правда, уся правда й так далі.', `${eats[0]} do the same thing twice in a row, or use anything from your belt.`, `${eats[1]} ви двічі поспіль зробите те саме або візьмете щось із пояса.`, { repeat: 1, item: 1 }, 4, 35, 'perjurer'],
  ['until_the_wind', 'Until the Wind Turns', 'Доки вітер не змінився', 'I am with you until the wind turns.', 'Я з вами, доки вітер не змінився.', `${eats[0]} use anything from your belt, or if the foe still stands after 6 turns.`, `${eats[1]} ви візьмете щось із пояса або за 6 ходів ворог ще стоятиме.`, { item: 1, by: 6 }, 4, 35, 'turncoat'],
  ['no_rest', 'No Rest', 'Без спочинку', 'I will rest when it is done.', 'Спочину, коли все скінчиться.', `${eats[0]} heal, Defend or use anything from your belt.`, `${eats[1]} ви зцілитеся, захиститеся чи візьмете щось із пояса.`, { heal: 1, guard: 1, item: 1 }, 4, 35, 'avenger'],
  ['never_again', 'Never Again', 'Більше ніколи', 'Never again.', 'Більше ніколи.', `${eats[0]} fall back, Defend or raise a shield.`, `${eats[1]} ви відступите, захиститеся чи здіймете щит.`, { back: 1, guard: 1, shield: 1 }, 4, 35, 'renegade'],
  ['no_quarter', 'No Quarter', 'Без пощади', 'No quarter. I will not ask for it, either.', 'Пощади не буде. І просити її не збираюся.', `${eats[0]} heal, raise a shield or fall back.`, `${eats[1]} ви зцілитеся, здіймете щит чи відступите.`, { heal: 1, shield: 1, back: 1 }, 4, 35, 'blackguard'],
];

// ---- subclasses
export const ROLES = [
  { id: 'vowkeeper', name: ['Vowkeeper', 'Словодержець'], role: ['Kept oaths', 'Дотримані клятви'],
    blurb: ['What you say, you do. The longer you keep an oath, the heavier you hit and the less you feel. Pick the promise you can keep, and then keep it.',
      'Сказано, отже зроблено. Що довше ви тримаєте клятву, то важче б\'єте й то менше відчуваєте. Оберіть обіцянку, яку зможете дотримати, і дотримайте.'],
    effects: { hp_pct: 0.08, def_pct: 0.08, dmg_pct: 0.04 }, lead: 'def_pct',
    drill: [['Standing Practice', 'Вправа на стояння'], ['Vowkeeper only. More armor.', 'Лише для Словодержця. Більше броні.'], 'def_pct', 0.02],
    skills: [
      ['Long Patience', 'Довге терпіння', S, 'arcane', 'You can wait. There is a chair, and you are not using it.', 'Ви вмієте чекати. Є стілець, але ви на нього не сідаєте.', { buff: ['ward', 0.1, 3], fx: { weigh: 3 } }],
      ['Held to It', 'Слово тримає', P, 'physical', 'It is not the sword they lean away from.', 'Відхиляються вони не від меча.', { mult: 1.5, fx: { heavy: 0.1 } }],
      ['Unmoved', 'Нерушно', S, 'physical', 'They push. It is good exercise for them.', 'Вони штовхають. Їм це на користь.', { shield: 0.16, heal: 0.08 }],
      ['A Reminder', 'Нагадування', P, 'physical', 'You do not raise your voice. You raise the other thing.', 'Голосу ви не підвищуєте. Ви підносите дещо інше.', { mult: 1.8, fx: { mark: [0.12, 3] } }],
    ],
    trunk: {
      fork: [['Two Candles', 'Дві свічки'], { 'oath:two': 1 }, ['One for each promise.', 'По одній на кожну обіцянку.'],
        ['An Old Promise', 'Давня обіцянка'], { 'oath:start': 3 }, ['You made it before breakfast.', 'Ви дали її ще до сніданку.']],
      combo: [['As Agreed', 'Як домовлено'], { 'combo:shield': 0.03, 'oath:pow': 0.05 }, ['It is in writing. It is in several places.', 'Це записано. У кількох місцях.']],
      curse: [['Rope Around the Neck', 'Мотузка на шиї'], { 'oath:pow': 0.25, hp_pct: -0.12 }, ['It was your idea. It keeps you honest.', 'Це була ваша думка. Дуже дисциплінує.']] } },
  { id: 'forsworn', name: ['Forsworn', 'Зречений'], role: ['Broken oaths', 'Порушені клятви'],
    blurb: ['An oath is a loaded thing. You swear it, you let it grow heavy, and then you break it over somebody. There is always another one to swear.',
      'Клятва заряджена. Ви складаєте її, чекаєте, доки вона обважніє, і ламаєте об когось. Скласти наступну можна завжди.'],
    effects: { dmg_pct: 0.1, crit: 0.03, tenacity: 0.05 }, lead: 'atk_pct',
    drill: [['Lying to a Mirror', 'Брехати дзеркалу'], ['Forsworn only. More damage.', 'Лише для Зреченого. Більше шкоди.'], 'atk_pct', 0.02],
    skills: [
      ['Fingers Crossed', 'Схрещені пальці', S, 'shadow', 'Behind your back. It counts.', 'За спиною. Це рахується.', { buff: ['crit', 0.1, 3], fx: { swears: 2 } }],
      ['Under the Table', 'Попід столом', P, 'physical', 'You were still shaking hands.', 'Ви ще тиснули одне одному руки.', { mult: 1.6, weak: [0.15, 2] }],
      ['Technically', 'Формально', P, 'shadow', 'You never said which door.', 'Ви не казали, які саме двері.', { mult: 1.3, fx: { breaks: 0.4 } }],
      ['Nobody Is Perfect', 'Усі ми люди', S, 'shadow', 'You forgive yourself. It takes a moment.', 'Ви собі пробачаєте. Це забирає мить.', { heal: 0.16, fx: { absolve: 1 } }],
    ],
    trunk: {
      fork: [['Loose Ends', 'Вільні кінці'], { 'oath:keep': 2 }, ['You never finish anything. It is very useful.', 'Ви нічого не доводите до кінця. Це дуже зручно.'],
        ['Slam the Door', 'Грюкнути дверима'], { 'oath:break': 0.2 }, ['They heard it in the kitchen.', 'Чули навіть на кухні.']],
      combo: [['Two Stories at Once', 'Дві історії водночас'], { 'combo:mana': 0.03, 'oath:break': 0.08 }, ['Both are good. Only one has you in it.', 'Обидві добрі. Ви є лише в одній.']],
      curse: [['Nobody Believes You', 'Вам ніхто не вірить'], { 'oath:break': 0.35, res_all: -0.10 }, ['This once it was true.', 'Цього разу то була правда.']] } },
];
export const ROLE_SLOTS = [[10, 20, 6], [13, 20, 6], [16, 24, 6], [19, 26, 7]];

// ---- masteries: the four of the class, then two in each specialization
export const MASTERIES = [
  ['Clear Voice', 'Ясний голос', { atk_pct: 0.12, skill_pct: 0.1 }],
  ['Straight Back', 'Рівна спина', { hp_pct: 0.15, def_pct: 0.06 }],
  ['Nothing to Lose', 'Втрачати нічого', { crit: 0.06, crit_dmg: 0.3, hp_pct: -0.06 }],
  ['Credit at the Inn', 'Борг у корчмі', { loot_pct: 0.3, gold_pct: 0.15, xp_pct: 0.08 }],
];
export const TRUNK_MASTERIES = { first: 'm_clear_voice', m10: 'm_straight_back', m15: 'm_nothing_to_lose', m25: 'm_credit_at_the_inn', dark: 'm_nothing_to_lose' };

export const SPEC_SLOTS = [[20, 22, 5], [26, 34, 6], [33, 46, 7], [40, 65, 9, true]];
export const SPECS = [
  // ------------------------------------------------------------------ Vowkeeper
  { id: 'judge', role: 'vowkeeper', name: ['Judge', 'Суддя'], look: ['#d9c07a', 'rune', 'rune'], lead: ['atk_pct', 'crit'],
    desc: ['You swear for both of you. The foe was not asked, and it costs the foe more.', 'Ви складаєте клятву за обох. Ворога не питали, а коштує вона йому дорожче.'],
    skills: [
      ['Order in the Room', 'Тиша в залі', P, 'arcane', 'You have not even lifted the hammer.', 'Ви ще й молотка не підняли.', { mult: 1.4, fx: { forbid: [1.2, 3] } }],
      ['Exhibit One', 'Речовий доказ', P, 'physical', 'It still has its teeth in.', 'У ньому ще стирчать зуби.', { mult: 1.8, fx: { mark: [0.15, 3] } }],
      ['Overruled', 'Відхилено', P, 'arcane', 'Whatever it was about to say.', 'Хай що воно там збиралося сказати.', { mult: 1.8, weak: [0.2, 2], fx: { seal: 2 } }],
      ['The Sentence', 'Остаточне рішення', P, 'physical', 'It is short. Most of them are.', 'Воно коротке. Вони майже всі короткі.', { mult: 2.2, exec: 0.35, emult: 3.4, fx: { heavy: 0.12 } }],
    ],
    masteries: [['Dry Voice', 'Сухий голос', { atk_pct: 0.1, crit: 0.04 }], ['Both Sides Heard', 'Вислухано обох', { skill_pct: 0.12, pen: 0.04 }]],
    crown: { fork: [['Strict', 'Суворо'], { 'forbid:pow': 0.4 }, ['Fair', 'По совісті'], { 'hi:dmg': 0.12 }],
      grow: [['Closed Cases', 'Закриті справи'], { atk_pct: 0.09 }, 'wins', 200, 8, ['You remember the numbers. You try not to remember the names.', 'Номери ви пам\'ятаєте. Імена намагаєтеся забути.']],
      ring: { 'forbid:pow': 0.25 }, cap: ['The Verdict', 'Вирок'], high: [['The Door Was Locked', 'Двері були замкнені'], ['So how did it get in? Nobody has an answer.', 'То як воно ввійшло? Відповіді ні в кого немає.']],
      last: [['No Appeal', 'Без права оскарження'], { 'oath:pow': 0.1, 'lo:dmg': 0.12 }, ['There was a higher court once. You are what is left of it.', 'Колись був і вищий суд. Ви те, що від нього лишилося.']] } },
  { id: 'pilgrim', role: 'vowkeeper', name: ['Pilgrim', 'Прочанин'], look: ['#8fc58a', 'leaf', 'heart'], lead: ['hp_pct', 'heal_power'],
    desc: ['It is a long road, and you are walking all of it. Bring somebody. Bring bread.', 'Дорога довга, і ви пройдете її всю. Візьміть когось. Візьміть хліба.'],
    skills: [
      ['Good Boots', 'Добрі чоботи', S, 'physical', 'You have had them for nine years. Nine years, four soles.', 'Вони у вас дев\'ять років. Дев\'ять років, четверо підошов.', { heal: 0.1, buff: ['atk', 0.15, 3], fx: { weigh: 1 } }],
      ['Walking Stick', 'Дорожній ціпок', P, 'physical', 'It is also for dogs.', 'Від собак теж помічний.', { mult: 1.7, drain: 0.3 }],
      ['Shared Loaf', 'Хліб навпіл', S, 'arcane', 'You break it badly. They get the big half.', 'Ділите ви невдало. Їм дістається більша половина.', { heal: 0.2, mana: 0.05, party: true }],
      ['The Road Goes On', 'Дорога триває', P, 'arcane', 'You do not stop for this. You barely slow down.', 'Ви через це не спиняєтеся. Ледве збавляєте крок.', { mult: 2.3, heal: 0.16, fx: { heavy: 0.12 } }],
    ],
    masteries: [['Blisters Long Gone', 'Мозолі давно зійшли', { hp_pct: 0.12, regen: 0.01 }], ['Nothing in the Bag', 'Порожня торба', { heal_power: 0.2, def_pct: 0.06 }]],
    crown: { fork: [['The Long Way', 'Довгою дорогою'], { 'oath:mend': 0.012 }, ['The Short Way', 'Навпростець'], { 'long:dmg': 0.14 }],
      grow: [['Stamps in the Book', 'Відбитки в книжечці'], { hp_pct: 0.10 }, 'long', 60, 6, ['One for each holy place. Two are from inns.', 'По одному за кожне святе місце. Два з корчем.']],
      ring: { 'oath:mend': 0.006 }, cap: ['Bread and Water', 'Хліб і вода'], high: [['Somebody Left the Door Open', 'Хтось лишив двері відчиненими'], ['There was soup.', 'Там була юшка.']],
      last: [['You Are Already There', 'Ви вже прийшли'], { 'save:once': 0.25 }, ['You only noticed when you sat down.', 'Помітили аж тоді, коли сіли.']] } },
  { id: 'silentiary', role: 'vowkeeper', name: ['Silentiary', 'Мовчальник'], look: ['#a8b9d6', 'feather', 'moon'], lead: ['skill_pct', 'res_all'],
    desc: ['You gave up talking. Everything you did not say is still in there, and it wants out.', 'Ви відмовилися від розмов. Усе несказане досі всередині й проситься назовні.'],
    skills: [
      ['Finger to the Lips', 'Палець до губ', P, 'arcane', 'It works on birds, too.', 'На птахів теж діє.', { mult: 1.4, stun: true }],
      ['Unsaid', 'Недомовлене', S, 'arcane', 'They are still waiting for the end of the sentence.', 'Там досі чекають на кінець речення.', { buff: ['atk', 0.2, 3], fx: { weigh: 2 } }],
      ['Empty Chapel', 'Порожня каплиця', P, 'arcane', 'You can hear the dust.', 'Чути, як сідає порох.', { mult: 2.0, weak: [0.2, 3] }],
      ['Eleven Years', 'Одинадцять років', P, 'arcane', 'One word. You had been saving it.', 'Одне слово. Ви його берегли.', { mult: 2.6, fx: { heavy: 0.26 } }],
    ],
    masteries: [['Felt Soles', 'Повстяні підошви', { skill_pct: 0.14, dodge: 0.03 }], ['Written Down Instead', 'Натомість записано', { mana_pct: 0.2, res_all: 0.05 }]],
    crown: { fork: [['Nothing to Add', 'Додати нічого'], { 'oath:pow': 0.15 }, ['A Nod', 'Кивок'], { 'skill:free': 0.10 }],
      grow: [['Years Without a Word', 'Роки без слова'], { skill_pct: 0.09 }, 'clean', 60, 6, ['The first was the hardest. Then people stopped asking.', 'Перший був найважчий. Потім люди перестали питати.']],
      ring: { 'single:dmg': 0.10 }, cap: ['Silence', 'Мовчання'], high: [['You Hear Everything', 'Ви чуєте все'], ['People talk when nobody answers.', 'Люди балакають, коли їм не відповідають.']],
      last: [['The Second Word', 'Друге слово'], { 'skill:again': 0.08 }, ['There was one more. You did not mention it.', 'Було ще одне. Ви про нього не згадували.']] } },
  { id: 'martyr', role: 'vowkeeper', name: ['Martyr', null], look: ['#d86a5a', 'drop', 'drop'], lead: ['thorns', 'hp_pct'],
    desc: ['Somebody has to be hit. You keep raising your hand.', 'Когось мусять ударити. Ви щоразу підносите руку.'],
    skills: [
      ['Over Here', 'Сюди', S, 'physical', 'You tap your chest twice.', 'Ви двічі плескаєте себе по грудях.', { buff: ['ward', 0.15, 3], fx: { counter: 0.6, weigh: 1 } }],
      ['Old Wound', 'Стара рана', P, 'physical', 'It hurts. That is how you know where it is.', 'Болить. Так ви й знаєте, де вона.', { mult: 2.2, fx: { hp_cost: 0.06, weigh: 1 } }],
      ['Red Thread', 'Червона нитка', P, 'physical', 'You pull. It is tied to both of you.', 'Ви тягнете. Вона прив\'язана до обох.', { mult: 1.7, drain: 0.5, weak: [0.15, 2] }],
      ['All of It', 'Усе без решти', P, 'fire', 'You were not going to need it afterwards.', 'Потім воно вам і не знадобилося б.', { mult: 3.0, fx: { hp_cost: 0.12, heavy: 0.2 } }],
    ],
    masteries: [['Scar Tissue', 'Рубець на рубці', { hp_pct: 0.14, thorns: 0.15 }], ['It Only Hurts Twice', 'Болить лише двічі', { lifesteal: 0.03, hp_pct: 0.06 }]],
    crown: { fork: [['Slowly', 'Поволі'], { 'hurt:taken': -0.14 }, ['All at Once', 'Одразу'], { 'hurt:dmg': 0.18 }],
      grow: [['Candles', 'Свічки'], { hp_pct: 0.10 }, 'close', 40, 8, ['Somebody lights them for you. You have asked who.', 'Хтось запалює їх за вас. Ви питали хто.']],
      ring: { 'oath:calm': 0.004 }, cap: ['Let It Bleed', 'Нехай кровить'], high: [['They Kept the Shirt', 'Сорочку зберегли'], ['You would have liked it back.', 'Ви б хотіли її назад.']],
      last: [['Not Today, Either', 'І не сьогодні'], { 'low:shield': 0.25, 'oath:mend': 0.006 }, ['You had already said goodbye. Twice.', 'Ви вже попрощалися. Двічі.']] } },
  { id: 'gatewarden', role: 'vowkeeper', name: ['Gatewarden', 'Брамник'], look: ['#8ea2b8', 'scale', 'shield'], lead: ['def_pct', 'hp_pct'],
    desc: ['There is a gate behind you. Nobody has ever seen it, because nobody has ever got past you.', 'За вами є брама. Її ніхто не бачив, бо повз вас ще ніхто не пройшов.'],
    skills: [
      ['Closed', 'Зачинено', S, 'physical', 'There is a sign. You are the sign.', 'Є табличка. Табличка це ви.', { guard: true, shield: 0.2, fx: { weigh: 1 } }],
      ['Door in the Face', 'Дверима по носі', P, 'physical', 'You closed it quickly. That was the whole trick.', 'Ви швидко зачинили. У цьому вся хитрість.', { mult: 1.8, stun: true }],
      ['Who Goes There', 'Хто йде', P, 'physical', 'You know who. You like to ask.', 'Ви знаєте хто. Вам подобається питати.', { mult: 1.5, shield: 0.14, fx: { mark: [0.1, 3] } }],
      ['Not Tonight', 'Не сьогодні', P, 'physical', 'You have said it to kings.', 'Ви казали це й королям.', { mult: 2.3, shield: 0.25, fx: { heavy: 0.14 } }],
    ],
    masteries: [['Keys on a Ring', 'В\'язка ключів', { def_pct: 0.12, hp_pct: 0.08 }], ['Slow to Open', 'Відчиняється неохоче', { res_all: 0.06, tenacity: 0.1 }]],
    crown: { fork: [['Oak', 'Дуб'], { 'oath:calm': 0.006 }, ['Iron', 'Залізо'], { thorns: 0.35 }],
      grow: [['Dents in the Gate', 'Вм\'ятини на брамі'], { def_pct: 0.14 }, 'blows', 500, 10, ['Each at a different height. One of them is very low, and it bothers you.', 'Кожна на іншій висоті. Одна зовсім низько, і вона не дає вам спокою.']],
      ring: { 'shield:dmg': 0.09 }, cap: ['Not Past Me', 'Не повз мене'], high: [['It Was Never Locked', 'Вона й не була замкнена'], ['Nobody tried the handle.', 'Ручку ніхто не смикав.']],
      last: [['The Other Side of the Door', 'По той бік дверей'], { 'turn:shield': 0.02 }, ['You have never looked. It is not your side.', 'Ви туди не заглядали. То не ваш бік.']] } },
  // ------------------------------------------------------------------ Forsworn
  { id: 'perjurer', role: 'forsworn', name: ['Perjurer', 'Лжесвідок'], look: ['#b48ad6', 'eye', 'mask'], lead: ['crit', 'skill_pct'],
    desc: ['It is all true until the last sentence. That one is for the foe.', 'Усе це правда аж до останнього речення. Воно для ворога.'],
    skills: [
      ['Hand on the Book', 'Рука на книзі', S, 'arcane', 'It is a cookbook. Nobody looked.', 'Це куховарська книга. Ніхто не глянув.', { buff: ['crit', 0.12, 3], fx: { swears: 3 } }],
      ['Home All Night', 'Увесь вечір удома', P, 'shadow', 'Your neighbour will confirm it. Your neighbour is also you.', 'Сусід підтвердить. Сусід це теж ви.', { mult: 1.9, fx: { mark: [0.12, 3] } }],
      ['Cross-Examination', 'Перехресний допит', P, 'arcane', 'You ask the same thing four times and write down the difference.', 'Ви питаєте те саме чотири рази й записуєте різницю.', { mult: 0.6, hits: 4 }],
      ['Every Word of It', 'До останнього слова', P, 'shadow', 'You even cried a little.', 'Ви навіть трохи поплакали.', { mult: 2.0, crit: true, fx: { breaks: 0.45 } }],
    ],
    masteries: [['Straight Face', 'Кам\'яне обличчя', { crit: 0.05, skill_pct: 0.08 }], ['Good Memory for Lies', 'Пам\'ять на брехню', { crit_dmg: 0.25, skill_pct: 0.06 }]],
    crown: { fork: [['A Small Lie', 'Дрібна брехня'], { 'oath:keep': 1 }, ['A Big Lie', 'Велика брехня'], { 'oath:break': 0.18 }],
      grow: [['Names You Have Used', 'Імена, якими ви звалися'], { crit: 0.05 }, 'crits', 400, 8, ['One of them still gets letters.', 'На одне з них досі приходять листи.']],
      ring: { 'crit:mana': 0.03 }, cap: ['The Whole Truth', 'Уся правда'], high: [['They Believed You', 'Вам повірили'], ['You had not planned any further than that.', 'Далі цього ви не загадували.']],
      last: [['Witness for Both Sides', 'Свідок обох сторін'], { 'oath:keep': 1, 'oath:break': 0.08 }, ['Two chairs, one coat. You had to be quick.', 'Два стільці, один плащ. Довелося поспішати.']] } },
  { id: 'turncoat', role: 'forsworn', name: ['Turncoat', 'Перекинчик'], look: ['#d9a15f', 'feather', 'wind'], lead: ['dodge', 'atk_pct'],
    desc: ['You have fought for everybody. They were all very grateful, up to a point.', 'Ви билися за всіх. Усі були дуже вдячні, до певної миті.'],
    skills: [
      ['Coat Inside Out', 'Кожух навиворіт', S, 'shadow', 'Red outside, green inside. You do not ask who wears green.', 'Зверху червоний, зсередини зелений. Хто носить зелене, ви не питаєте.', { shield: 0.18, buff: ['ward', 0.12, 3], fx: { absolve: 1 } }],
      ['Nothing Personal', 'Нічого особистого', P, 'physical', 'It never is. That is what they mind.', 'Воно завжди так. Це їх і ображає.', { mult: 1.9, weak: [0.15, 3] }],
      ['Between Two Chairs', 'Між двох стільців', P, 'physical', 'You are comfortable there.', 'Вам там зручно.', { mult: 0.9, hits: 2, fx: { swears: 2 } }],
      ['From the Inside', 'Зсередини', P, 'shadow', 'They had such a good gate.', 'У них була така добра брама.', { mult: 1.9, fx: { breaks: 0.45, pierce: 1 } }],
    ],
    masteries: [['Packed Bag by the Door', 'Торба біля дверей', { dodge: 0.05, atk_pct: 0.06 }], ['Two Flags', 'Два прапори', { atk_pct: 0.1, crit: 0.03 }]],
    crown: { fork: [['Smile', 'Усмішка'], { 'evade:dmg': 0.25 }, ['Shrug', 'Знизати плечима'], { 'oath:cover': 0.012 }],
      grow: [['Old Uniforms', 'Старі мундири'], { dodge: 0.05 }, 'clean', 60, 6, ['They all still fit.', 'Усі досі впору.']],
      ring: { 'oath:cover': 0.008 }, cap: ['Until the Wind Turns', 'Доки вітер не змінився'], high: [['Both Armies Cheered', 'Раділи обидва війська'], ['For different reasons.', 'Кожне через своє.']],
      last: [['The Third Side', 'Третя сторона'], { 'oath:cover': 0.010, 'early:dmg': 0.12 }, ['You started it. It has two members and a song.', 'Її заснували ви. Там двоє людей і пісня.']] } },
  { id: 'avenger', role: 'forsworn', name: ['Avenger', 'Месник'], look: ['#e0533f', 'flame', 'flame'], lead: ['atk_pct', 'lifesteal'],
    desc: ['You swore not to do this. That was before the farm.', 'Ви клялися цього не робити. То було ще до хутора.'],
    skills: [
      ['The List', 'Список', P, 'physical', 'It is short. It was longer.', 'Він короткий. Був довший.', { mult: 1.8, fx: { mark: [0.15, 3] } }],
      ['You Remember Me', 'Ви мене пам\'ятаєте', P, 'physical', 'It does not. It will.', 'Воно не пам\'ятає. Запам\'ятає.', { mult: 1.7, drain: 0.4 }],
      ['The Ninth Winter', 'Дев\'ята зима', P, 'frost', 'You counted them at the same window.', 'Ви лічили їх біля того самого вікна.', { mult: 2.1, dot: [0.35, 3] }],
      ['For All of Them', 'За них усіх', P, 'fire', 'You say the names. It takes a while. The foe waits.', 'Ви називаєте імена. Це довго. Ворог чекає.', { mult: 1.7, exec: 0.4, emult: 3.0, fx: { breaks: 0.42 } }],
    ],
    masteries: [['Kept the Boots', 'Чоботи збережено', { atk_pct: 0.1, lifesteal: 0.02 }], ['Does Not Sleep Much', 'Мало спить', { crit_dmg: 0.2, atk_pct: 0.06 }]],
    crown: { fork: [['Cold', 'Холодно'], { 'hi:dmg': 0.12 }, ['Hot', 'Гаряче'], { 'hurt:dmg': 0.18 }],
      grow: [['Crossed-Out Names', 'Викреслені імена'], { atk_pct: 0.09 }, 'wins', 250, 10, ['You use a ruler.', 'Ви користуєтеся лінійкою.']],
      ring: { 'lo:dmg': 0.10 }, cap: ['No Rest', 'Без спочинку'], high: [['The Dog Knew First', 'Пес знав перший'], ['It stood up before you knocked.', 'Він підвівся ще до того, як ви постукали.']],
      last: [['What Now', 'І що тепер'], { 'kill:cds': 1, 'oath:break': 0.08 }, ['You had not thought that far. You sit down for a bit.', 'Так далеко ви не думали. Сідаєте на хвильку.']] } },
  { id: 'renegade', role: 'forsworn', name: ['Renegade', 'Відступник'], look: ['#e2c14c', 'bolt', 'sword'], lead: ['pen', 'double_strike'],
    desc: ['You left the order, the army and the choir. You kept the sword and one good song.', 'Ви пішли з ордену, з війська й з хору. Лишили собі меч і одну добру пісню.'],
    skills: [
      ['Torn Badge', 'Зірвана відзнака', P, 'physical', 'There is still thread on the sleeve.', 'На рукаві ще висять нитки.', { mult: 0.9, hits: 2, weak: [0.15, 2], fx: { seal: 1 } }],
      ['House Rules', 'Власні правила', S, 'physical', 'There are two. The second one changes.', 'Їх два. Друге міняється.', { buff: ['atk', 0.25, 3], fx: { absolve: 1 } }],
      ['Door Off Its Hinges', 'Двері з петель', P, 'physical', 'You were asked to leave. You took it with you.', 'Вас попросили вийти. Двері ви забрали з собою.', { mult: 2.2, fx: { pierce: 1 } }],
      ['Burn the Colours', 'Спалити прапор', P, 'fire', 'It was heavier than it looked. It always had been.', 'Він був важчий, ніж здавався. І так завжди.', { mult: 0.95, hits: 2, dot: [0.4, 3], fx: { breaks: 0.42 } }],
    ],
    masteries: [['Answers to Nobody', 'Ні перед ким не звітує', { pen: 0.06, atk_pct: 0.05 }], ['Quick Goodbye', 'Коротке прощання', { double_strike: 0.06, crit: 0.03 }]],
    crown: { fork: [['Loud', 'Голосно'], { 'multi:dmg': 0.16 }, ['Quiet', 'Тихо'], { 'single:dmg': 0.14 }],
      grow: [['Wanted Posters', 'Оголошення про розшук'], { atk_pct: 0.09 }, 'crits', 400, 8, ['The nose is never right.', 'Ніс завжди не той.']],
      ring: { 'multi:dmg': 0.10 }, cap: ['Never Again', 'Більше ніколи'], high: [['They Kept Your Chair', 'Ваш стілець лишили'], ['It is in the corner, facing the wall.', 'Стоїть у кутку, обличчям до стіни.']],
      last: [['The Song Without the Words', 'Пісня без слів'], { 'oath:break': 0.18 }, ['You still hum it. You stop when you notice.', 'Ви досі її мугикаєте. Помітите, то й замовкнете.']] } },
  { id: 'blackguard', role: 'forsworn', name: ['Blackguard', 'Чорний лицар'], look: ['#7d74a8', 'blade', 'skull'], lead: ['weaken', 'hp_pct'],
    desc: ['You broke the first oath a long time ago. It gets easier. That is the frightening part.', 'Першу клятву ви порушили давно. Далі легше. Це й лякає.'],
    skills: [
      ['Rust and Roses', 'Іржа й троянди', P, 'shadow', 'You kept the crest. You painted over the motto.', 'Герб ви лишили. Девіз зафарбували.', { mult: 1.7, weak: [0.2, 3] }],
      ['Bad Company', 'Лиха компанія', S, 'shadow', 'They look up when you come in. Then they look down.', 'Коли ви входите, на вас дивляться. Потім дивляться в підлогу.', { buff: ['atk', 0.2, 3], fx: { swears: 2 } }],
      ['Black Water', 'Чорна вода', P, 'poison', 'From the well behind the castle. You know what is in it. You put it there.', 'З криниці за замком. Ви знаєте, що в ній. Ви туди це й кинули.', { mult: 1.4, dot: [0.45, 4] }],
      ['The Knight Who Did Not Come', 'Лицар, який не прийшов', P, 'shadow', 'They lit a lamp for you. It is still burning.', 'Для вас запалили лампу. Вона досі горить.', { mult: 2.1, weak: [0.3, 3], fx: { breaks: 0.45 } }],
    ],
    masteries: [['Closed Visor', 'Опущене забрало', { weaken: 0.08, hp_pct: 0.08 }], ['No Songs About You', 'Про вас не співають', { hp_pct: 0.1, dmg_shadow: 0.1 }]],
    crown: { fork: [['Fear', 'Страх'], { 'weak:dmg': 0.14 }, ['Pity', 'Жаль'], { 'weak:taken': -0.10 }],
      grow: [['Horses You Outlived', 'Коні, яких ви пережили'], { hp_pct: 0.10 }, 'wins', 200, 8, ['You remember every name. Nobody would believe it.', 'Ви пам\'ятаєте всі імена. Ніхто б не повірив.']],
      ring: { 'weak:dmg': 0.08 }, cap: ['No Quarter', 'Без пощади'], high: [['Eat Your Soup, or Else', 'Їж юшку, бо прийде'], ['Your name goes at the end.', 'Наприкінці називають вас.']],
      last: [['The Armour Walks Home', 'Обладунок іде додому'], { 'oath:cover': 0.012, 'oath:pain': 0.4 }, ['You are fairly sure you are still in it.', 'Ви майже певні, що ви ще в ньому.']] } },
];

export const ANSWERS = [
  { id: 'i_beg_your_pardon', name: ['I Beg Your Pardon', 'Перепрошую'], when: ['a blow wounds you', null], what: ['You strike back for 70% of your attack and leave the foe Off balance.', 'Ви б\'єте у відповідь на 70% вашої атаки й лишаєте ворогові стан «Втрата рівноваги».'],
    line: ['It was about to apologise. Too slow.', 'Воно саме збиралося вибачитися. Запізно.'], trig: ['hit'], level: 12, cd: 4, dtype: 'physical', fx: { hit: 0.7, opens: 'offbalance' } },
  { id: 'heard_you_coming', name: ['Heard It Before', 'Уже чули'], when: ['an announced blow comes', null], what: ['The blow is halved, a shield worth 10% of your health goes up and the foe is left Marked.', 'Удар удвічі слабший, здіймається щит у 10% вашого здоров\'я, а на ворогові лишається Мітка.'],
    line: ['Threats are promises too. This one is not kept.', 'Погроза теж обіцянка. Цієї не дотримано.'], trig: ['heavy'], level: 18, cd: 6, dtype: 'arcane', fx: { brace: true, shield: 0.1, opens: 'marked' } },
  { id: 'one_more_thing', name: ['One More Thing', 'І ще одне'], when: ['you fall below 35% health', null], what: ['You hit for 110% of your attack, and a shield worth 16% of your health goes up.', 'Ви б\'єте на 110% вашої атаки, і здіймається щит у 16% вашого здоров\'я.'],
    line: ['It thought the conversation was over.', 'Воно думало, що розмову закінчено.'], trig: ['low'], level: 24, cd: 10, dtype: 'physical', fx: { hit: 1.1, shield: 0.16 } },
];

export const COMPANION = {
  titles: ['Vowkeeper', 'Forsworn'],
  a: [
    [['Sits When Told', 'Сідає, коли скажуть'], ['+3% to your armor per rank while it fights beside you.', null], 3, 'minor', { h_def_pct: 0.03 }],
    [['Waits by the Door', 'Чекає під дверима'], ['+2% to your attack and spell power per rank while it fights beside you.', null], 3, 'minor', { h_atk_pct: 0.02 }],
    [['Never Lets Go of a Stick', 'Палиці не віддасть'], ['+4% attack per rank.', null], 3, 'minor', { atk_pct: 0.04 }],
    [['Means It the Fourth Time', 'На четвертий раз серйозно'], ['Every 4th hit deals 60% more.', null], 1, 'notable', { every4: 0.6 }],
    [['Smells a Lie', 'Чує брехню'], ['Ignores 4% of the foe\'s resistance per rank.', null], 2, 'minor', { pen: 0.04 }],
    [['Good as Its Word', 'Слово тримає і лапу теж'], ['Skill, every 5 turns: bites and does not let go, for 200% damage.', 'Уміння, кожні 5 ходів: кусає й не відпускає, 200% шкоди.'], 1, 'skill', { sk_oathsworn_a: 1 }],
    [['Your Oldest Promise', 'Ваша найдавніша обіцянка'], ['Keystone: +25% to all its stats.', null], 1, 'key', { all_pct: 0.25 }],
  ],
  b: [
    [['Eats the Letters', 'Їсть листи'], ['+3% critical chance per rank.', null], 3, 'minor', { crit: 0.03 }],
    [['Was Never on the Bed', 'На ліжку не лежало'], ['+4% chance to strike twice, per rank.', null], 3, 'minor', { dbl: 0.04 }],
    [['Looks Innocent', 'Дивиться невинно'], ['+1% to your critical chance per rank while it fights beside you.', null], 3, 'minor', { h_crit: 0.01 }],
    [['Sworn to Somebody Else First', 'Спершу клялося комусь іншому'], ['While you are under 35% HP it deals 30% more damage.', null], 1, 'notable', { rally: 0.3 }],
    [['Comes Back Anyway', 'Усе одно повертається'], ['Heals you 0.4% of your max HP every turn, per rank.', null], 2, 'minor', { heal: 0.004 }],
    [['Found It in the Kitchen', 'Знайдено на кухні'], ['Skill, every 5 turns: brings something that was not yours and heals you for 10%.', 'Уміння, кожні 5 ходів: приносить щось чуже й зцілює вас на 10%.'], 1, 'skill', { sk_oathsworn_b: 1 }],
    [['Answers to Three Names', 'Озивається на три імена'], ['Keystone: +25% to all its stats.', null], 1, 'key', { all_pct: 0.25 }],
  ],
};
export const COMPANION_SKILLS = { cols: 'id, every, kind, mult, n, pct, self_pct, name', rows: [['oathsworn_a', 5, 'blow', 2.0, 1, null, null, 'Good as Its Word'], ['oathsworn_b', 5, 'mend', null, null, 0.1, null, 'Found It in the Kitchen']] };
export const MERCENARY = { id: 'retired_headsman', name: ['Retired Headsman', 'Кат на спочинку'], icon: '🪓', role: 'fighter', dmg_type: 'physical', verb: 'swings', hp_share: 0.6, atk_share: 0.5, def_share: 0.5, heal_pct: 0, taunt: false, min_level: 12, base_cost: 2800, level_cost: 560,
  blurb: ['Thirty years, and never late for an appointment. Keeps bees now. The bees are fine.', 'Тридцять років, і жодного запізнення. Тепер тримає бджіл. Бджолам нічого не бракує.'], sort: 8 };

export const TRAINER = { name: ['Aldous Plainword', 'Альдус Прямослів'], spot: ['Oathsworn trainer', 'Наставник клятвеників'], at: [12, 0, 3], fac_at: [50, 24, 40], fac: ['A bare room with one chair. Whoever swears, stands.', 'Порожня кімната з одним стільцем. Хто складає клятву, той стоїть.'],
  quest: { kind: 'kill', target: 'thornrat', need: 3, title: ['Three, Not Four', 'Три, а не чотири'], intro: ['People stand where you stand and promise me the moon. I do not need the moon. I need three thornrats off the lane. So say it first, out loud: three. Then go and do it. Not two, because you were tired. Not four, because you were proud. Come back when what you said and what you did are the same thing. That is the whole lesson. The rest is only longer.',
    'Люди стають там, де ви стоїте, і обіцяють мені місяць із неба. Місяць мені ні до чого. Мені треба, щоб на стежці поменшало на трьох тернощурів. Тож спершу скажіть уголос: три. Тоді йдіть і зробіть. Не два, бо втома. Не чотири, бо гордощі. Повертайтеся, коли сказане й зроблене зійдуться. Оце й уся наука. Решта така сама, тільки довша.'] } };

export const WEAPON = { wtype: 'vowblade', prof: 'vowblades', starter: 'notched_vowblade', hands: 2, reach: 2, stun: 0.05, brace: 0.4, speed: 0.95, scale: 'resolve', attrs: ['resolve', 'str'], req: ['str', 1], sort: 21, profSort: 30,
  shop: 'weaponsmith', craft: 'smithing', station: 'melee', recipeSort: 440, inputs: "jsonb_build_object('ingot_' || r.tier, 4, 'plank_' || r.tier, 1)", tierName: ([en, uk]) => [`${en} Vowblade`, `${uk} меч клятви`], name: ['Vowblade', 'Меч клятви'], profName: ['Vowblades', 'Мечі клятви'],
  blurb: ['Two-handed, plain and heavy, with a promise cut into the steel. It hits with your Resolve and half of your Strength, and 5% of its blows stun. Reach 2, 5% slower. Brace: a foe that steps closer inside your reach takes a free strike at 40%.',
    'Дворучний, простий і важкий, на сталі вирізано обіцянку. Б\'є вашою Рішучістю й половиною вашої Сили, 5% ударів приголомшують. Досяжність 2, на 5% повільніший. Відсіч: ворог, що підступає ближче в межах вашої досяжності, отримує безкоштовний удар на 40%.'],
  profBlurb: ['Vowblades, for the Oathsworn.', 'Мечі клятви, для Клятвеника.'],
  starterName: ['Notched Vowblade', 'Пощерблений меч клятви'], starterFlavor: ['One notch for every promise. Somebody was busy.', 'По щербині на кожну обіцянку. Хтось не нудьгував.'],
  tiers: [['Plain', 'Простий'], ['Honest', 'Чесний'], ['Sober', 'Тверезий'], ['Faithful', 'Вірний'], ['Solemn', 'Урочистий'], ['Unbending', 'Незгинний'], ['Binding', 'Обов\'язковий'], ['Unspoken', 'Безмовний'], ['Lifelong', 'Довічний'], ['Last', 'Останній']] };
export const SHOP_SORT = 3;
export const HEADGEAR = { id: 'blindfold', attrs: ['resolve', 'vit'], req: ['str', 0.5], recipeSort: 50, tierName: ([en, uk]) => [`${en} Blindfold`, `${uk} пов'язка`], tiers: [['Sackcloth', 'Мішковинна'], ['Linen', 'Лляна'], ['Woollen', 'Вовняна'], ['Felt', 'Повстяна'], ['Stitched', 'Гаптована'], ['Velvet', 'Оксамитова'], ['Silk', 'Шовкова'], ['Dusk', 'Присмеркова'], ['Cloudspun', 'Хмарна'], ['Starless', 'Беззоряна']],
  flavor: ['You see less. You promise more.', 'Бачите менше. Обіцяєте більше.'] };
export const NAMED = [
  [6, 'common', 'Sunday Best', 'Святкове вбрання', 'It comes out four times a year.', 'Його дістають чотири рази на рік.', 'scarecrow'],
  [11, 'uncommon', 'Handshake', 'Рукостискання', 'Firm. A little too firm.', 'Міцне. Трохи заміцне.', 'razorgull'],
  [16, 'common', 'The Smith\'s Apology', 'Вибачення коваля', 'He had promised it for spring. He did not say which.', 'Він обіцяв до весни. Не уточнив, до котрої.', 'briar_drake'],
  [21, 'uncommon', 'Word of a Stranger', 'Слово незнайомця', 'He came back. Nobody had expected that.', 'Він повернувся. Цього ніхто не чекав.', 'ash_wraith'],
  [26, 'common', 'Kneeler', 'Для колін', 'You lean on it. That is what the wear is from.', 'На нього спираються. Звідти й потертість.', 'ember_shaman'],
  [31, 'rare', 'Bride\'s Second Thought', 'Друга думка нареченої', 'She said yes. Then she went to the armoury.', 'Вона сказала «так». Потім пішла до зброярні.', 'forgefire_spirit'],
  [36, 'uncommon', 'Until Further Notice', 'До подальшого повідомлення', 'There has been no further notice.', 'Подальшого повідомлення не було.', 'deserter_knight_voidreach'],
  [42, 'uncommon', 'Weight of the Crown', 'Вага корони', 'They melted it down. It weighs the same.', 'Її переплавили. Важить стільки ж.', 'bog_wyrm_giant_sinks'],
  [48, 'rare', 'A Father\'s Permission', 'Батьківський дозвіл', 'It took one afternoon and both his doors.', 'Пішло пів дня й обоє його дверей.', 'ghost_centurion_reed_old_road'],
  [54, 'uncommon', 'Ashes of the Contract', 'Попіл договору', 'The paper burned. The part about the sword did not.', 'Папір згорів. Те місце, де про меч, ні.', 'crystal_basilisk_ash_singing_flats'],
  [60, 'rare', 'Nobody\'s Heir', 'Нічий спадкоємець', 'It has outlived eleven families and does not talk about them.', 'Він пережив одинадцять родин і про них не говорить.', 'cave_banshee_glasshollow'],
  [66, 'rare', 'The Unkept', 'Недотримана', 'One promise is cut into it. The end is missing.', 'На ньому вирізано одну обіцянку. Кінця бракує.', 'briar_dragon_heartwild'],
];

/** Effects that exist from this update on (src/lib/whenfx.ts has their words). */
export const NEW_EFFECTS = ['oath:pow', 'oath:start', 'oath:two', 'oath:calm', 'oath:mend', 'oath:break', 'oath:keep', 'oath:cover', 'oath:pain', 'forbid:pow'];
