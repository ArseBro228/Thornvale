// v0.35.7: the Deathless, the first class that no trainer talks about. Everything about it that is data, English and Ukrainian side by side.
// candle = свічка (lights = запалюється, goes out = гасне), step out / step back = вийти з тіла / повернутися в тіло, ghost = привид, the body is down = тіло лежить,
// Breath = Подих, scar = шрам, Coin = Монета, Tear Loose = Вирватися, The Crossing = Переправа, grave spade = заступ, shroud = саван,
// Revenant = Невпокій, Ferryman = Перевізник.
import { P, S } from './lib.mjs';

export const CLASS = { id: 'deathless', prefix: 'dl', name: ['Deathless', 'Безсмертний'] };
export const RES = { class: ['Candle', 'Свічок'], revenant: ['Breath', 'Подиху'], ferryman: ['Coin', 'Монет'] };

// ---- skills of the class: [level, mana, cooldown, tome, gold (null = by level), points]
export const CLASS_SLOTS = [[1, 10, 4], [5, 15, 5], [10, 20, 7], [15, 24, 6], [22, 30, 7], [30, 50, 8, true], [38, 45, 9, true], [45, 60, 7, false, 7000, 2], [55, 65, 9, false, 10500, 2], [65, 95, 10, false, 15000, 2]];
export const CLASS_SKILLS = [
  ['First Shovel', 'Перша лопата', P, 'physical', 'The ground is soft today. So is the foe.', 'Земля сьогодні м\'яка. Ворог теж.', { mult: 1.5 }],
  ['Loose Earth', 'Пухка земля', P, 'physical', 'Straight into the eyes. You have had worse in yours.', 'Просто в очі. У ваших бувало й гірше.', { mult: 1.3, weak: [0.2, 3] }],
  ['Light One for Me', 'Поставте й за мене', S, 'arcane', 'Nobody did. You brought your own.', 'Ніхто не поставив. Ви принесли свою.', { shield: 0.1, fx: { wick: 1 } }],
  ['Through the Wall', 'Крізь стіну', P, 'shadow', 'Doors are for people with elbows.', 'Двері для тих, у кого є лікті.', { mult: 1.5, fx: { out: 0.6 } }],
  ['A Cold Handshake', 'Холодний потиск', P, 'frost', 'You are pleased to meet them. They are not.', 'Вам приємно познайомитися. Їм не дуже.', { mult: 1.4, dot: [0.35, 3] }],
  ['What the Body Forgot', 'Про що забуло тіло', S, 'arcane', 'To breathe in. There. And out.', 'Вдихнути. Отак. І видихнути.', { heal: 0.22, fx: { cleanse: 1 } }],
  ['Six Feet', 'Два метри', P, 'physical', 'You measure it with the foe.', 'Міряєте ви ворогом.', { mult: 1.7, stun: true }],
  ['Blow Out the Candle', 'Задути свічку', P, 'shadow', 'It gets dark. Then something hits you, says the foe.', 'Стає темно. А тоді щось б\'є, каже ворог.', { mult: 1.7, fx: { snuff: 1.1 } }],
  ['Still Here', 'І досі тут', P, 'shadow', 'You have been told about it. You were busy.', 'Вам про це казали. Ви були зайняті.', { mult: 1.7, fx: { gone: 1.2 } }],
  ['The Last Shift', 'Остання зміна', P, 'shadow', 'It ends when everybody is lying down. You are the only one who gets up again.', 'Вона скінчиться, коли всі ляжуть. Устанете лише ви.', { mult: 2.1, dot: [0.35, 3], fx: { out: 0.5 } }],
];

// ---- what a Deathless carries besides skills: always at hand, in no slot (scope 'kit')
export const KIT = [
  { id: 'tear_loose', level: 10, role: 'revenant', mana: 0, cd: 5, sk: ['Tear Loose', 'Вирватися', S, 'shadow', 'You are attached to your body. This is how you stop.', 'Ви прив\'язані до свого тіла. Ось так відв\'язуються.', { fx: { tear: 1 },
    text: ['You tear yourself out of your body and strike the foe for 40% of your attack, and for up to 160% more, the more health your body has lost. If you are out already, you only strike. It costs no turn.',
      'Ви вириваєтеся з тіла і б\'єте ворога на 40% вашої атаки, і ще до 160% зверху: що більше здоров\'я втратило тіло, то сильніше. Якщо ви вже назовні, ви просто б\'єте. Не забирає ходу.'] }] },
  { id: 'the_crossing', level: 10, role: 'ferryman', mana: 0, cd: 8, sk: ['The Crossing', 'Переправа', S, 'shadow', 'It is not far. It only feels far on the way back.', 'Це недалеко. Далеко лише назад.', { fx: { cross: 1 },
    text: ['You blow out a candle, step out of your body and take the foe with you: it does not strike this turn, and you leave 2 Coins on it. You need two candles. It costs no turn.',
      'Ви гасите свічку, виходите з тіла й забираєте ворога з собою: цього ходу він не б\'є, а ви лишаєте на ньому 2 Монети. Потрібні дві свічки. Не забирає ходу.'] }] },
];

