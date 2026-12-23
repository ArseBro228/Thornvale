// v0.35.9: the Unwritten, the third class that is on no list. Everything about it that is data, English and Ukrainian side by side.
// The class has no skills of its own: a hero writes them, from two pages of the Combo book. What it learns with skill points are inks.
// page = сторінка, to write a skill = написати вміння, ink = чорнило, sentence = речення, word = слово, reads = читає, leaves = лишає, Great Work = Великий твір,
// Rewrite = Переписати, rhyme = рима, Refrain = Приспів, Correction = правка, Strike It Out = Викреслити, the desk = письмовий стіл, quill = перо, paper hat = паперовий капелюх,
// Rhymester = Віршомаз, Proofreader = Коректор.
import { M, S } from './lib.mjs';

export const CLASS = { id: 'unwritten', prefix: 'uw', name: ['Unwritten', 'Неписаний'] };
const WORD = ['Word', 'Слова', 'усе ваше речення'];
export const RES = { class: WORD, rhymester: WORD, proofreader: WORD };
/** An ink is a skill that is learned and never equipped: it goes into a skill the hero has written. */
const ink = (en, uk, fe, fu, i) => [en, uk, S, 'physical', fe, fu, { fx: { ink: i } }];

// ---- the pages a hero can write on: the level at which each one opens
export const PAGES = [1, 1, 3, 6, 10, 14, 18, 23, 28, 34, 40, 46];

// ---- how a skill is said: by the element of its first page, or by the grand combo on its second (table page_words)
// m: the blow, h: hits, dot, weak: [part, turns], drain, shield, heal, mana, stun, crit, pierce, exec: [below, times], crack: Poise
export const MANNERS = [
  ['physical', 'Said plainly, and meant.', 'Сказано прямо, і це не жарт.', { m: 1.6 }],
  ['fire', 'It goes on burning after the full stop.', 'Після крапки воно ще горить.', { m: 1.25, dot: [0.3, 3] }],
  ['frost', 'It is said coldly, and the foe loses heart.', 'Сказано холодно, і у ворога опускаються руки.', { m: 1.35, weak: [0.18, 3] }],
  ['lightning', 'Three short words, one after another.', 'Три короткі слова, одне за одним.', { m: 0.54, h: 3 }],
  ['poison', 'It sounds harmless. It is not.', 'Звучить безневинно. Але ні.', { m: 1.05, dot: [0.42, 3] }],
  ['shadow', 'It takes back more than it says.', 'Забирає більше, ніж каже.', { m: 1.3, drain: 0.3 }],
  ['arcane', 'You read it aloud, and the words stand in front of you.', 'Ви читаєте вголос, і слова стають перед вами.', { m: 1.35, shield: 0.08 }],
  ['the_long_burn', 'The whole book is on fire. It reads better this way.', 'Горить уся книжка. Так вона читається краще.', { m: 1.5, dot: [0.6, 3] }],
  ['black_sun', 'A poem about the sun. The sun has heard it and left.', 'Вірш про сонце. Сонце послухало й пішло.', { m: 1.8, heal: 0.18 }],
  ['grave_bell', 'It rings once for every word you used.', 'Дзвонить раз за кожне ваше слово.', { m: 1.9, weak: [0.3, 3] }],
  ['plague_wind', 'Please do not breathe in while reading.', 'Під час читання просимо не вдихати.', { m: 1.5, dot: [0.55, 3], weak: [0.12, 2] }],
  ['the_red_feast', 'A cookbook. You are nearly sure.', 'Кулінарна книга. Ви майже певні.', { m: 1.9, drain: 0.5 }],
  ['mountainfall', 'Volume one weighs eleven tons.', 'Перший том важить одинадцять тонн.', { m: 1.9, stun: 1, crack: 3 }],
  ['day_of_judgment', 'Everybody is in it. The foe is on page two.', 'Тут написано про всіх. Ворог на другій сторінці.', { m: 1.9, shield: 0.2 }],
  ['curtain_of_stars', 'There is applause. It is the stars.', 'Лунають оплески. Це зорі.', { m: 2, mana: 0.2 }],
  ['the_wild_hunt', 'It has four chapters, and all of them are running.', 'У ній чотири розділи, і всі кудись мчать.', { m: 0.55, h: 4 }],
  ['the_pale_rider', 'You wrote the last page first. It is about the foe.', 'Останню сторінку ви написали першою. Вона про ворога.', { m: 1.7, exec: [0.35, 1.8] }],
  ['the_unmaking', 'Every word in it is crossed out. It still says something.', 'Кожне слово викреслене. І все одно щось каже.', { m: 2.3, pierce: 1 }],
  ['winters_grave', 'It snows from the first line to the last.', 'Від першого рядка до останнього йде сніг.', { m: 1.75, weak: [0.35, 3] }],
];
/** The names that skills get when the hero lets the desk write them. */
export const DRAFTS = [['First Draft', 'Перша чернетка'], ['Second Draft', 'Друга чернетка'], ['Third Draft', 'Третя чернетка'], ['Fourth Draft', 'Четверта чернетка'], ['Fifth Draft', 'П\'ята чернетка'], ['Sixth Draft', 'Шоста чернетка'],
  ['Seventh Draft', 'Сьома чернетка'], ['Eighth Draft', 'Восьма чернетка'], ['Ninth Draft', 'Дев\'ята чернетка'], ['Tenth Draft', 'Десята чернетка'], ['Eleventh Draft', 'Одинадцята чернетка'], ['Twelfth Draft', 'Дванадцята чернетка']];

// ---- inks of the class: [level, mana, cooldown, tome, gold (null = by level), points]
export const CLASS_SLOTS = [[1, 0, 0], [5, 0, 0], [10, 0, 0], [15, 0, 0], [22, 0, 0], [30, 0, 0, true], [38, 0, 0, true], [45, 0, 0, false, 7000, 2], [55, 0, 0, false, 10500, 2], [65, 0, 0, false, 15000, 2]];
export const CLASS_SKILLS = [
  ink('Black Ink', 'Чорне чорнило', 'It is black. That is all it promises.', 'Воно чорне. Більше нічого не обіцяє.', { dmg: 0.15 }),
  ink('Red Ink', 'Червоне чорнило', 'Somebody gave it up of their own free will. Mostly.', 'Хтось віддав його добровільно. Майже.', { dot: [0.2, 3] }),
  ink('Watered-Down Ink', 'Розведене чорнило', 'You made it last longer. Now it drips.', 'Ви хотіли, щоб вистачило надовше. Тепер капає.', { heal: 0.08 }),
  ink('Ink That Bites', 'Чорнило, що кусається', 'Keep the lid on. It knows how to open it.', 'Тримайте кришку закритою. Воно вміє її відкривати.', { dmg: 0.1, weak: [0.12, 2] }),
  ink('Invisible Ink', 'Невидиме чорнило', 'The foe reads the letter twice and finds nothing. Then it finds it.', 'Ворог двічі читає листа й нічого не знаходить. А потім знаходить.', { dmg: 0.1, pierce: 1 }),
  ink('Ink of Nine Squid', 'Чорнило дев\'яти кальмарів', 'The tenth was the one who talked them into it.', 'Десятий їх на це вмовив.', { dmg: 0.1, shield: 0.12 }),
  ink('Quick-Drying Ink', 'Швидкосохне чорнило', 'It is dry before you have finished thinking.', 'Висихає, перш ніж ви додумаєте.', { dmg: 0.1, cd: -1 }),
  ink('Gold Ink', 'Золоте чорнило', 'It says the same thing. It says it to richer people.', 'Каже те саме. Тільки багатшим людям.', { dmg: 0.45, cost: 0.5 }),
  ink('Between the Lines', 'Між рядками', 'There is always something there. Sometimes it is a hair.', 'Там завжди щось є. Іноді волосина.', { any: 1 }),
  ink('The Author\'s Own', 'Авторське', 'You know whose blood it is. You were there.', 'Ви знаєте, чия це кров. Ви там були.', { dmg: 0.65, hp: 0.05 }),
];

// ---- what an Unwritten carries besides skills: always at hand, in no slot (scope 'kit')
export const KIT = [
  { id: 'refrain', level: 10, role: 'rhymester', mana: 0, cd: 6, sk: ['Refrain', 'Приспів', S, 'physical', 'Everybody knows it by now. Even the foe hums along.', 'Його вже знають усі. Навіть ворог підспівує.', { fx: { refrain: 1 },
    text: ['The last skill you wrote and used happens once more, at 60%, and it always rhymes. It costs no mana and no turn.',
      'Останнє застосоване вміння, яке ви написали, повторюється на 60% і завжди римується. Не коштує мани й не забирає ходу.'] }] },
  { id: 'strike_it_out', level: 10, role: 'proofreader', mana: 0, cd: 6, sk: ['Strike It Out', 'Викреслити', S, 'physical', 'One long red line. It goes through the foe, mainly.', 'Одна довга червона лінія. Проходить здебільшого крізь ворога.', { fx: { strikes: 1 },
    text: ['Only with 3 Corrections or more on the foe. All of them land at once, each for 35% of your attack, and the foe forgets the move it has announced. It costs no turn.',
      'Лише коли на ворогові щонайменше 3 правки. Усі вони б\'ють разом, кожна на 35% вашої атаки, і ворог забуває прийом, який оголосив. Не забирає ходу.'] }] },
];

// ---- subclasses
export const ROLES = [
  { id: 'rhymester', name: ['Rhymester', 'Віршомаз'], role: ['Says everything twice', 'Каже все двічі'],
    blurb: ['It does not have to be good. It has to rhyme.', 'Воно не мусить бути добрим. Воно мусить римуватися.'],
    effects: { dmg_pct: 0.1, crit: 0.03, hp_pct: 0.02 }, lead: 'skill_pct',
    drill: [['A Verse Before Breakfast', 'Вірш перед сніданком'], ['Rhymester only. Stronger skills.', 'Лише для Віршомаза. Сильніші вміння.'], 'skill_pct', 0.02],
    skills: [
      ink('Ink with Honey', 'Чорнило з медом', 'It sticks to everything. People lick the page.', 'Липне до всього. Люди лижуть сторінку.', { dmg: 0.05, drain: 0.2 }),
      ink('A Pun Nobody Asked For', 'Каламбур, якого ніхто не просив', 'There is a silence. Then something falls over.', 'Западає тиша. А потім щось падає.', { dmg: 0.1, rhymes: 1 }),
      ink('Loud Ink', 'Гучне чорнило', 'You can hear it through the envelope.', 'Його чути крізь конверт.', { hits: [2, 0.25] }),
      ink('One Word More', 'Ще одне слово', 'It was finished. You could not leave it alone.', 'Усе було готово. Ви не втрималися.', { word: 1 }),
    ],
    trunk: {
      fork: [['A Rhyme for Everything', 'Рима на все'], { 'rhyme:dmg': 0.1 }, ['Even for "month". It took a year.', 'Навіть на слово «місяць». Пішов рік.'],
        ['Now All Together', 'А тепер усі разом'], { 'refrain:dmg': 0.2 }, ['The foe comes in too early. They always do.', 'Ворог вступає зарано. Завжди так.']],
      combo: [['The Same Again, Louder', 'Те саме, тільки гучніше'], { 'combo:dmg': 0.05, 'rhyme:dmg': 0.03 }, ['The critics were against it. You were louder.', 'Критики були проти. Ви були гучніші.']],
      curse: [['Cannot Stop Rhyming', 'Римується саме'], { 'rhyme:dmg': 0.1, 'refrain:dmg': 0.2, hp_pct: -0.12 }, ['Your friends have asked you to. Your friends live elsewhere now.', 'Друзі просили перестати. Друзі тепер живуть деінде.']] } },
  { id: 'proofreader', name: ['Proofreader', 'Коректор'], role: ['Finds what is wrong with the foe', 'Знаходить помилки у ворогові'],
    blurb: ['There is a mistake on every page. This one has teeth.', 'На кожній сторінці є помилка. Ця з зубами.'],
    effects: { dmg_pct: 0.14, spen: 0.03, def_pct: 0.05, hp_pct: 0.03 }, lead: 'def_pct',
    drill: [['Nothing Gets Past You', 'Повз вас ніщо не пройде'], ['Proofreader only. More armor.', 'Лише для Коректора. Більше броні.'], 'def_pct', 0.025],
    skills: [
      ink('Red Pencil', 'Червоний олівець', 'It is the third one today. It is still morning.', 'Сьогодні це вже третій. А ще тільки ранок.', { stain: 1 }),
      ink('Blotting Paper', 'Промокашка', 'It soaks up ink, tears and most of the blood.', 'Вбирає чорнило, сльози й більшу частину крові.', { shield: 0.08, cleanse: 1 }),
      ink('In the Margin', 'На берегах', 'A small sign. It means: here. It means: why?', 'Маленький знак. Він означає: ось тут. Він означає: нащо?', { mark: [0.12, 3] }),
      ink('Underlined Twice', 'Підкреслено двічі', 'Once is an opinion. Twice is a wound.', 'Один раз: зауваження. Двічі: рана.', { dmg: 0.05, crit: 1 }),
    ],
    trunk: {
      fork: [['A Sharper Pencil', 'Гостріший олівець'], { 'strike:dmg': 0.07 }, ['You sharpen it with your eyes closed. It is a kind of prayer.', 'Ви стружете його із заплющеними очима. Це майже молитва.'],
        ['A Second Reading', 'Друга вичитка'], { 'red:max': 2 }, ['There were two more. There are always two more.', 'Знайшлося ще дві. Завжди знаходиться ще дві.']],
      combo: [['Comma, and Then', 'Кома, а далі'], { 'combo:dmg': 0.05, 'red:dmg': 0.003 }, ['Everything important comes after it.', 'Усе важливе стоїть після неї.']],
      curse: [['All of It Is Wrong', 'Усе не так'], { 'red:dmg': 0.008, 'strike:dmg': 0.08, hp_pct: -0.12 }, ['The world was not proofread. You lie awake over it.', 'Світ ніхто не вичитував. Ви через це не спите.']] } },
];
export const ROLE_SLOTS = [[10, 0, 0], [13, 0, 0], [16, 0, 0], [19, 0, 0]];