// ---- subclasses
export const ROLES = [
  { id: 'revenant', name: ['Revenant', 'Невпокій'], role: ['Gets up again', 'Знову встає'],
    blurb: ['They have buried you three times. The third time you helped.', 'Вас ховали тричі. За третім разом ви помагали.'],
    effects: { dmg_pct: 0.12, tenacity: 0.03 }, lead: 'atk_pct',
    drill: [['Knocking from the Inside', 'Стукати зсередини'], ['Revenant only. More attack.', 'Лише для Невпокоя. Більше атаки.'], 'atk_pct', 0.02],
    skills: [
      ['Not Today Either', 'І не сьогодні', P, 'physical', 'You say it every time. So far you have been right.', 'Ви кажете це щоразу. Поки що справджується.', { mult: 1.5, fx: { breath: 15 } }],
      ['Fingernails', 'Нігті', P, 'physical', 'They keep growing. Nobody tells you that before.', 'Вони ростуть і далі. Наперед про це ніхто не каже.', { mult: 0.55, hits: 3 }],
      ['The First Breath', 'Перший подих', P, 'shadow', 'It hurts. It is supposed to.', 'Боляче. Так і має бути.', { mult: 1.4, drain: 0.2, fx: { breath: 20 } }],
      ['Up You Get', 'Уставайте', P, 'shadow', 'You say it to yourself. It works about half of the time.', 'Це ви самі собі. Діє десь через раз.', { mult: 1.6, fx: { gone: 0.9 } }],
    ],
    trunk: {
      fork: [['Light Sleeper', 'Чутливо спить'], { 'breath:start': 25 }, ['A spade three fields away is enough.', 'Досить лопати за три поля звідси.'],
        ['Heavy Sleeper', 'Міцно спить'], { 'ghost:rise': 0.1 }, ['You wake up rested. The century is a different one.', 'Ви прокидаєтеся відпочилі. Століття вже інше.']],
      combo: [['Old Bones, New Habits', 'Старі кістки, нові звички'], { 'combo:dmg': 0.05, 'scar:dmg': 0.03 }, ['The left one clicks. You have begun to like it.', 'Ліва клацає. Вам уже подобається.']],
      curse: [['Somebody Else\'s Grave', 'Чужа могила'], { 'scar:dmg': 0.05, 'ghost:dmg': 0.12, hp_pct: -0.12 }, ['The name on it is spelled right. It is not yours.', 'Ім\'я написане правильно. Але не ваше.']] } },
  { id: 'ferryman', name: ['Ferryman', 'Перевізник'], role: ['Takes everybody across', 'Перевозить усіх'],
    blurb: ['The boat leaves when it is full. It is nearly always full.', 'Човен відходить, коли повний. Повний він майже завжди.'],
    effects: { dmg_pct: 0.05, hp_pct: 0.05, spen: 0.03 }, lead: 'skill_pct',
    drill: [['The Other Oar', 'Друге весло'], ['Ferryman only. Stronger skills.', 'Лише для Перевізника. Сильніші вміння.'], 'skill_pct', 0.02],
    skills: [
      ['Exact Change, Please', 'Без решти, будь ласка', P, 'physical', 'You do not give any back. It would be a precedent.', 'Решти ви не даєте. А то всі захочуть.', { mult: 1.4, fx: { coin: 1 } }],
      ['The Boat Rocks', 'Човен хитається', P, 'frost', 'Sit down. No, in the middle.', 'Сядьте. Ні, посередині.', { mult: 1.5, weak: [0.2, 3] }],
      ['Mind the Step', 'Обережно, сходинка', P, 'shadow', 'There is no step. That is the point of the warning.', 'Сходинки немає. Тому й обережно.', { mult: 1.4, fx: { slip: 1 } }],
      ['Everybody Pays', 'Платять усі', P, 'shadow', 'Kings have tried it with credit.', 'Королі пробували в борг.', { mult: 1.4, fx: { toll: 0.2 } }],
    ],
    trunk: {
      fork: [['Two for the Eyes', 'Дві на очі'], { 'coin:start': 1 }, ['It is the custom. You did not make it up. You only collect.', 'Такий звичай. Не ви його вигадали. Ви лише збираєте.'],
        ['One under the Tongue', 'Одна під язик'], { 'coin:toll': 0.25 }, ['It makes them quiet on the way over.', 'Дорогою вони тоді мовчать.']],
      combo: [['Return Tickets', 'Квитки назад'], { 'combo:dmg': 0.05, 'coin:dmg': 0.01 }, ['You sell them. Nobody has asked for the money back.', 'Ви їх продаєте. Грошей назад ще ніхто не просив.']],
      curse: [['A Hole in the Boat', 'Діра в човні'], { 'coin:toll': 0.3, 'coin:dmg': 0.015, 'def_pct': -0.12 }, ['You stand on it. It has been years.', 'Ви на ній стоїте. Уже котрий рік.']] } },
];
export const ROLE_SLOTS = [[10, 20, 5], [13, 20, 5], [16, 24, 6], [19, 26, 7]];

// ---- masteries: the four of the class, then two in each specialization
export const MASTERIES = [
  ['Does Not Need the Oil', 'Обійдеться без олії', { atk_pct: 0.1, hp_pct: 0.06 }],
  ['A Good Place to Lie Down', 'Гарне місце прилягти', { hp_pct: 0.14, res_all: 0.04 }],
  ['Nobody Is Counting', 'Ніхто не рахує', { skill_pct: 0.15, crit_dmg: 0.15, heal_power: -0.1 }],
  ['Buried with It', 'Поховано разом', { loot_pct: 0.3, gold_pct: 0.15, xp_pct: 0.08 }],
];
export const TRUNK_MASTERIES = { first: 'm_does_not_need_the_oil', m10: 'm_a_good_place_to_lie_down', m15: 'm_nobody_is_counting', m25: 'm_buried_with_it', dark: 'm_nobody_is_counting' };

export const SPEC_SLOTS = [[20, 22, 5], [26, 34, 6], [33, 46, 7], [40, 65, 9, true]];
export const SPECS = [
  // ------------------------------------------------------------------ Revenant
  { id: 'digger', role: 'revenant', name: ['Digger', 'Копач'], look: ['#b08a5c', 'blade', 'skull'], lead: ['atk_pct', 'pen'],
    desc: ['You know every inch of the ground from below.', 'Ви знаєте кожну п\'ядь землі. Знизу.'],
    skills: [
      ['Straight Edges', 'Рівні краї', P, 'physical', 'It is a matter of pride. Nobody has ever seen them from your side.', 'Це справа честі. З вашого боку їх ніхто не бачив.', { mult: 1.6, dot: [0.3, 3] }],
      ['Mind the Roots', 'Обережно, коріння', P, 'physical', 'You did not mean the roots of the tree.', 'Ви мали на увазі не дерево.', { mult: 0.6, hits: 3 }],
      ['A Stone on Top', 'Камінь зверху', P, 'physical', 'It has a name on it already. You had some time.', 'Ім\'я на ньому вже є. Ви мали час.', { mult: 1.7, stun: true }],
      ['Overtime', 'Понаднормово', P, 'shadow', 'You are not paid for this one. You enjoy it.', 'За цю вам не платять. Це для душі.', { mult: 2.0, fx: { gone: 1.0 } }],
    ],
    masteries: [['Calluses', 'Мозолі', { atk_pct: 0.1, hp_pct: 0.05 }], ['Knows What Is Under There', 'Знає, що там унизу', { pen: 0.06, crit: 0.02 }]],
    crown: { fork: [['Long Handle', 'Довгий держак'], { 'ghost:dmg': 0.12 }, ['Short Handle', 'Короткий держак'], { 'tear:dmg': 0.4 }],
      grow: [['Graves Dug', 'Викопані могили'], { atk_pct: 0.08 }, 'wins', 400, 10, ['One of them is a pond now. The family is very happy with it.', 'В одній тепер ставок. Родина дуже задоволена.']],
      ring: { 'tear:dmg': 0.15 }, cap: ['To the Bottom', 'До самого дна'], high: [['Water at Four Feet', 'Вода на метрі'], ['You dig on. It is only a colder kind of ground.', 'Ви копаєте далі. Це просто холодніша земля.']],
      last: [['And Then a Little Deeper', 'І ще трохи глибше'], { 'tear:dmg': 0.3, 'ghost:dmg': 0.08 }, ['Something down there says good evening.', 'Щось там унизу каже «добрий вечір».']] } },
  { id: 'bogbody', role: 'revenant', name: ['Bogbody', 'Болотяник'], look: ['#7a9a4a', 'drop', 'drop'], lead: ['hp_pct', 'lifesteal'],
    desc: ['The bog keeps things fresh. You are the proof.', 'Болото добре зберігає. Ви тому доказ.'],
    skills: [
      ['Peat Under the Nails', 'Торф під нігтями', P, 'poison', 'It has been there since before the calendar.', 'Він там іще з часів до календаря.', { mult: 1.4, dot: [0.4, 3] }],
      ['Come In, It Is Warm', 'Заходьте, тепло', P, 'poison', 'It is not warm. It is only very slow.', 'Не тепло. Просто дуже повільно.', { mult: 1.6, weak: [0.2, 3] }],
      ['Something Holds Your Foot', 'Щось тримає за ногу', P, 'physical', 'It is you. You are also the one who says so.', 'Це ви. І кажете це теж ви.', { mult: 1.7, drain: 0.25 }],
      ['A Thousand Years of Rain', 'Тисяча років дощу', P, 'poison', 'All of it was kept.', 'І все збереглося.', { mult: 1.9, dot: [0.45, 3], fx: { breath: 20 } }],
    ],
    masteries: [['Well Preserved', 'Добре збереглися', { hp_pct: 0.1, res_all: 0.04 }], ['Drinks with the Roots', 'П\'є разом із корінням', { lifesteal: 0.04, hp_pct: 0.05 }]],
    crown: { fork: [['Deep Water', 'Глибока вода'], { 'ghost:heal': 0.06 }, ['Shallow Water', 'Мілка вода'], { 'breath:gain': 0.2 }],
      grow: [['Winters in the Peat', 'Зими в торфі'], { hp_pct: 0.09 }, 'wins', 400, 10, ['You remember the good ones. There was one.', 'Гарні ви пам\'ятаєте. Була одна.']],
      ring: { 'ghost:heal': 0.02 }, cap: ['Still Warm in the Middle', 'Усередині ще тепло'], high: [['Moss on the Eyes', 'Мох на очах'], ['It does not matter. You have seen most of it.', 'Байдуже. Майже все ви вже бачили.']],
      last: [['The Bog Gives Back', 'Болото повертає'], { 'ghost:rise': 0.15, 'ghost:heal': 0.04 }, ['Not everything. But it asked about you first.', 'Не все. Але спершу спитало про вас.']] } },
  { id: 'patchwork', role: 'revenant', name: ['Patchwork', 'Клаптяник'], look: ['#c96f6f', 'petal', 'heart'], lead: ['hp_pct', 'atk_pct'],
    desc: ['Most of you is yours. You have stopped checking which part.', 'Здебільшого ви це ви. Де саме, ви вже не перевіряєте.'],
    skills: [
      ['One More Stitch', 'Ще один стібок', S, 'physical', 'You bite off the thread. The thread bites back.', 'Ви відкушуєте нитку. Нитка теж кусає.', { heal: 0.14, fx: { breath: 15 } }],
      ['The Wrong Arm', 'Не та рука', P, 'physical', 'It is stronger than the old one. It has its own opinions.', 'Вона дужча за попередню. І має свою думку.', { mult: 1.6, fx: { gone: 0.9 } }],
      ['Pull the Thread', 'Потягнути за нитку', P, 'physical', 'Not yours. You learned that one the hard way.', 'Не за свою. Це ви вже знаєте.', { mult: 1.6, dot: [0.35, 3] }],
      ['Good as New', 'Як нове', P, 'shadow', 'Nobody has ever seen new. That helps.', 'Нового ніхто й не бачив. Це помагає.', { mult: 1.9, stun: true, fx: { breath: 20 } }],
    ],
    masteries: [['Double Seam', 'Подвійний шов', { hp_pct: 0.1, def_pct: 0.05 }], ['Two Left Hands', 'Дві ліві руки', { atk_pct: 0.1, double_strike: 0.03 }]],
    crown: { fork: [['Spare Parts', 'Запчастини'], { 'scar:max': 1 }, ['Waxed Thread', 'Вощена нитка'], { 'scar:dmg': 0.06 }],
      grow: [['Seams', 'Шви'], { hp_pct: 0.09 }, 'long', 120, 10, ['Somebody embroidered a flower on one. You pretend that you have not seen it.', 'На одному хтось вишив квітку. Ви вдаєте, що не бачили.']],
      ring: { 'scar:dmg': 0.02 }, cap: ['It Holds', 'Тримається'], high: [['The Heart Is Borrowed', 'Серце позичене'], ['It beats faster near a certain house. You walk past quickly.', 'Біля однієї хати б\'ється швидше. Ви минаєте її хутко.']],
      last: [['Whoever You Were', 'Ким би ви не були'], { 'scar:dmg': 0.04, 'ghost:rise': 0.1 }, ['All of them say good morning.', 'Усі вони кажуть «доброго ранку».']] } },
  { id: 'headless', role: 'revenant', name: ['Headless', 'Безголовий'], look: ['#f0913c', 'flame', 'flame'], lead: ['crit', 'crit_dmg'],
    desc: ['You left it somewhere. It will be where you last had it on.', 'Десь ви її лишили. Мабуть, там, де востаннє була на плечах.'],
    skills: [
      ['Lend Me Yours', 'Позичте вашу', P, 'physical', 'You will bring it back. When you find the other one.', 'Ви повернете. Щойно знайдеться та друга.', { mult: 1.6, fx: { snuff: 0.8 } }],
      ['The Pumpkin', 'Гарбуз', P, 'fire', 'It is not a good likeness. It is on fire, too.', 'Не дуже схоже. Та ще й горить.', { mult: 1.5, dot: [0.35, 3] }],
      ['Look, No Hat', 'Гляньте, без капелюха', P, 'fire', 'They look. That is all the time you need.', 'Вони дивляться. Більше часу й не треба.', { mult: 1.7, weak: [0.2, 3] }],
      ['Heads Will Roll', 'Полетять голови', P, 'fire', 'You know where to. You have been there to look.', 'Ви знаєте куди. Ви там шукали.', { mult: 1.8, exec: 0.3, emult: 3.0 }],
    ],
    masteries: [['Cannot Be Told', 'Нічого не чує', { crit: 0.04, res_all: 0.03 }], ['A Lighter Rider', 'Легший вершник', { crit_dmg: 0.25, dodge: 0.02 }]],
    crown: { fork: [['Carried Under the Arm', 'Під пахвою'], { 'ghost:max': 1 }, ['Kept on a Shelf', 'На полиці'], { 'ghost:dmg': 0.12 }],
      grow: [['Heads Tried On', 'Приміряні голови'], { crit: 0.05 }, 'crits', 500, 10, ['One nearly fitted. It would not stop talking.', 'Одна майже підійшла. Але не замовкала.']],
      ring: { 'ghost:dmg': 0.05 }, cap: ['The Midnight Post', 'Опівнічна пошта'], high: [['The Horse Has Not Noticed', 'Кінь не помітив'], ['You do not want to be the one to tell it.', 'Казати йому ви не хочете.']],
      last: [['Found It', 'Знайшлася'], { 'ghost:dmg': 0.12, 'breath:start': 20 }, ['It was with the other left boots.', 'Лежала поруч із лівими чобітьми.']] } },
  { id: 'scarecrow', role: 'revenant', name: ['Scarecrow', 'Опудало'], look: ['#d8c06a', 'feather', 'feather'], lead: ['dodge', 'weaken'],
    desc: ['You stand in a field and nobody comes. It is not what you wanted from death.', 'Ви стоїте в полі, і ніхто не йде. Не цього ви чекали від смерті.'],
    skills: [
      ['Arms Out', 'Руки в боки', S, 'physical', 'It looks silly. It has never failed.', 'Вигляд дурнуватий. Але ще ні разу не підвело.', { guard: true, shield: 0.14, fx: { breath: 15 } }],
      ['Three Hundred Crows', 'Триста ворон', P, 'shadow', 'You were supposed to keep them off. You made friends.', 'Ви мали їх відганяти. Ви потоваришували.', { mult: 0.55, hits: 4 }],
      ['Straw in the Eyes', 'Солома в очі', P, 'physical', 'It is not the straw. It is what was in it.', 'Річ не в соломі. Річ у тому, що в ній жило.', { mult: 1.7, weak: [0.25, 3] }],
      ['It Moved', 'Воно ворухнулося', P, 'shadow', 'Only a little. Only when they looked away.', 'Трошки. І лише коли відвернулися.', { mult: 2.0, stun: true }],
    ],
    masteries: [['Nothing to Hit', 'Нема по чому бити', { dodge: 0.04, hp_pct: 0.05 }], ['Bad for Business', 'Шкодить торгівлі', { weaken: 0.08, atk_pct: 0.05 }]],
    crown: { fork: [['Full of Straw', 'Повне соломи'], { 'ghost:shield': 0.07 }, ['Full of Mice', 'Повне мишей'], { 'breath:gain': 0.2 }],
      grow: [['Quiet Harvests', 'Тихі жнива'], { def_pct: 0.08 }, 'long', 120, 10, ['Not one seed was lost. Not one reaper was found.', 'Не пропало жодне зернятко. Не знайшлося жодного женця.']],
      ring: { 'ghost:shield': 0.03 }, cap: ['Do Not Look Behind You', 'Не озирайтеся'], high: [['The Coat Is Older', 'Пальто старше'], ['It had an owner before you. It misses them.', 'До вас у нього був хазяїн. Воно сумує.']],
      last: [['An Empty Field', 'Порожнє поле'], { 'ghost:shield': 0.05, 'ghost:max': 1 }, ['The pole is still there. You are not on it.', 'Жердина на місці. А вас на ній немає.']] } },
  // ------------------------------------------------------------------ Ferryman
  { id: 'tollkeeper', role: 'ferryman', name: ['Tollkeeper', 'Митник'], look: ['#e0b93f', 'scale', 'coin'], lead: ['crit', 'pen'],
    desc: ['Two coins. No, those two were for getting in.', 'Дві монети. Ні, ті дві були за вхід.'],
    skills: [
      ['Anything to Declare', 'Щось декларуєте?', P, 'physical', 'One sword, in the stomach. You write it down.', 'Один меч, у животі. Ви записуєте.', { mult: 1.5, dot: [0.35, 3], fx: { coin: 1 } }],
      ['A Late Fee', 'Пеня', P, 'physical', 'They should have died on Monday.', 'Треба було вмирати в понеділок.', { mult: 1.5, fx: { toll: 0.22 } }],
      ['The Gate Comes Down', 'Шлагбаум опускається', P, 'physical', 'You had said that it would. Quietly.', 'Ви попереджали. Тихенько.', { mult: 1.7, stun: true }],
      ['Paid in Full', 'Сплачено повністю', P, 'shadow', 'You give them a receipt. It is very small and very final.', 'Ви даєте квитанцію. Маленьку й остаточну.', { mult: 1.9, fx: { coin: 2 } }],
    ],
    masteries: [['Counts by Ear', 'Лічить на слух', { crit: 0.04, gold_pct: 0.1 }], ['Bites Every Coin', 'Пробує на зуб', { pen: 0.06, crit: 0.02 }]],
    crown: { fork: [['Big Purse', 'Великий гаманець'], { 'coin:cap': 1 }, ['Small Print', 'Дрібний шрифт'], { 'coin:dmg': 0.012 }],
      grow: [['Tolls Taken', 'Зібране мито'], { crit: 0.05 }, 'wins', 400, 10, ['Nobody knows where the money goes. You do not know either.', 'Ніхто не знає, куди йдуть гроші. Ви теж.']],
      ring: { 'coin:dmg': 0.006 }, cap: ['No Exceptions', 'Без винятків'], high: [['A King Once Paid Double', 'Один король заплатив удвічі'], ['He wanted to come back. You said that you would ask.', 'Хотів назад. Ви обіцяли спитати.']],
      last: [['The Last Coin in the World', 'Остання монета на світі'], { 'coin:cap': 1, 'coin:toll': 0.2 }, ['You have it. It is not for sale.', 'Вона у вас. Не продається.']] } },
  { id: 'riverman', role: 'ferryman', name: ['Riverman', 'Річковик'], look: ['#7cc3dd', 'wave', 'drop'], lead: ['skill_pct', 'hp_pct'],
    desc: ['The river has no name. It answers to you.', 'Річка не має імені. Але на вас вона відгукується.'],
    skills: [
      ['Still Water', 'Тиха вода', P, 'frost', 'It is quite still. It is what is under it that moves.', 'Вода не ворухнеться. Ворушиться те, що під нею.', { mult: 1.5, dot: [0.35, 3] }],
      ['Pull Harder', 'Гребіть дужче', P, 'frost', 'You are speaking to the oar. It is the only one that listens.', 'Це ви до весла. Воно єдине слухається.', { mult: 1.6, fx: { out: 0.6 } }],
      ['No Other Bank', 'Іншого берега немає', P, 'shadow', 'You tell them halfway across. It is kinder.', 'Ви кажете про це посеред річки. Так милосердніше.', { mult: 1.7, weak: [0.25, 3] }],
      ['The Whole River', 'Уся річка', P, 'frost', 'It stands up. It has wanted to for a long time.', 'Вона встає. Давно вже хотіла.', { mult: 2.0, stun: true }],
    ],
    masteries: [['Wet to the Knees', 'Мокрі по коліна', { skill_pct: 0.1, mana_pct: 0.08 }], ['Sleeps in the Boat', 'Спить у човні', { hp_pct: 0.1, res_all: 0.03 }]],
    crown: { fork: [['Slow Current', 'Повільна течія'], { 'ghost:light': 1 }, ['Fast Current', 'Швидка течія'], { 'ghost:dmg': 0.12 }],
      grow: [['Crossings', 'Переправи'], { skill_pct: 0.08 }, 'blows', 500, 10, ['You have never seen the same passenger twice. It is in the rules.', 'Двічі ту саму людину ви ще не везли. Так у правилах.']],
      ring: { 'ghost:mana': 0.02 }, cap: ['Both Banks at Once', 'Обидва береги водночас'], high: [['It Flows Uphill at Night', 'Уночі тече вгору'], ['You have decided not to mention it.', 'Ви вирішили про це не казати.']],
      last: [['The Sea at the End', 'Наприкінці море'], { 'ghost:dmg': 0.1, 'ghost:max': 1 }, ['Nobody has asked what is there. You would have told them.', 'Ніхто не питав, що там. А ви б сказали.']] } },
  { id: 'mourner', role: 'ferryman', name: ['Mourner', 'Голосій'], look: ['#8f86b8', 'petal', 'eye'], lead: ['weaken', 'lifesteal'],
    desc: ['You cry at every funeral. You are usually the reason for it.', 'Ви плачете на кожному похороні. Здебільшого через вас його й улаштували.'],
    skills: [
      ['Two Minutes of Silence', 'Хвилина мовчання', P, 'shadow', 'You use them. The foe was thinking about somebody.', 'Ви її не гаєте. А ворог саме когось згадував.', { mult: 1.5, weak: [0.25, 3] }],
      ['You Were So Young', 'Ви були такі молоді', P, 'shadow', 'The foe is not dead yet. You like to be early.', 'Ворог іще живий. Ви любите приходити заздалегідь.', { mult: 1.4, dot: [0.4, 3] }],
      ['A Wet Handkerchief', 'Мокра хустинка', S, 'arcane', 'It is for you. It is always for you.', 'Це вам. Вона завжди для вас.', { heal: 0.15, fx: { coin: 1 } }],
      ['Everybody Speaks Well of You', 'Про вас кажуть лише добре', P, 'shadow', 'From now on.', 'Відтепер.', { mult: 2.0, drain: 0.25 }],
    ],
    masteries: [['Black Suits You', 'Вам личить чорне', { weaken: 0.08, hp_pct: 0.05 }], ['Stays for the Meal', 'Лишається на поминки', { lifesteal: 0.04, atk_pct: 0.05 }]],
    crown: { fork: [['Real Tears', 'Справжні сльози'], { 'coin:heal': 0.02 }, ['Paid Tears', 'Платні сльози'], { 'coin:dmg': 0.012 }],
      grow: [['Names You Remember', 'Імена, які ви пам\'ятаєте'], { hp_pct: 0.09 }, 'night', 60, 10, ['You say one of them every night. There are enough.', 'Щоночі ви кажете одне. Вистачить надовго.']],
      ring: { 'coin:heal': 0.008 }, cap: ['The Longest Goodbye', 'Найдовше прощання'], high: [['A Chair Left Empty', 'Порожній стілець'], ['Nobody sits on it. Somebody does.', 'Ніхто на ньому не сидить. Хтось таки сидить.']],
      last: [['Who Cries for the Mourner', 'Хто плаче за голосієм'], { 'coin:heal': 0.015, 'ghost:heal': 0.05 }, ['You had hoped that nobody would ask.', 'Ви сподівалися, що ніхто не спитає.']] } },
  { id: 'candlemaker', role: 'ferryman', name: ['Candlemaker', 'Свічкар'], look: ['#ffc46b', 'flame', 'star'], lead: ['atk_pct', 'skill_pct'],
    desc: ['Everybody has a candle somewhere. You made most of them. Some are short.', 'Десь горить свічка кожного. Більшість зробили ви. Деякі вийшли короткі.'],
    skills: [
      ['Hot Wax', 'Гарячий віск', P, 'fire', 'It does not hurt after a while. It is the while that hurts.', 'Згодом не болить. Болить доти.', { mult: 1.5, dot: [0.35, 3] }],
      ['Another Box of Them', 'Ще одна коробка', S, 'fire', 'They were on sale. That should have told you something.', 'Вони були зі знижкою. Це мало б насторожити.', { buff: ['atk', 0.18, 3], fx: { wick: 1 } }],
      ['At Both Ends', 'З обох кінців', P, 'fire', 'Yours, naturally.', 'Свою, звісно.', { mult: 1.6, fx: { snuff: 1.0 } }],
      ['Ten Thousand Little Lights', 'Десять тисяч вогників', P, 'fire', 'You know whose they are. You blow.', 'Ви знаєте, чиї вони. І дмухаєте.', { mult: 2.0, fx: { out: 0.5, coin: 1 } }],
    ],
    masteries: [['Beeswax', 'Бджолиний віск', { atk_pct: 0.1, res_all: 0.03 }], ['Fingers That Do Not Burn', 'Пальці, що не горять', { skill_pct: 0.1, crit: 0.02 }]],
    crown: { fork: [['One More in the Pocket', 'Ще одна в кишені'], { 'ghost:max': 1 }, ['A Longer Wick', 'Довший ґніт'], { 'ghost:light': 1 }],
      grow: [['Candles Poured', 'Вилиті свічки'], { atk_pct: 0.08 }, 'combos', 300, 10, ['One is taller than you. It is for somebody nice.', 'Одна вища за вас. Вона для когось приємного.']],
      ring: { 'ghost:dmg': 0.05 }, cap: ['Lit from Below', 'Світло знизу'], high: [['The Draught Under the Door', 'Протяг з-під дверей'], ['That is how it happens, mostly.', 'Найчастіше так воно й стається.']],
      last: [['Yours Is Over There', 'Ваша он там'], { 'ghost:max': 1, 'ghost:mana': 0.04 }, ['You have never looked. It is the only rule you made.', 'Ви ще не дивилися. Це єдине правило, яке ви вигадали.']] } },
  { id: 'coffinmaker', role: 'ferryman', name: ['Coffinmaker', 'Трунар'], look: ['#9a7b5b', 'leaf', 'shield'], lead: ['def_pct', 'hp_pct'],
    desc: ['You never have to ask people their size. It makes them nervous.', 'Ви ніколи не питаєте людей про розмір. Вони й так нервують.'],
    skills: [
      ['Just Your Size', 'Саме ваш розмір', P, 'physical', 'You had it ready. You have had it ready for years.', 'Вона вже готова. Давно вже готова.', { mult: 1.5, weak: [0.2, 3] }],
      ['Try the Lid', 'Приміряти віко', S, 'physical', 'It is quiet in there. You stay a little longer than you need to.', 'Там тихо. Ви лежите трохи довше, ніж треба.', { guard: true, shield: 0.18 }],
      ['Four Nails', 'Чотири цвяхи', P, 'physical', 'The fifth is for the picture.', 'П\'ятий для портрета.', { mult: 0.5, hits: 4, fx: { coin: 1 } }],
      ['Solid Oak', 'Масив дуба', P, 'physical', 'They do not make them like this any more. You do.', 'Таких більше не роблять. Крім вас.', { mult: 1.8, stun: true, shield: 0.1 }],
    ],
    masteries: [['Measures Twice', 'Міряє двічі', { def_pct: 0.1, hp_pct: 0.05 }], ['Sawdust in the Beard', 'Тирса в бороді', { hp_pct: 0.1, thorns: 0.08 }]],
    crown: { fork: [['Lined with Velvet', 'Оббита оксамитом'], { 'ghost:shield': 0.07 }, ['Lined with Lead', 'Оббита свинцем'], { 'ghost:heal': 0.06 }],
      grow: [['Boxes Sold', 'Продані скрині'], { def_pct: 0.08 }, 'long', 120, 10, ['No complaints. You are proud of that every time.', 'Жодної скарги. Щоразу приємно.']],
      ring: { 'ghost:shield': 0.03 }, cap: ['Built to Last', 'На віки'], high: [['One Was Returned', 'Одну повернули'], ['It was too small. You have made him sit since then.', 'Була замала. Відтоді він у вас сидить.']],
      last: [['Room for Two', 'Місця на двох'], { 'ghost:shield': 0.06, 'coin:start': 1 }, ['It was meant kindly.', 'Це було від щирого серця.']] } },
];