// ---- masteries: the four of the class, then two in each specialization
export const MASTERIES = [
  ['Reads While Walking', 'Читає на ходу', { atk_pct: 0.08, skill_pct: 0.08 }],
  ['Eats at the Desk', 'Їсть за письмовим столом', { hp_pct: 0.12, heal_power: 0.08 }],
  ['Writes in the Dark', 'Пише в темряві', { skill_pct: 0.14, crit: 0.03, def_pct: -0.06 }],
  ['Sells Old Paper', 'Здає макулатуру', { loot_pct: 0.3, gold_pct: 0.15, xp_pct: 0.08 }],
];
export const TRUNK_MASTERIES = { first: 'm_reads_while_walking', m10: 'm_eats_at_the_desk', m15: 'm_writes_in_the_dark', m25: 'm_sells_old_paper', dark: 'm_writes_in_the_dark' };

export const SPEC_SLOTS = [[20, 0, 0], [26, 0, 0], [33, 0, 0], [40, 0, 0, true]];
export const SPECS = [
  // ------------------------------------------------------------------ Rhymester
  { id: 'epitaphist', role: 'rhymester', name: ['Epitaphist', 'Епітафник'], look: ['#a9adb8', 'bone', 'skull'], lead: ['skill_pct', 'crit_dmg'],
    desc: ['You write the last line first. The rest is a formality.', 'Останній рядок ви пишете першим. Решта: формальність.'],
    skills: [
      ink('Here Lies', 'Тут спочиває', 'You leave room for the name. Not much room.', 'Для імені ви лишаєте місце. Небагато.', { dmg: 0.05, exec: [0.3, 1.6] }),
      ink('Carved, Not Written', 'Не написано, а вирізьблено', 'It takes longer. So does getting over it.', 'Так довше. Оговтуватися теж довше.', { dmg: 0.25, opens: 'bleeding' }),
      ink('Only Good Things', 'Або добре, або нічого', 'You are thinking. It takes a while.', 'Ви думаєте. Це триває.', { dmg: 0.1, opens: 'cursed', weak: [0.15, 3] }),
      ink('A Large Stone', 'Великий камінь', 'There is room for one more. It was cheaper that way.', 'Є місце ще на одного. Так вийшло дешевше.', { dmg: 0.25, exec: [0.35, 1.7] }),
    ],
    masteries: [['Knows Everybody\'s Dates', 'Знає всі дати', { crit_dmg: 0.16, skill_pct: 0.04 }], ['Dust on the Sleeves', 'Пил на рукавах', { skill_pct: 0.1, hp_pct: 0.05 }]],
    crown: { fork: [['Short and True', 'Коротко й правдиво'], { 'read:dmg': 0.1 }, ['Long and Kind', 'Довго й ласкаво'], { 'words:max': 1 }],
      grow: [['Stones with Your Words', 'Камені з вашими словами'], { skill_pct: 0.08 }, 'wins', 400, 10, ['One of them asks you to correct a letter.', 'Один із них просить виправити літеру.']],
      ring: { 'read:dmg': 0.04 }, cap: ['And Then There Was Nobody', 'І не стало нікого'], high: [['Your Own Is Ready', 'Ваша вже готова'], ['You have rewritten it eleven times. It is getting better.', 'Ви переписували її одинадцять разів. Стає дедалі краще.']],
      last: [['Last Words, First Edition', 'Останні слова, перше видання'], { 'great:dmg': 0.03, 'words:dmg': 0.01 }, ['Signed by the author. The author is late.', 'З підписом автора. Автора вже немає.']] } },
  { id: 'lullabist', role: 'rhymester', name: ['Lullabist', 'Колисанник'], look: ['#9fb4e8', 'note', 'moon'], lead: ['weaken', 'hp_pct'],
    desc: ['You sing them to sleep. Some of them wake up again.', 'Ви співаєте їм на ніч. Дехто потім прокидається.'],
    skills: [
      ink('Hush Now', 'Тихо-тихо', 'It works on bears. You have a bear to thank for the scar.', 'На ведмедів діє. Шрам у вас теж від ведмедя.', { weak: [0.18, 3], heal: 0.03 }),
      ink('Warm Milk', 'Тепле молоко', 'You stir the ink with it. Do not drink from the wrong cup.', 'Ви розводите ним чорнило. Не переплутайте чашки.', { heal: 0.12 }),
      ink('The Ninth Sheep', 'Дев\'ята овечка', 'It looks back. The foe loses count.', 'Вона озирається. Ворог збивається з ліку.', { stun: 1, cd: 2 }),
      ink('The Hundredth Verse', 'Сотий куплет', 'Nobody has ever heard the end of it awake.', 'Кінця ще ніхто не дочув, не заснувши.', { dmg: 0.1, dot: [0.3, 4], heal: 0.06 }),
    ],
    masteries: [['Stocking Feet', 'У самих шкарпетках', { weaken: 0.08, dodge: 0.02 }], ['A Voice Like a Blanket', 'Голос, як ковдра', { hp_pct: 0.1, heal_power: 0.06 }]],
    crown: { fork: [['One More Story', 'Ще одну казку'], { 'words:heal': 0.02 }, ['Blow Out the Candle', 'Задути свічку'], { 'rhyme:dmg': 0.12 }],
      grow: [['Nights Without a Nightmare', 'Ночі без жахіть'], { hp_pct: 0.09 }, 'night', 60, 10, ['The nightmares come to you now. They want the second verse.', 'Жахіття тепер ходять до вас. Просять другий куплет.']],
      ring: { 'words:heal': 0.003 }, cap: ['Sleep, My Darling, Sleep', 'Ой ходить сон'], high: [['They Asked for It Again', 'Просили ще раз'], ['In their sleep. You found that touching.', 'Уві сні. Вас це зворушило.']],
      last: [['The Dragon Snores', 'Дракон хропе'], { 'words:heal': 0.012, 'refrain:dmg': 0.15 }, ['It took four nights. You are very tired yourself.', 'Пішло чотири ночі. Ви й самі дуже втомилися.']] } },
  { id: 'wallscribbler', role: 'rhymester', name: ['Wallscribbler', 'Стінописець'], look: ['#f28a4b', 'bolt', 'pencil'], lead: ['crit', 'double_strike'],
    desc: ['Paper costs money. Walls are everywhere.', 'Папір коштує грошей. А стіни всюди.'],
    skills: [
      ink('Chalk', 'Крейда', 'It washes off. By then everybody has read it.', 'Змивається. Але прочитати вже встигли всі.', { dmg: 0.1, cd: -1 }),
      ink('Somebody Is Coming', 'Хтось іде', 'You write faster. The letters get their coats on.', 'Ви пишете швидше. Літери хапають пальта.', { hits: [3, 0.25] }),
      ink('Somebody Was Here', 'Тут хтось був', 'It is not signed. It is under the foe\'s own window.', 'Без підпису. Просто під вікном ворога.', { dmg: 0.05, opens: 'marked', mark: [0.12, 3] }),
      ink('Three Storeys High', 'Заввишки три поверхи', 'You can read it from the next town. They have complained.', 'Видно із сусіднього міста. Вони вже скаржилися.', { dmg: 0.2, crit: 1 }),
    ],
    masteries: [['Paint on the Boots', 'Фарба на чоботях', { crit: 0.03, dodge: 0.02 }], ['Knows Every Roof', 'Знає всі дахи', { double_strike: 0.04, crit: 0.02 }]],
    crown: { fork: [['A Bigger Wall', 'Більша стіна'], { 'words:max': 1 }, ['A Blank Wall', 'Чиста стіна'], { 'blank:dmg': 0.2 }],
      grow: [['Walls That Remember', 'Стіни, що пам\'ятають'], { crit: 0.05 }, 'crits', 500, 10, ['One of them has started to answer.', 'Одна з них уже відповідає.']],
      ring: { 'rhyme:dmg': 0.05 }, cap: ['Do Not Write on This Wall', 'На стіні не писати'], high: [['The Mayor\'s Horse', 'Кінь бурмистра'], ['White, wide and very patient. You had no choice.', 'Білий, широкий і дуже терплячий. Вибору не було.']],
      last: [['Wet Paint', 'Обережно, пофарбовано'], { 'rewrite:soon': 1, 'rhyme:dmg': 0.06 }, ['The foe touched it to see. Everybody does.', 'Ворог торкнувся, щоб перевірити. Усі так роблять.']] } },
  { id: 'love_letterist', role: 'rhymester', name: ['Love-Letterist', 'Любописець'], look: ['#f27fa5', 'petal', 'heart'], lead: ['heal_power', 'lifesteal'],
    desc: ['You write them for other people. The answers come to you.', 'Ви пишете їх для інших. А відповіді приходять вам.'],
    skills: [
      ink('Scented Ink', 'Напахчене чорнило', 'Violets. Under the violets: something else.', 'Фіалки. А під фіалками ще щось.', { heal: 0.07, dmg: 0.05 }),
      ink('Sealed with Wax', 'Під сургучем', 'The foe is polite. It does not open other people\'s letters.', 'Ворог вихований. Чужих листів не відкриває.', { dmg: 0.1, seal: 2 }),
      ink('With All My Heart', 'Від щирого серця', 'It says so at the bottom. The heart was not asked.', 'Так написано внизу. Серце не питали.', { dmg: 0.1, drain: 0.3 }),
      ink('No Answer Came', 'Відповіді не було', 'So you wrote again. This time with the other end.', 'Тож ви написали ще раз. Цього разу іншим кінцем.', { dmg: 0.35, opens: 'bleeding', heal: 0.05 }),
    ],
    masteries: [['A Drawer Full of Ribbons', 'Повна шухляда стрічок', { heal_power: 0.1, hp_pct: 0.05 }], ['Eyes Red from Writing', 'Очі, червоні від писання', { lifesteal: 0.03, skill_pct: 0.05 }]],
    crown: { fork: [['Every Day a Letter', 'Щодня лист'], { 'words:heal': 0.02 }, ['Postscript', 'Постскриптум'], { 'refrain:dmg': 0.25 }],
      grow: [['Weddings You Are to Blame For', 'Весілля через вас'], { heal_power: 0.08 }, 'party', 60, 10, ['You were invited to all of them. You sat at the back and corrected the vows.', 'Вас запрошували на всі. Ви сиділи ззаду й правили обітниці.']],
      ring: { 'words:heal': 0.003 }, cap: ['Burn After Reading', 'Спалити після прочитання'], high: [['She Kept Them All', 'Збереглися всі'], ['In a box. Under the bed. Under the sword.', 'У скриньці. Під ліжком. Під мечем.']],
      last: [['Finally, an Answer', 'Нарешті відповідь'], { 'words:heal': 0.012, 'read:dmg': 0.06 }, ['It is one word. You read it every evening.', 'Одне слово. Ви перечитуєте його щовечора.']] } },
  { id: 'nonsensist', role: 'rhymester', name: ['Nonsensist', 'Нісенітник'], look: ['#c7e05a', 'star', 'eye'], lead: ['crit_dmg', 'skill_pct'],
    desc: ['The moon wears a hat of soup. The foe thinks about it a moment too long.', 'Місяць носить капелюх із борщу. Ворог думає про це на мить задовго.'],
    skills: [
      ink('A Splash of Something', 'Бризки чогось', 'You did not write that part. It was the best part.', 'Цього місця ви не писали. Воно й вийшло найкраще.', { luck: [0.7, 1.7] }),
      ink('Upside Down', 'Догори дриґом', 'The foe turns round to read it. That was the plan.', 'Ворог перевертається, щоб прочитати. На те й розрахунок.', { dmg: 0.2, opens: 'offbalance' }),
      ink('Retteb Sdrawkcab', 'Дерепан модаз', 'Read it aloud. Better not twice.', 'Прочитайте вголос. Двічі краще не треба.', { dmg: 0.1, rhymes: 1, cd: -1 }),
      ink('And Then a Spoon', 'А потім ложка', 'Nobody knows what the spoon means. Everybody is afraid of it.', 'Ніхто не знає, що означає ложка. Усі її бояться.', { luck: [0.6, 2.4] }),
    ],
    masteries: [['Seven Hats', 'Сім капелюхів', { crit_dmg: 0.18, crit: 0.01 }], ['Agrees with the Furniture', 'Згода з меблями', { skill_pct: 0.1, res_all: 0.02 }]],
    crown: { fork: [['It Means Nothing', 'Нічого не означає'], { 'blank:dmg': 0.25 }, ['It Means Everything', 'Означає все'], { 'great:dmg': 0.04 }],
      grow: [['Grown Men Who Wept', 'Ридали навіть ковалі'], { crit_dmg: 0.12 }, 'crits', 400, 8, ['They could not say why. The spoon knows.', 'Чому саме, сказати не могли. Ложка знає.']],
      ring: { 'rhyme:dmg': 0.05 }, cap: ['Twenty-Three Bananas', 'Двадцять три гарбузи'], high: [['The Fish Was Right', 'Риба мала рацію'], ['It said so at the time. You wrote it down as a joke.', 'Вона одразу казала. Ви записали це як жарт.']],
      last: [['The End (Middle)', 'Кінець (середина)'], { 'rhyme:dmg': 0.08, 'words:start': 1 }, ['Turn the page. There is no page.', 'Перегорніть сторінку. Сторінки немає.']] } },
  // ------------------------------------------------------------------ Proofreader
  { id: 'footnoter', role: 'proofreader', name: ['Footnoter', 'Приміткар'], look: ['#8fd0c8', 'rune', 'links'], lead: ['skill_pct', 'spen'],
    desc: ['The book is four pages long. The notes are nine hundred.', 'У книжці чотири сторінки. Приміток дев\'ятсот.'],
    skills: [
      ink('See Below', 'Див. нижче', 'The foe looks down. There is a small number on its foot.', 'Ворог дивиться вниз. На нозі в нього маленька цифра.', { word: 1, dmg: 0.05 }),
      ink('Very Small Print', 'Дуже дрібний шрифт', 'It is all in there. You only had to read it.', 'Там усе написано. Треба було тільки прочитати.', { dmg: 0.15, pierce: 1 }),
      ink('Ibidem', 'Там само', 'It means: in the same place. It hurts in the same place.', 'Тобто в тому самому місці. Болить теж у тому самому місці.', { dmg: 0.15, thread: 1 }),
      ink('Volume Nine: Index', 'Том дев\'ятий: покажчик', 'You drop it. It is the way it was meant to be used.', 'Ви його кидаєте. Для цього він і призначений.', { dmg: 0.3, stain: 1 }),
    ],
    masteries: [['Reads the Back First', 'Починає з кінця', { skill_pct: 0.1, res_all: 0.02 }], ['Three Pairs of Glasses', 'Три пари окулярів', { spen: 0.05, crit: 0.02 }]],
    crown: { fork: [['Longer Notes', 'Довші примітки'], { 'words:max': 1 }, ['Notes on the Notes', 'Примітки до приміток'], { 'red:dmg': 0.006 }],
      grow: [['Pages You Have Finished', 'Дочитані сторінки'], { skill_pct: 0.08 }, 'combos', 300, 10, ['There is one you never finish. It keeps growing.', 'Одну ви не дочитаєте ніколи. Вона росте.']],
      ring: { 'red:dmg': 0.003 }, cap: ['See Page One', 'Див. сторінку першу'], high: [['A Note in Your Own Hand', 'Примітка вашою рукою'], ['It says: no. You do not remember writing it.', 'Там написано: ні. Ви не пригадуєте, щоб це писали.']],
      last: [['The Note That Ate the Book', 'Примітка, що з\'їла книжку'], { 'words:dmg': 0.01, 'red:max': 1 }, ['It is still hungry. You keep it on the top shelf.', 'Вона досі голодна. Стоїть на верхній полиці.']] } },
  { id: 'censor', role: 'proofreader', name: ['Censor', 'Цензор'], look: ['#8b84a0', 'eye', 'mask'], lead: ['weaken', 'def_pct'],
    desc: ['You take out what is not fit to be read. Today that is the foe.', 'Ви прибираєте те, чого не слід читати. Сьогодні це ворог.'],
    skills: [
      ink('Black Bar', 'Чорна смуга', 'It goes over the eyes. It also goes over the mouth.', 'Закриває очі. Рот теж закриває.', { dmg: 0.1, seal: 3 }),
      ink('Improper', 'Непристойно', 'You read it six times to be sure.', 'Щоб переконатися, ви прочитали це шість разів.', { dmg: 0.05, weak: [0.2, 3] }),
      ink('For Your Own Good', 'Для вашого ж добра', 'You always say so. Once it was even true.', 'Ви завжди так кажете. Одного разу це була правда.', { shield: 0.15 }),
      ink('The Whole Page', 'Уся сторінка', 'It is easier than finding the word.', 'Так простіше, ніж шукати слово.', { dmg: 0.15, voids: 1, cd: 2 }),
    ],
    masteries: [['A Desk with a Lock', 'Стіл із замком', { def_pct: 0.1, hp_pct: 0.05 }], ['Has Read the Bad Parts', 'Читає найгірші місця', { weaken: 0.08, skill_pct: 0.04 }]],
    crown: { fork: [['Not for Children', 'Дітям не можна'], { 'red:soft': 0.008 }, ['Not for Anybody', 'Нікому не можна'], { 'strike:dmg': 0.08 }],
      grow: [['Things Nobody Will Ever Know', 'Те, чого ніхто не дізнається'], { def_pct: 0.08 }, 'long', 120, 10, ['You know. It makes you smile in the wrong places.', 'Ви знаєте. І всміхаєтеся там, де не слід.']],
      ring: { 'red:soft': 0.003 }, cap: ['There Was Nothing Here', 'Тут нічого не було'], high: [['A Hole in the Newspaper', 'Дірка в газеті'], ['It has your favourite shape by now.', 'Вона вже вашої улюбленої форми.']],
      last: [['Everything but the Title', 'Усе, крім назви'], { 'red:soft': 0.006, 'red:max': 1 }, ['The title was changed too, just to be safe.', 'Назву теж змінили, про всяк випадок.']] } },
  { id: 'lexicographer', role: 'proofreader', name: ['Lexicographer', 'Словникар'], look: ['#d8b25a', 'leaf', 'quill'], lead: ['spen', 'res_all'],
    desc: ['You know every word there is. You are waiting for a chance to use the last one.', 'Ви знаєте всі слова на світі. Тільки чекаєте нагоди вжити останнє.'],
    skills: [
      ink('From A to C', 'Від А до В', 'The other volumes are heavier.', 'Решта томів важчі.', { dmg: 0.12, mana: 0.04 }),
      ink('See Also', 'Див. також', 'It sends the foe from one page to the next. It gets dizzy.', 'Ворога посилають зі сторінки на сторінку. Йому паморочиться.', { mark: [0.16, 3] }),
      ink('The Exact Meaning', 'Точне значення', 'Pain, noun. See: you.', 'Біль, іменник. Див.: ви.', { dmg: 0.1, crit: 1 }),
      ink('Every Word There Is', 'Усі слова, які є', 'In order. It takes the foe a moment to see where this is going.', 'За абеткою. Ворог не одразу розуміє, до чого йдеться.', { dmg: 0.1, held: 0.08 }),
    ],
    masteries: [['Sleeps on Volume Four', 'Спить на четвертому томі', { res_all: 0.05, hp_pct: 0.04 }], ['Always Has the Word', 'Завжди знає слово', { spen: 0.05, skill_pct: 0.05 }]],
    crown: { fork: [['A Rare Word', 'Рідкісне слово'], { 'read:dmg': 0.1 }, ['A Long Word', 'Довге слово'], { 'words:dmg': 0.012 }],
      grow: [['Words Nobody Else Uses', 'Слова, яких ніхто не вживає'], { spen: 0.05 }, 'combos', 300, 10, ['You take them out for a walk on Sundays.', 'По неділях ви виводите їх на прогулянку.']],
      ring: { 'read:dmg': 0.04 }, cap: ['The Word for This', 'Слово для цього'], high: [['Two Meanings', 'Два значення'], ['The foe picked the wrong one.', 'Ворог обрав не те.']],
      last: [['The Word After That', 'Слово після останнього'], { 'great:dmg': 0.03, 'words:max': 1 }, ['You always have it. That is what the dictionary is for.', 'Воно завжди за вами. Для того й словник.']] } },
  { id: 'formfiller', role: 'proofreader', name: ['Form-Filler', 'Бланкар'], look: ['#c9c2a8', 'scale', 'shield'], lead: ['def_pct', 'hp_pct'],
    desc: ['You cannot be killed today. You have no appointment.', 'Сьогодні вас убити не можна. Ви не записані.'],
    skills: [
      ink('In Three Copies', 'У трьох примірниках', 'One for the foe, one for the files, one for the wound.', 'Один ворогові, один в архів, один у рану.', { hits: [3, 0.15] }),
      ink('Stamp Here', 'Місце для печатки', 'You stamp it. Then you stamp the paper.', 'Ви ставите печатку. А потім ще одну, на папері.', { shield: 0.12, dmg: 0.05 }),
      ink('Closed Until Thursday', 'Зачинено до четверга', 'The foe stands there with its axe and does not know what to say.', 'Ворог стоїть із сокирою й не знає, що сказати.', { stun: 1, cd: 2, dmg: 0.05 }),
      ink('A Form for Forms', 'Бланк на бланки', 'You need two of them to ask for the third.', 'Щоб попросити третій, треба два.', { shield: 0.12, heal: 0.06, stain: 1 }),
    ],
    masteries: [['Closed for Lunch', 'Обідня перерва', { hp_pct: 0.1, regen: 0.004 }], ['The Right Window', 'Потрібне віконце', { def_pct: 0.1, thorns: 0.08 }]],
    crown: { fork: [['The Queue', 'Черга'], { 'words:heal': 0.02 }, ['Out of Order', 'Не працює'], { 'red:soft': 0.008 }],
      grow: [['Forms in the Cellar', 'Бланки в підвалі'], { hp_pct: 0.09 }, 'long', 120, 10, ['Somebody lives down there. They have a permit.', 'Там хтось живе. З дозволом.']],
      ring: { 'red:soft': 0.003 }, cap: ['Rejected', 'Відмовлено'], high: [['Signature Missing', 'Бракує підпису'], ['It is always yours.', 'Щоразу вашого.']],
      last: [['Office of Everything', 'Канцелярія всього'], { 'words:heal': 0.012, 'red:max': 1 }, ['Second floor. The stairs are on the third.', 'Другий поверх. Сходи на третьому.']] } },
  { id: 'plagiarist', role: 'proofreader', name: ['Plagiarist', 'Плагіатор'], look: ['#b59be0', 'feather', 'mask'], lead: ['double_strike', 'lifesteal'],
    desc: ['Everything has been written already. You are only sorting it.', 'Усе вже написано до вас. Ви лише розкладаєте.'],
    skills: [
      ink('Borrowed Lines', 'Позичені рядки', 'They were lying around in a book.', 'Валялися в одній книжці.', { dmg: 0.05, mana: 0.06 }),
      ink('Slightly Changed', 'Трохи змінено', 'You moved a comma. It is yours now.', 'Ви переставили кому. Тепер це ваше.', { hits: [2, 0.25] }),
      ink('That Was Mine', 'Це моє', 'Whatever the foe does, you did it first.', 'Що б не зробив ворог, ви це зробили раніше.', { dmg: 0.05, counter: 0.4 }),
      ink('Same Book, New Cover', 'Та сама книжка, нова обкладинка', 'The critics liked it better this time.', 'Критикам цього разу сподобалося більше.', { dmg: 0.2, cd: -1, word: 1 }),
    ],
    masteries: [['Two Libraries, No Card', 'Дві бібліотеки, жодного квитка', { double_strike: 0.05, skill_pct: 0.03 }], ['A Good Memory for Pages', 'Добра пам\'ять на сторінки', { lifesteal: 0.03, hp_pct: 0.05 }]],
    crown: { fork: [['Whole Chapters', 'Цілі розділи'], { 'words:dmg': 0.012 }, ['Just the Good Parts', 'Тільки найкраще'], { 'read:dmg': 0.1 }],
      grow: [['Books with Your Name In', 'Книжки з вашим іменем'], { double_strike: 0.05 }, 'wins', 400, 10, ['It is under somebody else\'s name. In pencil.', 'Воно під чужим. Олівцем.']],
      ring: { 'words:dmg': 0.004 }, cap: ['You Read It Here First', 'Уперше саме тут'], high: [['The Author Is Pleased', 'Автор задоволений'], ['He came to say so. He brought a stick.', 'Прийшов сказати особисто. З палицею.']],
      last: [['This Line Is Yours', 'Цей рядок ваш'], { 'rewrite:soon': 1, 'words:dmg': 0.01 }, ['Really. You wrote it. It scared you a little.', 'Справді. Ви самі його написали. Аж моторошно.']] } },
];