export const ANSWERS = [
  { id: 'nobody_home', name: ['Nobody Home', 'Нікого немає'], when: ['a blow wounds you', null], what: ['You strike back for 60% of your attack, and a shield worth 6% of your health goes up.', 'Ви б\'єте у відповідь на 60% вашої атаки, і здіймається щит у 6% здоров\'я.'],
    line: ['The blow lands on somebody who is not there.', 'Удар влучає в того, кого там немає.'], trig: ['hit'], level: 12, cd: 4, dtype: 'shadow', fx: { hit: 0.6, shield: 0.06 } },
  { id: 'already_been_there', name: ['Already Been There', 'Уже там бували'], when: ['an announced blow comes', null], what: ['The blow is halved, the foe is left Chilled and you recover 5% of your health.', 'Удар удвічі слабший, ворог лишається у стані «Обмороження», а ви відновлюєте 5% здоров\'я.'],
    line: ['A Deathless has seen that one before, from both sides.', 'Безсмертні таке вже бачили, і з того боку теж.'], trig: ['heavy'], level: 18, cd: 6, dtype: 'frost', fx: { brace: true, heal: 0.05, opens: 'chilled' } },
  { id: 'the_wrong_name', name: ['The Wrong Name', 'Не те ім\'я'], when: ['a blow would kill you', null], what: ['Once a fight: you stay alive with 12% of your health and recover 10% of your mana.', 'Раз на бій: ви лишаєтеся живі з 12% здоров\'я й відновлюєте 10% мани.'],
    line: ['The list says somebody else. It happens.', 'У списку хтось інший. Буває.'], trig: ['death'], level: 24, cd: 999, dtype: 'shadow', fx: { save: 0.12, mana: 0.1 } },
];