export const ANSWERS = [
  { id: 'letter_to_the_editor', name: ['Letter to the Editor', 'Лист до редакції'], when: ['a blow wounds you', null], what: ['You strike back for 60% of your attack, and the foe is left Marked.', 'Ви б\'єте у відповідь на 60% вашої атаки, і на ворогові лишається Мітка.'],
    line: ['An Unwritten makes a note of it, and the note is sharp.', 'Неписаний робить помітку, і ця помітка гостра.'], trig: ['hit'], level: 12, cd: 4, dtype: 'arcane', fx: { hit: 0.6, opens: 'marked' } },
  { id: 'paper_armor', name: ['Paper Armor', 'Паперові обладунки'], when: ['an announced blow comes', null], what: ['The blow is halved, and a shield worth 8% of your health goes up.', 'Удар удвічі слабший, і здіймається щит у 8% здоров\'я.'],
    line: ['It is only paper. There is a great deal of it.', 'Це лише папір. Зате його дуже багато.'], trig: ['heavy'], level: 18, cd: 6, dtype: 'physical', fx: { brace: true, shield: 0.08 } },
  { id: 'the_next_chapter', name: ['The Next Chapter', 'Наступний розділ'], when: ['a blow would kill you', null], what: ['Once a fight: you stay alive with 12% of your health and recover 10% of your mana.', 'Раз на бій: ви лишаєтеся живі з 12% здоров\'я й відновлюєте 10% мани.'],
    line: ['The story does not end here. Somebody turns the page.', 'Історія тут не закінчується. Хтось перегортає сторінку.'], trig: ['death'], level: 24, cd: 999, dtype: 'arcane', fx: { save: 0.12, mana: 0.1 } },
];

export const COMPANION = {
  titles: ['Rhymester', 'Proofreader'],
  a: [
    [['Dries at the Edges', 'Підсихає по краях'], ['+3% to your armor per rank while it fights beside you.', null], 3, 'minor', { h_def_pct: 0.03 }],
    [['Takes the Shape of a Dog', 'Стає схожим на пса'], ['+4% attack per rank.', null], 3, 'minor', { atk_pct: 0.04 }],
    [['Hums the Refrain', 'Мугикає приспів'], ['+2% to your attack and spell power per rank while it fights beside you.', null], 3, 'minor', { h_atk_pct: 0.02 }],
    [['Covers the Sad Part', 'Затуляє сумне місце'], ['Heals you 0.4% of your max HP every turn, per rank.', null], 2, 'minor', { heal: 0.004 }],
    [['Takes the Shape of an Axe', 'Стає схожим на сокиру'], ['Every 4th hit deals 60% more.', null], 1, 'notable', { every4: 0.6 }],
    [['Lies Down on the Wound', 'Лягає на рану'], ['Skill, every 5 turns: covers your worst wound and heals you for 10%.', 'Уміння, кожні 5 ходів: затуляє вашу найгіршу рану і зцілює вас на 10%.'], 1, 'skill', { sk_unwritten_a: 1 }],
    [['A Whole Inkwell', 'Ціла чорнильниця'], ['Keystone: +25% to all its stats.', null], 1, 'key', { all_pct: 0.25 }],
  ],
  b: [
    [['Looks Like a Face', 'Схожий на обличчя'], ['+3% critical chance per rank.', null], 3, 'minor', { crit: 0.03 }],
    [['Soaks Through', 'Просочується'], ['Ignores 4% of the foe\'s resistance per rank.', null], 2, 'minor', { pen: 0.04 }],
    [['Comes Through on the Other Side', 'Проступає з іншого боку'], ['+4% chance to strike twice, per rank.', null], 3, 'minor', { dbl: 0.04 }],
    [['Points at the Mistake', 'Показує на помилку'], ['+1% to your critical chance per rank while it fights beside you.', null], 3, 'minor', { h_crit: 0.01 }],
    [['Cannot Be Washed Out', 'Не відпирається'], ['While you are under 35% HP it deals 30% more damage.', null], 1, 'notable', { rally: 0.3 }],
    [['Falls on the Page', 'Падає на сторінку'], ['Skill, every 5 turns: lands on the foe from above for 200% damage.', 'Уміння, кожні 5 ходів: падає на ворога згори на 200% шкоди.'], 1, 'skill', { sk_unwritten_b: 1 }],
    [['The Best Part of the Book', 'Найкраще місце в книжці'], ['Keystone: +25% to all its stats.', null], 1, 'key', { all_pct: 0.25 }],
  ],
};
export const COMPANION_SKILLS = { cols: 'id, every, kind, mult, n, pct, self_pct, name', rows: [['unwritten_a', 5, 'mend', null, null, 0.1, null, 'Lies Down on the Wound'], ['unwritten_b', 5, 'blow', 2.0, 1, null, null, 'Falls on the Page']] };
export const MERCENARY = { id: 'ink_blot', name: ['Blot That Got Up', 'Ляпка, що встала'], icon: '⚫', role: 'fighter', dmg_type: 'arcane', verb: 'splashes', hp_share: 0.5, atk_share: 0.55, def_share: 0.55, heal_pct: 0, taunt: false, min_level: 13, base_cost: 2900, level_cost: 570,
  blurb: ['It fell out of the pen on page three. It has been following you since page four.', 'Випала з пера на третій сторінці. З четвертої ходить за вами.'], sort: 15 };