export const COMPANION = {
  titles: ['Revenant', 'Ferryman'],
  a: [
    [['Digs It Up Again', 'Знову викопує'], ['+3% to your armor per rank while it fights beside you.', null], 3, 'minor', { h_def_pct: 0.03 }],
    [['Barks at Nothing', 'Гавкає в порожнечу'], ['+4% attack per rank.', null], 3, 'minor', { atk_pct: 0.04 }],
    [['It Was Not Nothing', 'Там не порожньо'], ['+2% to your attack and spell power per rank while it fights beside you.', null], 3, 'minor', { h_atk_pct: 0.02 }],
    [['Lies on the Grave', 'Лежить на могилі'], ['Heals you 0.4% of your max HP every turn, per rank.', null], 2, 'minor', { heal: 0.004 }],
    [['Three Heads Would Help', 'Три голови не завадили б'], ['Every 4th hit deals 60% more.', null], 1, 'notable', { every4: 0.6 }],
    [['Waits until You Get Up', 'Чекає, поки ви встанете'], ['Skill, every 5 turns: waits, wags and heals you for 10%.', 'Уміння, кожні 5 ходів: чекає, виляє хвостом і зцілює вас на 10%.'], 1, 'skill', { sk_deathless_a: 1 }],
    [['Good, and Dead, and Good', 'Хороше, і мертве, і хороше'], ['Keystone: +25% to all its stats.', null], 1, 'key', { all_pct: 0.25 }],
  ],
  b: [
    [['Smells the Water', 'Чує воду'], ['+3% critical chance per rank.', null], 3, 'minor', { crit: 0.03 }],
    [['Sits in the Bow', 'Сидить на носі'], ['Ignores 4% of the foe\'s resistance per rank.', null], 2, 'minor', { pen: 0.04 }],
    [['Shakes Itself Dry', 'Обтрушується'], ['+4% chance to strike twice, per rank.', null], 3, 'minor', { dbl: 0.04 }],
    [['Checks the Tickets', 'Перевіряє квитки'], ['+1% to your critical chance per rank while it fights beside you.', null], 3, 'minor', { h_crit: 0.01 }],
    [['Will Not Leave the Boat', 'Не лишає човна'], ['While you are under 35% HP it deals 30% more damage.', null], 1, 'notable', { rally: 0.3 }],
    [['Fetches the Oar', 'Приносить весло'], ['Skill, every 5 turns: brings the oar at full speed for 200% damage.', 'Уміння, кожні 5 ходів: приносить весло з розгону на 200% шкоди.'], 1, 'skill', { sk_deathless_b: 1 }],
    [['Has Been Across and Back', 'Бувало там і назад'], ['Keystone: +25% to all its stats.', null], 1, 'key', { all_pct: 0.25 }],
  ],
};
export const COMPANION_SKILLS = { cols: 'id, every, kind, mult, n, pct, self_pct, name', rows: [['deathless_a', 5, 'mend', null, null, 0.1, null, 'Waits until You Get Up'], ['deathless_b', 5, 'blow', 2.0, 1, null, null, 'Fetches the Oar']] };
export const MERCENARY = { id: 'graveyard_dog', name: ['Graveyard Dog', 'Цвинтарний Пес'], icon: '🐕', role: 'fighter', dmg_type: 'physical', verb: 'fetches', hp_share: 0.45, atk_share: 0.6, def_share: 0.4, heal_pct: 0, taunt: false, min_level: 13, base_cost: 2900, level_cost: 570,
  blurb: ['It belongs to nobody who is alive. It is very well fed. You have decided not to think about that.', 'Живих хазяїв у нього немає. Пес дуже вгодований. Ви вирішили про це не думати.'], sort: 13 };