// No first task: nobody is taught this. She only lends you a chair, and it is wet.
export const TRAINER = { name: ['Ann O\'Nym', 'Анна Німна'], spot: ['The desk in the rain', 'Стіл під дощем'], at: [-18, -3, 10], fac_at: [86, 24, 47], fac: ['A writing desk in the open air. It always rains there, and the paper is always dry. Ann O\'Nym says that she only borrows the place, and does not say from whom.', 'Письмовий стіл просто неба. Там завжди дощ, а папір завжди сухий. Анна Німна каже, що це місце лише позичила, і не каже, в кого.'] };

export const WEAPON = { wtype: 'quill', prof: 'quills', starter: 'quill_with_no_goose', hands: 2, reach: 4, crit: 0.02, stun: 0, speed: 1, scale: 'int', attrs: ['intellect', 'spirit'], req: ['int', 1], sort: 28, profSort: 38,
  shop: 'curios', craft: 'woodworking', station: 'arcane', recipeSort: 680, inputs: "jsonb_build_object('plank_' || r.tier, 3, 'essence_' || r.tier, 1)", tierName: ([en, uk]) => [`${en} Quill`, `${uk} перо`], name: ['Quill', 'Перо'], profName: ['Quills', 'Пера'],
  blurb: ['Two-handed: a feather as long as a spear, and just as well sharpened. It hits with your Intellect and half of your Spirit. +2% critical chance. Reach 4.',
    'Дворучне: перо завдовжки зі спис, і нагострене не гірше. Б\'є вашим Інтелектом і половиною Духу. +2% до шансу критичного удару. Досяжність 4.'],
  profBlurb: ['Quills as long as a spear. The Curio shop does not say what they were pulled out of.', 'Пера завдовжки зі спис. З кого їх висмикнули, у Крамниці дивовиж не кажуть.'],
  starterName: ['Quill with No Goose', 'Перо без гуски'], starterFlavor: ['It lay in the middle of nowhere, in a puddle of ink. Something had just stopped writing.', 'Лежало посеред нічого, у калюжі чорнила. Хтось щойно перестав писати.'],
  tiers: [['Goose', 'Гусяче'], ['Raven', 'Воронове'], ['Heron', 'Чаплине'], ['Owl', 'Совине'], ['Swan', 'Лебедине'], ['Eagle', 'Орлине'], ['Cockatrice', 'Василіскове'], ['Griffin', 'Грифонове'], ['Phoenix', 'Феніксове'], ['Angel', 'Янгольське']] };