// No first task: nobody is taught this. The gravedigger only looks after those who come back from there.
export const TRAINER = { name: ['Old Tolliver', 'Старий Толлівер'], spot: ['The gravedigger\'s hut', 'Хатина гробаря'], at: [13, -4, 8], fac_at: [74, 40, 45], fac: ['A hut behind the last wall. The door is low, so that everybody who comes in has to bow. Tolliver finds it funny.', 'Хатина за останнім муром. Двері низькі, тож кожен, хто заходить, кланяється. Толліверові смішно.'] };

export const WEAPON = { wtype: 'gravespade', prof: 'gravespades', starter: 'borrowed_spade', hands: 2, reach: 2, stun: 0.05, crit: 0.02, speed: 0.95, scale: 'vit', attrs: ['vit', 'str'], req: ['str', 0.9], sort: 26, profSort: 36,
  shop: 'weaponsmith', craft: 'smithing', station: 'melee', recipeSort: 600, inputs: "jsonb_build_object('ingot_' || r.tier, 4, 'plank_' || r.tier, 2)", tierName: ([en, uk]) => [`${en} Spade`, `${uk} заступ`], name: ['Grave Spade', 'Заступ'], profName: ['Grave spades', 'Заступи'],
  blurb: ['Two-handed: a gravedigger\'s spade with a good edge on it. It hits with your Vitality and half of your Strength. +2% critical chance, and one blow in twenty stuns. Reach 2.',
    'Дворучна: лопата гробаря з добрим вістрям. Б\'є вашою Живучістю й половиною Сили. +2% до шансу критичного удару, а кожен двадцятий удар оглушує. Досяжність 2.'],
  profBlurb: ['Grave spades. The Weaponsmith does not know who asked for them.', 'Заступи. Зброяр не знає, хто їх замовив.'],
  starterName: ['Borrowed Spade', 'Позичений заступ'], starterFlavor: ['It was leaning against a stone. The stone has your birthday on it.', 'Стояв, прихилений до каменя. На камені ваш день народження.'],
  tiers: [['Garden', 'Садовий'], ['Village', 'Сільський'], ['Churchyard', 'Цвинтарний'], ['Plague', 'Чумний'], ['Barrow', 'Курганний'], ['Bone-Handled', 'Кістяний'], ['Black Iron', 'Чорний'], ['Moonless', 'Безмісячний'], ['Royal Crypt', 'Королівський'], ['Last', 'Останній']] };