export const SHOP_SORT = 10;
export const HEADGEAR = { id: 'paperhat', attrs: ['intellect', 'spirit'], req: ['int', 0.5], recipeSort: 105, tierName: ([en, uk]) => [`${en} Paper Hat`, `${uk} паперовий капелюх`], tiers: [['Folded', 'Складаний'], ['Newspaper', 'Газетний'], ['Love-Letter', 'Листовий'], ['Sheet-Music', 'Нотний'], ['Sea-Chart', 'Мапний'], ['Parchment', 'Пергаментний'], ['Unpaid-Bill', 'Рахунковий'], ['Testament', 'Заповітний'], ['Royal-Decree', 'Указний'], ['Blank-Page', 'Чистий']],
  flavor: ['You can read it from behind. People do.', 'Ззаду його можна читати. Люди так і роблять.'] };
export const NAMED = [
  [7, 'common', 'Complaint of a Crow', 'Воронова скарга', 'It is about the scarecrow. It has nine points.', 'На опудало. Із дев\'яти пунктів.', 'windfall_crow'],
  [12, 'uncommon', 'Shipping Forecast', 'Прогноз для моряків', 'It says: worse, then wet.', 'Там написано: гірше, місцями мокро.', 'gull_harpy'],
  [16, 'common', 'Pen of a Witness', 'Перо свідка', 'It saw everything. It was dipped in it.', 'Бачило все. У те й умочене.', 'hex_raven'],
  [20, 'uncommon', 'Report from the Siege', 'Звіт про облогу', 'Day one: they are still outside. Day ninety: so are we.', 'День перший: вони досі зовні. День дев\'яностий: ми теж.', 'siege_crow'],
  [26, 'common', 'Shopping List of a Banshee', 'Список покупок банші', 'Bread. Milk. Everybody.', 'Хліб. Молоко. Усі.', 'banshee_crownbarrow'],
  [31, 'rare', 'Vow of Silence, Annotated', 'Обітниця мовчання з примітками', 'The notes are quite loud.', 'Примітки досить гучні.', 'hollow_monk_ruined_abbey'],
  [36, 'uncommon', 'Weather Diary', 'Щоденник погоди', 'The last entry is a hole with burnt edges.', 'Останній запис: дірка з обгорілими краями.', 'the_storm_herald'],
  [40, 'uncommon', 'Notice of Winter', 'Повідомлення про зиму', 'It was sent in good time. Nobody opens letters from the north.', 'Надіслане вчасно. Листів із півночі ніхто не відкриває.', 'rime_harpy'],
  [46, 'rare', 'Minutes of the Swamp', 'Протокол болота', 'Item one: more swamp. Carried.', 'Пункт перший: більше болота. Ухвалено.', 'mire_hulk_crown_sinks'],
  [54, 'uncommon', 'Autobiography of a Stone', 'Автобіографія каменя', 'It begins well and then nothing happens for nine hundred pages.', 'Початок цікавий, а далі дев\'ятсот сторінок нічого.', 'geode_crawler_scorchprism'],
  [60, 'rare', 'The Dragon\'s Side of It', 'А ось що каже дракон', 'Nobody had asked before.', 'Досі ніхто не питав.', 'obsidian_drake_duneforge'],
  [67, 'rare', 'Page Torn from the End', 'Сторінка, вирвана з кінця', 'You have not looked. You hold it face down.', 'Ви не дивилися. Тримаєте текстом донизу.', 'bramble_lich_first_grey_halls'],
];

/** Effects that exist from this update on (src/lib/whenfx.ts has their words). */
export const NEW_EFFECTS = ['words:dmg', 'words:max', 'words:start', 'words:heal', 'read:dmg', 'blank:dmg', 'rewrite:soon', 'great:dmg', 'rhyme:dmg', 'refrain:dmg', 'red:dmg', 'red:soft', 'red:max', 'strike:dmg'];

/** The nodes around the crest (they stand in the migration itself). */
export const WEB_UK = [
  ['A Line Left Out', 'Пропущений рядок'],
  ['There should be a node here. It says so in the margin.', 'Тут мав бути вузол. Так написано на полях.'],
  ['Rubbed Out', 'Витерте'],
  ['You can still see what it said if you hold it to the light. It said your name.', 'Якщо глянути проти світла, ще видно, що там було. Там було ваше ім\'я.'],
  ['The Middle of It', 'Сама середина'],
  ['First Line', 'Перший рядок'],
  ['It was a dark and stormy night. You cross it out. It was a night. You cross that out too.', 'Була темна буремна ніч. Ви викреслюєте. Була ніч. Це ви викреслюєте теж.'],
];