export const SHOP_SORT = 8;
export const HEADGEAR = { id: 'shroud', attrs: ['vit', 'str'], req: ['str', 0.5], recipeSort: 80, tierName: ([en, uk]) => [`${en} Shroud`, `${uk} саван`], tiers: [['Linen', 'Лляний'], ['Homespun', 'Домотканий'], ['Muddy', 'Болотяний'], ['Hemmed', 'Підрублений'], ['Waxed', 'Вощений'], ['Pilgrim', 'Паломницький'], ['Silken', 'Шовковий'], ['Moth-Grey', 'Сірий'], ['Queen\'s', 'Королевин'], ['Empty', 'Порожній']],
  flavor: ['It fits everybody. That is what it is for.', 'Він пасує всім. На те він і є.'] };
export const NAMED = [
  [6, 'common', 'Grandmother\'s Garden Spade', 'Бабусина садова лопата', 'The roses were always the best in the street. Nobody asked.', 'Троянди були найкращі на вулиці. Ніхто не питав чому.', 'briar_hound'],
  [11, 'uncommon', 'Half Past the Funeral', 'Пів на похорон', 'The last owner was late once. He was not late a second time.', 'Попередній власник якось запізнився. Удруге він не запізнився.', 'spore_bat_lanternglade'],
  [16, 'common', 'Turnip Lifter', 'Викопувач ріпи', 'It says so on the handle. The turnips had buttons.', 'Так написано на держаку. Ріпа була з ґудзиками.', 'mushroom_knight_mossring'],
  [21, 'uncommon', 'One for the King', 'Одна для короля', 'He was buried with it. He did not dig himself out with it.', 'Його з нею поховали. Викопувався він не нею.', 'gibbet_crow_kingbarrow'],
  [26, 'common', 'Wet Clay', 'Мокра глина', 'It never comes off. After a while you stop trying.', 'Вона не відмивається. Згодом ви перестаєте пробувати.', 'marsh_leech_drownmist'],
  [31, 'rare', 'What the Monks Planted', 'Що садили ченці', 'It did come up. That was the trouble.', 'І воно зійшло. Отоді й почалося.', 'flagellant_greycloister'],
  [36, 'uncommon', 'Short Work', 'Недовга робота', 'The blade is short. The conversations are shorter.', 'Лезо коротке. Розмови ще коротші.', 'humming_moth_geode_hollow'],
  [42, 'uncommon', 'The Legion\'s Only Spade', 'Єдина лопата легіону', 'Six thousand men and one spade. It has a lot to tell.', 'Шість тисяч людей і одна лопата. Їй є що розповісти.', 'legion_revenant_pale_barrows'],
  [48, 'rare', 'Down to the Sea', 'До самого моря', 'Somebody started in the mountains. He got there.', 'Хтось почав у горах. І таки докопав.', 'cliff_wyvern_sunkcrag'],
  [54, 'uncommon', 'Warm on One Side', 'З одного боку тепла', 'It is not the side in the sun.', 'І це не той бік, що на сонці.', 'sun_mummy_obsidsands'],
  [60, 'rare', 'Frozen Ground', 'Мерзла земля', 'You have to wait for spring, they said. You did not wait.', 'Треба чекати весни, казали вам. Ви не чекали.', 'glacier_hulk_thornrime'],
  [66, 'rare', 'Room for One More', 'Іще на одного', 'There always is. You have looked.', 'Завжди знайдеться. Ви перевіряли.', 'gorehorn_behemoth_gnarl_old_hunt'],
];

/** Effects that exist from this update on (src/lib/whenfx.ts has their words). */
export const NEW_EFFECTS = ['ghost:dmg', 'ghost:max', 'ghost:light', 'ghost:rise', 'ghost:heal', 'ghost:shield', 'ghost:mana', 'breath:start', 'breath:gain', 'scar:dmg', 'scar:max', 'tear:dmg', 'coin:dmg', 'coin:toll', 'coin:heal', 'coin:cap', 'coin:start'];
