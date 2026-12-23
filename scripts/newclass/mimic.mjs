// v0.35.0: the Mimic. Everything about the class that is data, English and Ukrainian side by side.
// Echo = Відлуння, clash = зіткнення, Hunger = Голод, Likeness = Подібність, hide = шкура, Ravener = Пожирач, Doppelganger = Двійник.
import { P, S } from './lib.mjs';

export const CLASS = { id: 'mimic', prefix: 'mm', name: ['Mimic', 'Мімік'] };
/** What `feed` adds, by subclass (class skills name both). */
export const RES = { ravener: ['Hunger', 'Голоду'], doppelganger: ['Likeness', 'Подібності'], class: ['Hunger or Likeness', 'Голоду чи Подібності'] };

// ---- skills of the class: [level, mana, cooldown, tome, gold (null = by level), points]
const C = [[1, 12, 4], [5, 15, 5], [10, 22, 6], [15, 26, 5], [22, 30, 7], [30, 50, 8, true], [38, 55, 9, true], [45, 65, 7, false, 7000, 2], [55, 60, 9, false, 10500, 2], [65, 95, 10, false, 15000, 2]];
export const CLASS_SLOTS = C;
export const CLASS_SKILLS = [
  ['Whipcrack', 'Ляск ланцюга', P, 'physical', 'The chain goes out straight and comes back bent.', 'Ланцюг летить прямо, а повертається кривий.', { mult: 1.6 }],
  ['Shed Skin', 'Скинути шкіру', S, 'physical', 'You leave the torn one on the ground.', 'Подерту ви лишаєте на землі.', { heal: 0.15, shield: 0.1 }],
  ['Chain Pull', 'Ривок ланцюга', P, 'physical', 'It comes closer than it wanted to.', 'Воно підходить ближче, ніж хотіло.', { mult: 1.5, weak: [0.2, 2] }],
  ['Mocking Blows', 'Кривляння', P, 'physical', 'You hit it the way it hit you.', 'Ви б\'єте його так, як воно било вас.', { mult: 0.65, hits: 3, fx: { feed: 1 } }],
  ['Borrowed Strength', 'Позичена сила', S, 'physical', 'It was using it badly anyway.', 'Воно однаково не вміло нею користуватися.', { buff: ['atk', 0.25, 3], mana: 0.1 }],
  ['Every Tooth', 'Усі зуби', P, 'physical', 'None of them are yours.', 'Жоден із них не ваш.', { mult: 0.62, hits: 6 }],
  ['Second Skin', 'Друга шкіра', S, 'physical', 'The one underneath is harder.', 'Та, що під нею, твердіша.', { shield: 0.35, buff: ['ward', 0.15, 3] }],
  ['Chain Coil', 'Ланцюгові кільця', P, 'physical', 'Three turns around, and then you lean back.', 'Три оберти довкола, а тоді ви відхиляєтеся назад.', { mult: 2.7, stun: true }],
  ['Everything You Taught Me', 'Усе, чого ти мене навчив', P, 'physical', 'You list it, blow by blow.', 'Ви перелічуєте все, удар за ударом.', { mult: 3.6, fx: { rewind: 2 } }],
  ['The Shape That Ate Them All', 'Подоба, що з\'їла їх усіх', P, 'physical', 'You let all of them out at once.', 'Ви випускаєте їх усіх одразу.', { mult: 1.55, hits: 4, drain: 0.35 }],
];

// ---- subclasses
export const ROLES = [
  { id: 'ravener', name: ['Ravener', 'Пожирач'], role: ['Devourer', 'Пожирач'],
    blurb: ['You eat what you beat. Hunger grows every turn and with every special move you see, and your next Echo eats all of it: harder hits, and health back. You can also wear hides, the traits of monsters you have beaten.',
      'Ви їсте тих, кого здолали. Голод росте щоходу та з кожним особливим прийомом, який ви бачите, а ваше наступне Відлуння з\'їдає його весь: б\'є сильніше й повертає здоров\'я. Ви також можете носити шкури, тобто риси здоланих монстрів.'],
    effects: { dmg_pct: 0.08, hp_pct: 0.04 }, lead: 'atk_pct',
    drill: [['Bottom of the Bowl', 'Дно миски'], ['Ravener only. More skill damage.', 'Лише для Пожирача. Більше шкоди від умінь.'], 'skill_dmg', 0.03],
    skills: [
      ['Bite Down', 'Вчепитися зубами', P, 'physical', 'You stopped being polite about it.', 'Ви більше не вдаєте ввічливість.', { mult: 1.7, drain: 0.3 }],
      ['Monstrous Growth', 'Потворний ріст', S, 'physical', 'Something under your skin turns over.', 'Щось під вашою шкірою перевертається на інший бік.', { shield: 0.15, buff: ['atk', 0.2, 3] }],
      ['Rend and Swallow', 'Роздерти й проковтнути', P, 'physical', 'You do not chew.', 'Ви не жуєте.', { mult: 1.3, dot: [0.35, 3], fx: { feed: 2 } }],
      ['Open the Jaws', 'Роззявити пащу', P, 'physical', 'Wider. Wider than that.', 'Ширше. Ще ширше.', { mult: 2.0, exec: 0.35, emult: 3.4, drain: 0.2 }],
    ],
    trunk: {
      fork: [['Bigger Jaws', 'Більші щелепи'], { 'hunger:cap': 2 }, ['You measured. They still fit.', 'Ви поміряли. Вони досі влазять.'],
        ['Never Quite Empty', 'Ніколи не порожньо'], { 'hunger:keep': 2 }, ['There is always a little left at the back.', 'Десь у глибині завжди трохи лишається.']],
      combo: [['Table Manners', 'Манери за столом'], { 'combo:heal': 0.03, 'combo:crack': 1 }, ['First you knock. Then you eat.', 'Спершу ви стукаєте. Потім їсте.']],
      curse: [['All Stomach', 'Самий шлунок'], { lifesteal: 0.08, 'any:dmg': 0.10, res_all: -0.12 }, ['You tried medicine once. You ate the jar.', 'Якось ви скуштували ліки. Разом зі слоїком.']] } },
  { id: 'doppelganger', name: ['Doppelganger', 'Двійник'], role: ['Copy', 'Копія'],
    blurb: ['You become the one you fight. Likeness grows every turn and with every special move you see, and makes its blows softer. At full Likeness your next Echo is a perfect copy: harder, and it clashes with any special move. In the ring you repeat a rival\'s last skill.',
      'Ви стаєте тим, з ким б\'єтеся. Подібність росте щоходу та з кожним особливим прийомом, який ви бачите, і пом\'якшує його удари. За повної Подібності ваше наступне Відлуння стає досконалою копією: воно сильніше й стикається з будь-яким особливим прийомом. На арені ви повторюєте останнє вміння суперника.'],
    effects: { dmg_pct: 0.04, dodge: 0.04, tenacity: 0.10 }, lead: 'skill_pct',
    drill: [['Mirror Practice', 'Вправи перед дзеркалом'], ['Doppelganger only. Every cooldown is shorter.', 'Лише для Двійника. Кожне перезаряджання коротше.'], 'cdr', 0.02],
    skills: [
      ['Borrowed Face', 'Позичене обличчя', P, 'physical', 'You look at it until you are it.', 'Ви дивитеся на нього, доки не стаєте ним.', { mult: 1.6, fx: { borrow: 1.15 },
        text: ['Uses the special move the foe is about to make, or the last one it made, as an Echo of your own, 15% stronger. If there is nothing to copy, it hits for 160%. In the ring it repeats your rival\'s last attack skill at 90%.',
          'Використовує особливий прийом, до якого ворог готується, або останній, який він зробив, як ваше власне Відлуння, на 15% сильніше. Якщо копіювати нічого, завдає 160% шкоди. На арені повторює останнє бойове вміння суперника на 90% сили.'] }],
      ['Stolen Voice', 'Викрадений голос', P, 'arcane', 'It opens its mouth. Nothing.', 'Воно розтуляє рота. Нічого.', { mult: 1.3, weak: [0.2, 2], fx: { seal: 2 } }],
      ['Mirror Skin', 'Дзеркальна шкіра', S, 'arcane', 'It can see itself in you, and does not like it.', 'Воно бачить у вас себе, і йому це не до вподоби.', { shield: 0.2, fx: { counter: 0.7 } }],
      ['Wrong Reflection', 'Хибне відображення', P, 'arcane', 'It blinks. You do not.', 'Воно кліпає. Ви ні.', { mult: 1.7, stun: true }],
    ],
    trunk: {
      fork: [['Good Listener', 'Добрий слухач'], { 'likeness:need': 1 }, ['Four things about a person are enough.', 'Досить знати про людину чотири речі.'],
        ['Better Than the Original', 'Краще за оригінал'], { 'likeness:copy': 0.25 }, ['They asked which one was real. You voted.', 'Вони спитали, хто з двох справжній. Ви теж проголосували.']],
      combo: [['Finish Their Sentence', 'Договорити за них'], { 'ans:pow': 0.30, 'combo:mana': 0.03 }, ['They hate that.', 'Вони цього терпіти не можуть.']],
      curse: [['No Mirror Knows You', 'Жодне дзеркало вас не знає'], { skill_pct: 0.24, hp_pct: -0.15 }, ['You looked for a while. It looked for you too.', 'Ви довго шукали. Воно теж шукало вас.']] } },
];
export const ROLE_SLOTS = [[10, 20, 6], [13, 20, 6], [16, 24, 6], [19, 26, 8]];

// ---- masteries: the four of the class, then two in each specialization
export const MASTERIES = [
  ['Many Shapes', 'Багато подоб', { atk_pct: 0.12, skill_pct: 0.1 }],
  ['Borrowed Years', 'Позичені роки', { hp_pct: 0.15, regen: 0.01 }],
  ['No Face of My Own', 'Без власного обличчя', { crit: 0.06, crit_dmg: 0.3, res_all: -0.06 }],
  ['Field Notes', 'Польові нотатки', { xp_pct: 0.1, loot_pct: 0.25, gold_pct: 0.15 }],
];
export const TRUNK_MASTERIES = { first: 'm_many_shapes', m10: 'm_borrowed_years', m15: 'm_no_face_of_my_own', m25: 'm_field_notes', dark: 'm_no_face_of_my_own' };

// ---- specializations: four skills each, because Echoes fill the rest
export const SPEC_SLOTS = [[20, 22, 5], [26, 34, 6], [33, 46, 7], [40, 65, 9, true]];
export const SPECS = [
  // ------------------------------------------------------------------ Ravener
  { id: 'stonehide', role: 'ravener', name: ['Stonehide', 'Кам\'яна шкіра'], look: ['#a9a08c', 'scale', 'shield'], lead: ['def_pct', 'hp_pct'],
    desc: ['You wear the hides of things that do not move. Shields, answered blows, and a body it hurts to hit.', 'Ви носите шкури того, що не рухається. Щити, удари у відповідь і тіло, по якому боляче бити.'],
    skills: [
      ['Set Like Stone', 'Закам\'яніти', S, 'physical', 'You stop moving. It takes them a while to notice.', 'Ви завмираєте. Вони помічають не одразу.', { shield: 0.3, buff: ['ward', 0.1, 3], fx: { feed: 1 } }],
      ['Borrowed Shell', 'Позичений панцир', S, 'physical', 'The last owner was not using it any more.', 'Попередньому власникові він уже ні до чого.', { guard: true, shield: 0.25, fx: { counter: 1.0 } }],
      ['Shoulder of the Mountain', 'Плече гори', P, 'physical', 'It leaned on you. You leaned back.', 'Воно налягло на вас. Ви налягли у відповідь.', { mult: 2.4, stun: true }],
      ['Nothing Gets In', 'Ніщо не пройде', P, 'physical', 'You close. Then you fall on it.', 'Ви замикаєтеся. А тоді падаєте на нього.', { mult: 3.2, shield: 0.3, weak: [0.25, 3] }],
    ],
    masteries: [['Old Rockfall', 'Давній обвал', { def_pct: 0.15, hp_pct: 0.1 }], ['Weathered', 'Обвітрений камінь', { res_all: 0.08, thorns: 0.2 }]],
    crown: { fork: [['Thick Side Out', 'Товстим боком назовні'], { 'shield:taken': -0.10 }, ['Rough Side Out', 'Шорстким боком назовні'], { thorns: 0.35 }],
      grow: [['Layer on Layer', 'Шар на шарі'], { def_pct: 0.14 }, 'blows', 500, 10, ['You have not seen the first one in years.', 'Першого ви не бачили вже багато років.']],
      ring: { 'clash:shield': 0.10 }, cap: ['Living Boulder', 'Живий валун'], high: [['Moss Grows on You', 'На вас росте мох'], ['You let it.', 'Ви не проти.']],
      last: [['Older Than the Hill', 'Старше за пагорб'], { 'turn:shield': 0.02 }, ['The hill asked how old you were. You said it should ask its mother.', 'Пагорб спитав, скільки вам років. Ви сказали йому спитати в матері.']] } },
  { id: 'wyrmblood', role: 'ravener', name: ['Wyrmblood', 'Зміїна кров'], look: ['#ef7a3c', 'flame', 'flame'], lead: ['atk_pct', 'skill_pct'],
    desc: ['Something old and hot woke up in your blood. Fire that keeps burning after you are done.', 'У вашій крові прокинулося щось давнє й гаряче. Вогонь, що горить і тоді, коли ви вже скінчили.'],
    skills: [
      ['Ember Throat', 'Жар у горлі', P, 'fire', 'You clear your throat. The grass catches.', 'Ви прокашлюєтеся. Трава займається.', { mult: 1.3, dot: [0.45, 3] }],
      ['Scales Down', 'Луска донизу', S, 'fire', 'You feel them turn, one row after another.', 'Ви відчуваєте, як вони повертаються, ряд за рядом.', { shield: 0.15, buff: ['atk', 0.25, 3], fx: { feed: 1 } }],
      ['Breath of the Old One', 'Подих Стародавнього', P, 'fire', 'It has been waiting in there since before there were doors.', 'Він чекав там ще відтоді, як не було дверей.', { mult: 0.95, hits: 3 }],
      ['Burn the Sky', 'Спалити небо', P, 'fire', 'For a while there is no night.', 'Якийсь час ночі немає.', { mult: 3.0, dot: [0.6, 4] }],
    ],
    masteries: [['Furnace Belly', 'Жарке черево', { dmg_fire: 0.15, atk_pct: 0.08 }], ['Cold Blood, Hot Head', 'Холодна кров, гаряча голова', { crit: 0.05, crit_dmg: 0.15 }]],
    crown: { fork: [['Slow Smoulder', 'Повільне тління'], { 'dot:turns': 2 }, ['Held Breath', 'Затриманий подих'], { 'single:dmg': 0.14 }],
      grow: [['Old Fire', 'Старий вогонь'], { dmg_fire: 0.12 }, 'wins', 160, 8, ['It was somebody else\'s. You kept it going.', 'Він був чужий. Ви не дали йому згаснути.']],
      ring: { 'dot:dmg': 0.09 }, cap: ['Heart of the Wyrm', 'Серце змія'], high: [['Smoke From the Nose', 'Дим із носа'], ['You tell people it is the cold.', 'Людям ви кажете, що це від холоду.']],
      last: [['The Valley Below', 'Долина внизу'], { 'crit:mana': 0.04 }, ['It looks so small. It looks so dry.', 'Вона така маленька. Вона така суха.']] } },
  { id: 'packlord', role: 'ravener', name: ['Packlord', 'Господар зграї'], look: ['#b59a76', 'paw', 'paw'], lead: ['pet', 'atk_pct'],
    desc: ['You learned to howl, and something howled back. Wolves that hunt at your side.', 'Ви навчилися вити, і щось завило у відповідь. Вовки, що полюють поруч із вами.'],
    skills: [
      ['Call the Runt', 'Покликати найменшого', S, 'physical', 'Small, and very sure of itself.', 'Мале, зате дуже певне себе.', { summon: ['The Runt', 'Найменший'], dot: [0.55, 5] }],
      ['Hunt Together', 'Полювати разом', P, 'physical', 'You go left. Nobody has to say it.', 'Ви йдете ліворуч. Казати про це не треба.', { mult: 1.05, hits: 2, fx: { feed: 1 } }],
      ['The Grey Sisters', 'Сірі сестри', S, 'physical', 'They were here first. They let you lead.', 'Вони були тут раніше. Вони дозволяють вам вести.', { summon: ['Grey Sisters', 'Сірі сестри'], many: true, dot: [0.95, 5] }],
      ['The Whole Pack', 'Уся зграя', P, 'physical', 'You counted nine. There are more.', 'Ви нарахували дев\'ять. Їх більше.', { mult: 0.6, hits: 4, summon: ['Howling Pack', 'Зграя, що виє'], dot: [1.0, 5] }],
    ],
    masteries: [['First to Eat', 'Першим до здобичі', { pet: 0.3, hp_pct: 0.05 }], ['Howl in the Dark', 'Виття в темряві', { pet: 0.15, atk_pct: 0.12 }]],
    crown: { fork: [['Teeth First', 'Зубами вперед'], { 'pet:dmg': 0.12 }, ['Shoulder to Shoulder', 'Плечем до плеча'], { 'pet:taken': -0.09 }],
      grow: [['Pups', 'Вовченята'], { pet: 0.16, hp_pct: 0.02 }, 'wins', 200, 10, ['You do not remember agreeing to this many.', 'Ви не пригадуєте, щоб погоджувалися на стількох.']],
      ring: { 'kill:heal': 0.06 }, cap: ['Alpha', 'Ватаг'], high: [['They Sleep on Your Feet', 'Вони сплять у вас на ногах'], ['You have learned not to move.', 'Ви навчилися не ворушитися.']],
      last: [['One Howl', 'Одне виття'], { 'pet:dmg': 0.08, 'early:dmg': 0.10 }, ['It starts in one throat.', 'Воно починається в одному горлі.']] } },
  { id: 'gorger', role: 'ravener', name: ['Gorger', 'Ненажера'], look: ['#d2504a', 'fang', 'drop'], lead: ['lifesteal', 'hp_pct'],
    desc: ['There is always room. Every blow feeds you, and a wounded foe is only a late dinner.', 'Місце є завжди. Кожен удар вас годує, а поранений ворог це просто пізня вечеря.'],
    skills: [
      ['Second Helping', 'Добавка', P, 'physical', 'You did not ask.', 'Ви не питали дозволу.', { mult: 1.5, drain: 0.4, fx: { feed: 1 } }],
      ['Chew Slowly', 'Жувати повільно', P, 'physical', 'It is better for you. It is worse for it.', 'Для вас так краще. Для нього гірше.', { mult: 0.9, dot: [0.55, 4], heal: 0.1 }],
      ['Unhinge', 'Розчепити щелепи', P, 'physical', 'There is a click, and then there is room.', 'Щось клацає, і стає просторо.', { mult: 2.4, drain: 0.5 }],
      ['Lick the Plate', 'Вилизати тарілку', P, 'physical', 'Waste is a sin.', 'Марнувати гріх.', { mult: 2.9, exec: 0.4, emult: 4.8, drain: 0.4 }],
    ],
    masteries: [['Never Full', 'Завжди бракує', { lifesteal: 0.07, hp_pct: 0.08 }], ['Strong Stomach', 'Міцний шлунок', { tenacity: 0.12, lifesteal: 0.04 }]],
    crown: { fork: [['Big Bites', 'Великими шматками'], { 'drain:more': 0.45 }, ['Clean Bones', 'Чисті кістки'], { 'exec:from': 0.05, 'exec:dmg': 0.12 }],
      grow: [['Wider Belt', 'Ширший пас'], { hp_pct: 0.10 }, 'wins', 300, 10, ['You made the last hole yourself.', 'Останню дірку ви пробили самотужки.']],
      ring: { 'kill:heal': 0.07 }, cap: ['Bottomless', 'Бездонне черево'], high: [['Seconds', 'Друга порція'], ['You did not ask. They did not argue.', 'Ви не питали. Вони не сперечалися.']],
      last: [['The Table Too', 'І стіл теж'], { 'crit:heal': 0.03 }, ['It was oak. It was fine.', 'Дубовий. Нічого так.']] } },
  { id: 'broodmother', role: 'ravener', name: ['Broodmother', 'Праматір'], look: ['#9ccf57', 'drop', 'drop'], lead: ['pet', 'hp_pct'],
    desc: ['You carried them a long way. Venomous young that crawl ahead of you, and burst when they must.', 'Ви довго їх несли. Отруйний виводок, що повзе попереду вас і вибухає, коли треба.'],
    skills: [
      ['Lay the Clutch', 'Відкласти кладку', S, 'poison', 'Warm, and already moving.', 'Тепла, і вже ворушиться.', { summon: ['Hatchlings', 'Вилупки'], many: true, dot: [0.55, 5] }],
      ['Milk of the Mother', 'Материнське молоко', S, 'poison', 'It is not milk. They do not mind.', 'Це не молоко. Вони не проти.', { heal: 0.18, buff: ['atk', 0.15, 3] }],
      ['Hatching Day', 'День вилуплення', P, 'poison', 'All of them, all at once.', 'Усі, і всі разом.', { mult: 2.0, fx: { detonate: 0.8, feed: 1 } }],
      ['They Were Hungry', 'Вони були голодні', P, 'poison', 'You only had to point.', 'Вам досить було показати пальцем.', { mult: 2.2, summon: ['Grown Brood', 'Дорослий виводок'], dot: [1.05, 5] }],
    ],
    masteries: [['Warm Clutch', 'Тепла кладка', { pet: 0.25, dmg_poison: 0.1 }], ['Many Mouths', 'Багато ротів', { pet: 0.2, lifesteal: 0.04 }]],
    crown: { fork: [['Let Them Grow', 'Хай ростуть'], { 'summon:turns': 2 }, ['Let Them Bite', 'Хай кусають'], { 'dot:power': 0.2, 'pet:dmg': 0.06 }],
      grow: [['Shed Skins', 'Скинуті шкірки'], { dmg_poison: 0.12 }, 'long', 60, 6, ['Small ones. You keep them in a tin.', 'Маленькі. Ви тримаєте їх у бляшанці.']],
      ring: { 'pet:dmg': 0.08 }, cap: ['Mother of Many', 'Мати багатьох'], high: [['Every One Has a Name', 'У кожного є ім\'я'], ['You do not mix them up. They do.', 'Ви їх не плутаєте. Вони себе плутають.']],
      last: [['They Come Home', 'Вони вертаються додому'], { 'kill:mana': 0.10, 'pet:dmg': 0.06 }, ['Always hungry. Always all of them.', 'Завжди голодні. Завжди всі.']] } },
  // ------------------------------------------------------------------ Doppelganger
  { id: 'copycat', role: 'doppelganger', name: ['Copycat', 'Наслідувач'], look: ['#d66aa8', 'eye', 'mask'], lead: ['skill_pct', 'crit'],
    desc: ['You do what they did, again and again, and a little better each time. Your Echoes come back sooner.', 'Ви робите те саме, що й вони, знову й знову, і щоразу трохи краще. Ваші Відлуння повертаються швидше.'],
    skills: [
      ['Do That Again', 'Ану ще раз', P, 'arcane', 'You were watching the hands.', 'Ви дивилися на руки.', { mult: 1.4, fx: { rewind: 1 } }],
      ['Quick Study', 'Швидке навчання', S, 'arcane', 'You have it. No, wait. Now you have it.', 'Є. Ні, стривайте. Ось тепер є.', { buff: ['crit', 0.15, 3], fx: { rewind: 2, feed: 1 } }],
      ['Same But Better', 'Те саме, тільки краще', P, 'physical', 'You fixed the part with the elbow.', 'Те місце з ліктем ви виправили.', { mult: 0.65, hits: 4, fx: { feed: 2 } }],
      ['I Was Here First', 'Я тут від початку', P, 'arcane', 'You say it with such confidence.', 'Ви кажете це так упевнено.', { mult: 3.4, fx: { rewind: 3 } }],
    ],
    masteries: [['Quick Fingers', 'Спритні пальці', { skill_pct: 0.2, crit: 0.03 }], ['Good Ear', 'Добрий слух', { skill_pct: 0.12, dodge: 0.04 }]],
    crown: { fork: [['By Heart', 'Напам\'ять'], { 'skill:again': 0.10 }, ['By Ear', 'На слух'], { 'echo:dmg': 0.16 }],
      grow: [['Full Notebook', 'Списаний зошит'], { skill_pct: 0.08 }, 'combos', 120, 8, ['You had to buy a second one.', 'Довелося купити другий.']],
      ring: { 'clash:mana': 0.08 }, cap: ['Perfect Memory', 'Досконала пам\'ять'], high: [['You Did It First', 'Ви зробили це першими'], ['They will not remember it that way.', 'Вони запам\'ятають це інакше.']],
      last: [['Whose Move Was That', 'Чий це був прийом'], { 'skill:again': 0.08 }, ['Yours now.', 'Тепер ваш.']] } },
  { id: 'facestealer', role: 'doppelganger', name: ['Facestealer', 'Крадій облич'], look: ['#c7a2e6', 'petal', 'mask'], lead: ['weaken', 'skill_pct'],
    desc: ['Piece by piece you take who they are, until there is not enough left to hit you with.', 'Шматок за шматком ви забираєте те, ким вони є, доки не лишається чим вас бити.'],
    skills: [
      ['Take the Smile', 'Забрати усмішку', P, 'arcane', 'It looks better on you.', 'Вам вона личить більше.', { mult: 1.4, weak: [0.25, 3] }],
      ['Wear It Well', 'Приміряти на себе', S, 'arcane', 'A little tight around the eyes.', 'Трохи тисне довкола очей.', { shield: 0.2, buff: ['atk', 0.2, 3], fx: { feed: 1 } }],
      ['Take the Name', 'Забрати ім\'я', P, 'arcane', 'Somebody calls it. You turn around.', 'Хтось його кличе. Обертаєтеся ви.', { mult: 2.3, weak: [0.2, 2], fx: { seal: 2 } }],
      ['Nobody Left Inside', 'Усередині нікого', P, 'arcane', 'You knock, to be sure.', 'Ви стукаєте, щоб упевнитися.', { mult: 2.8, exec: 0.35, emult: 4.4, weak: [0.3, 2] }],
    ],
    masteries: [['Borrowed Smile', 'Позичена усмішка', { weaken: 0.1, skill_pct: 0.1 }], ['Drawer of Faces', 'Шухляда облич', { weaken: 0.06, res_all: 0.08 }]],
    crown: { fork: [['Keep the Face', 'Лишити собі обличчя'], { 'weak:turns': 1, 'weak:taken': -0.05 }, ['Keep the Teeth', 'Лишити собі зуби'], { 'weak:dmg': 0.12 }],
      grow: [['Row of Hooks', 'Рядок гачків'], { weaken: 0.06 }, 'close', 30, 6, ['One face on each. The last hook is empty.', 'На кожному обличчя. Останній гачок порожній.']],
      ring: { 'weak:dmg': 0.09 }, cap: ['Nobody You Know', 'Хтось незнайомий'], high: [['Their Mother Waved', 'Їхня мати помахала рукою'], ['You waved back.', 'Ви помахали у відповідь.']],
      last: [['Which Grave Is Yours', 'Котра могила ваша'], { 'first:taken': -0.40, 'weak:taken': -0.06 }, ['You bring flowers to all of them.', 'Ви носите квіти на всі.']] } },
  { id: 'understudy', role: 'doppelganger', name: ['Understudy', 'Дублер'], look: ['#f0c987', 'feather', 'heart'], lead: ['heal_power', 'hp_pct'],
    desc: ['You know everyone\'s part. When somebody in your party falters, you are already standing there.', 'Ви знаєте всі ролі. Коли хтось із вашого загону схибить, ви вже стоїте на його місці.'],
    skills: [
      ['Stand In', 'Вийти на заміну', S, 'arcane', 'Same coat, same walk. Nobody notices.', 'Те саме пальто, та сама хода. Ніхто не помічає.', { shield: 0.18, party: true }],
      ['Whispered Line', 'Підказана репліка', S, 'arcane', 'From the side, without moving your lips.', 'Збоку, не ворушачи губами.', { mana: 0.1, buff: ['atk', 0.15, 3], party: true }],
      ['Take Their Place', 'Стати на їхнє місце', P, 'arcane', 'You step in where the gap was.', 'Ви стаєте туди, де була діра.', { mult: 1.8, heal: 0.18, party: true }],
      ['The Curtain Stays Up', 'Завіса не падає', S, 'arcane', 'As long as one of you can stand, it is still the first act.', 'Доки хоч хтось із вас стоїть, це ще перша дія.', { heal: 0.22, shield: 0.2, buff: ['ward', 0.15, 3], party: true }],
    ],
    masteries: [['Knows Every Part', 'Усі ролі напам\'ять', { heal_power: 0.25, hp_pct: 0.06 }], ['From the Wings', 'З-за лаштунків', { heal_power: 0.15, ally_hp: 0.05 }]],
    crown: { fork: [['Carry Them', 'Нести їх'], { 'heal:shield': 0.30 }, ['Push Them', 'Підштовхнути їх'], { 'bless:dmg': 0.12 }],
      grow: [['Every Role', 'Кожна роль'], { heal_power: 0.12, ally_hp: 0.05 }, 'party', 60, 6, ['You know where everyone should stand.', 'Ви знаєте, де хто має стояти.']],
      ring: { 'bless:taken': -0.08 }, cap: ['Nobody Noticed', 'Ніхто й не помітив'], high: [['The Applause Was for Someone Else', 'Оплески були не вам'], ['You clapped too.', 'Ви теж плескали.']],
      last: [['Ready in the Wings', 'Напоготові за лаштунками'], { 'save:once': 0.25 }, ['Somebody falls. You are already walking.', 'Хтось падає. Ви вже йдете.']] } },
  { id: 'nullblade', role: 'doppelganger', name: ['Nullblade', 'Порожнє лезо'], look: ['#aeb7c4', 'blade', 'sword'], lead: ['pen', 'crit'],
    desc: ['No face, no name, no sound. Cuts that armor does not notice, and silence where the special move should be.', 'Ні обличчя, ні імені, ні звуку. Порізи, яких не помічає обладунок, і тиша там, де мав бути особливий прийом.'],
    skills: [
      ['Clean Cut', 'Чистий розріз', P, 'physical', 'It takes a moment to come apart.', 'Воно розпадається не одразу.', { mult: 1.5, fx: { pierce: 1 } }],
      ['Say Nothing', 'Ні слова', P, 'physical', 'You put a finger where its voice was.', 'Ви кладете палець туди, де був його голос.', { mult: 1.7, fx: { seal: 2, feed: 1 } }],
      ['Edge of Nothing', 'Край нічого', P, 'physical', 'You cannot see the blade from the side. That is the front.', 'Збоку леза не видно. Спереду теж.', { mult: 2.5, fx: { pierce: 1 } }],
      ['The Unnamed Cut', 'Безіменний розріз', P, 'physical', 'The school that taught it does not exist. You checked.', 'Школи, що навчала його, не існує. Ви перевіряли.', { mult: 2.6, crit: true, fx: { pierce: 1 } }],
    ],
    masteries: [['No Sound', 'Ні звуку', { pen: 0.08, crit: 0.04 }], ['No Trace', 'Ні сліду', { pen: 0.05, skill_pct: 0.12 }]],
    crown: { fork: [['One Cut Only', 'Лише один розріз'], { 'single:dmg': 0.14 }, ['Quiet Feet', 'Тихі ноги'], { 'evade:dmg': 0.30, dodge: 0.02 }],
      grow: [['Blank Page', 'Чиста сторінка'], { pen: 0.07 }, 'clean', 30, 6, ['No notes. No name. No blood on the floor.', 'Ні нотаток. Ні імені. Ні крові на підлозі.']],
      ring: { 'crit:mana': 0.03 }, cap: ['Nothing There', 'Там нічого немає'], high: [['They Heard Nothing', 'Вони нічого не чули'], ['That is what they said, the ones who said anything.', 'Так вони казали. Ті, хто ще щось казав.']],
      last: [['Not Even a Shadow', 'Навіть тіні немає'], { 'first:taken': -0.35, 'crit:heal': 0.02 }, ['It left. You did not ask it to stay.', 'Вона пішла. Ви не просили її лишитися.']] } },
  { id: 'echoer', role: 'doppelganger', name: ['Echoer', 'Голос із колодязя'], look: ['#7fd0d8', 'wave', 'wave'], lead: ['skill_pct', 'atk_pct'],
    desc: ['Everything you do happens again, a little later and a little quieter. The foe has to live through it more than once.', 'Усе, що ви робите, стається ще раз, трохи згодом і трохи тихіше. Ворогові доводиться пережити це не раз.'],
    skills: [
      ['Once More, Quieter', 'Ще раз, тихіше', P, 'arcane', 'It hears the blow before it feels it again.', 'Воно чує удар, перш ніж відчути його вдруге.', { mult: 1.3, dot: [0.45, 3] }],
      ['The Long Hall', 'Довга зала', P, 'arcane', 'The sound walks all the way to the end, and turns.', 'Звук доходить до самого кінця й повертає назад.', { mult: 0.6, hits: 3, fx: { mark: [0.12, 3], feed: 1 } }],
      ['Answer From the Well', 'Відповідь із колодязя', P, 'arcane', 'You called down once. This is what came up.', 'Якось ви гукнули вниз. Ось що піднялося.', { mult: 1.8, dot: [0.7, 3] }],
      ['Every Voice at Once', 'Усі голоси разом', P, 'arcane', 'You can pick out your own, if you listen.', 'Якщо дослухатися, можна впізнати й свій.', { mult: 0.55, hits: 5, dot: [0.6, 4] }],
    ],
    masteries: [['Long Corridor', 'Довгий коридор', { dmg_arcane: 0.12, skill_pct: 0.1 }], ['Second Voice', 'Другий голос', { skill_pct: 0.18, mregen: 0.01 }]],
    crown: { fork: [['Near Wall', 'Ближня стіна'], { 'dot:burst': 0.85 }, ['Far Wall', 'Дальня стіна'], { 'dot:turns': 2 }],
      grow: [['Old Cellar', 'Старий льох'], { dmg_arcane: 0.12 }, 'long', 60, 6, ['You shouted into it once. It is still answering.', 'Якось ви гукнули в нього. Він досі відповідає.']],
      ring: { 'dot:dmg': 0.09 }, cap: ['The Voice Remains', 'Голос лишається'], high: [['Who Said That', 'Хто це сказав'], ['You did. On Tuesday.', 'Ви. У вівторок.']],
      last: [['Silence, Then You', 'Тиша, а тоді ви'], { 'fifth:dmg': 0.45 }, ['It always comes back a little different.', 'Воно щоразу повертається трохи інакшим.']] } },
];

// ---- Echoes: the twenty special moves of monsters. id: [move name EN, UK, kind, type, flavour, flavour UK, numbers, mana, cooldown]
export const ECHOES = {
  pierce: ['Piercing blow', 'Пробивний удар', P, 'physical', 'There is armor, and then there is the rest.', 'Є обладунок, а є все інше.', { mult: 1.8, fx: { pierce: 1 } }, 18, 5],
  heavy: ['Crushing blow', 'Нищівний удар', P, 'physical', 'It liked to lift things and put them down. So do you.', 'Воно любило підняти й опустити. Ви теж.', { mult: 2.5 }, 22, 5],
  windup: ['Wind-up', 'Замах', S, 'physical', 'Everyone can see it coming. That is the good part.', 'Усі бачать, що буде. У цьому вся принада.', { buff: ['atk', 1.0, 2], fx: { hold: 1 } }, 16, 6],
  flurry: ['Flurry', 'Шквал', P, 'physical', 'Three of them, before it can count to one.', 'Три, поки воно рахує до одного.', { mult: 0.75, hits: 3 }, 16, 4],
  bleed: ['Rending strike', 'Роздирний удар', P, 'physical', 'You pull on the way out.', 'Витягуючи, ви смикаєте.', { mult: 1.2, dot: [0.4, 3] }, 18, 5],
  burn: ['Searing strike', 'Пекучий удар', P, 'fire', 'The trick is to let go in time.', 'Головне вчасно відпустити.', { mult: 1.1, dot: [0.45, 3] }, 20, 5],
  poison: ['Venom', 'Отрута', P, 'poison', 'It tasted bad. You kept some.', 'На смак було гидко. Трохи ви лишили.', { mult: 0.9, dot: [0.35, 4] }, 18, 5],
  sunder: ['Sunder', 'Розлам', P, 'physical', 'Find the seam. There is always a seam.', 'Знайдіть шов. Шов є завжди.', { mult: 1.5, fx: { mark: [0.12, 3] } }, 20, 6],
  drain: ['Draining bite', 'Виснажливий укус', P, 'shadow', 'You are only taking back what it took from somebody.', 'Ви лише повертаєте те, що воно в когось забрало.', { mult: 1.6, drain: 0.6 }, 22, 6],
  mend: ['Lick wounds', 'Зализати рани', S, 'physical', 'Not pretty. It works.', 'Негарно. Зате діє.', { heal: 0.22 }, 20, 7],
  enfeeble: ['Chilling roar', 'Крижаний рик', P, 'frost', 'The cold comes from somewhere under your ribs.', 'Холод іде звідкись з-під ваших ребер.', { mult: 0.8, weak: [0.3, 3] }, 18, 6],
  barrier: ['Barrier', 'Бар\'єр', S, 'physical', 'You saw how it stood. You stand like that.', 'Ви бачили, як воно стояло. Ви стоїте так само.', { shield: 0.3 }, 20, 6],
  mana_burn: ['Mana burn', 'Спалення мани', P, 'arcane', 'It burns blue, and it is not your blue.', 'Горить синім, і це не ваша синь.', { mult: 1.1, mana: 0.25 }, 0, 6],
  silence: ['Sealing shriek', 'Запечатувальний вереск', P, 'arcane', 'You had to bite your own tongue to learn it.', 'Щоб навчитися, довелося прикусити власний язик.', { mult: 1.0, fx: { seal: 2 } }, 20, 7],
  daze: ['Stunning blow', 'Приголомшливий удар', P, 'physical', 'Right between the eyes. If it has eyes.', 'Просто між очі. Якщо в нього є очі.', { mult: 1.3, stun: true }, 24, 7],
  counter: ['Counter stance', 'Контрстійка', S, 'physical', 'Go on. Your turn.', 'Ну ж бо. Твоя черга.', { shield: 0.08, fx: { counter: 1.5 } }, 20, 6],
  hex: ['Hex', 'Прокляття', P, 'arcane', 'You say its name the way it said yours.', 'Ви вимовляєте його ім\'я так, як воно вимовило ваше.', { mult: 1.0, fx: { mark: [0.2, 3] } }, 22, 6],
  steal: ['Snatch', 'Вихопити', P, 'physical', 'Only the good parts.', 'Лише найкраще.', { mult: 1.2, weak: [0.15, 3], buff: ['atk', 0.15, 3] }, 20, 6],
  guard: ['Guard', 'Оборона', S, 'physical', 'You learned to wait from something that was better at it.', 'Чекати вас навчило те, що вміло це краще.', { guard: true, shield: 0.12 }, 12, 5],
  rally: ['Rally', 'Збір сил', S, 'physical', 'You shout. Something in you answers.', 'Ви кричите. Щось у вас відгукується.', { heal: 0.1, buff: ['atk', 0.2, 3], fx: { cleanse: 1 } }, 22, 7],
};
/** The move every new Mimic is taught by the trainer: monsters use it from level 2 on, so the first clash comes early. */
export const FIRST_ECHO = 'pierce';

// ---- great Echoes: the last guardian of each of the 60 dungeons. [dungeon, move, type, EN, UK, flavour, flavour UK]
export const GREAT = [
  ['gnawed_deep', 'sunder', 'physical', 'Gnawed Through', 'Прогризено наскрізь', 'She starts with the door. Then the wall. Then you.', 'Вона починає з дверей. Тоді стіна. Тоді ви.'],
  ['rootmaw_warren', 'bleed', 'physical', 'Old Gnaw\'s Patience', 'Терпіння Старого Гриза', 'He has been at the same bone for forty years.', 'Він гризе ту саму кістку вже сорок років.'],
  ['drowned_stair', 'enfeeble', 'frost', 'Last Order Under Water', 'Останній наказ під водою', 'Nobody heard it. Everybody obeyed.', 'Ніхто його не почув. Усі виконали.'],
  ['thousand_burrows', 'heavy', 'fire', 'Mouth of the Hill', 'Паща пагорба', 'The hill opens. The hill closes.', 'Пагорб розтуляється. Пагорб стуляється.'],
  ['hollow_stair', 'mend', 'frost', 'Not Buried Yet', 'Ще не поховано', 'You get up. It is a habit by now.', 'Ви встаєте. Це вже звичка.'],
  ['gullet_of_the_tide', 'drain', 'frost', 'Brine Kiss', 'Солоний поцілунок', 'Salt first. Then everything else.', 'Спершу сіль. Тоді все інше.'],
  ['buried_archive', 'silence', 'frost', 'Quiet in the Reading Room', 'Тиша в читальні', 'One finger to the lips. It has worked for nine hundred years.', 'Палець до вуст. Діє вже дев\'ятсот років.'],
  ['cinder_stair', 'burn', 'fire', 'Unfinished Work', 'Незавершена робота', 'The forge was left lit. Somebody meant to come back.', 'Горно лишили запаленим. Хтось збирався повернутися.'],
  ['brine_vaults', 'barrier', 'frost', 'The Tide That Stays', 'Приплив, що лишається', 'It came in once, and it liked it here.', 'Раз прийшов, і йому тут сподобалося.'],
  ['deepvein_delve', 'steal', 'shadow', 'Fingers in the Ore', 'Пальці в руді', 'It takes what it likes. It likes everything.', 'Воно бере, що до вподоби. До вподоби йому все.'],
  ['vault_of_the_ninth_legion', 'rally', 'fire', 'The Ninth Stands', 'Дев\'ятий стоїть', 'A flag goes up. Nobody alive is holding it.', 'Здіймається прапор. З живих його ніхто не тримає.'],
  ['sporefall_hollows', 'flurry', 'poison', 'The King\'s Thousand', 'Королівська тисяча', 'He does not bite. He gives orders.', 'Він не кусає. Він віддає накази.'],
  ['rime_stair', 'windup', 'frost', 'The Long Winter', 'Довга зима', 'First the quiet. Then the door comes in.', 'Спершу тиша. Тоді влітають двері.'],
  ['barrow_of_the_nine_lamps', 'daze', 'shadow', 'The Ninth Lamp', 'Дев\'ята лампа', 'When it goes out, so do they.', 'Коли гасне вона, гаснуть і вони.'],
  ['ashmaw_foundry', 'counter', 'fire', 'Slag Skin', 'Шлакова шкіра', 'Touch it. He never minded.', 'Торкніться. Він ніколи не був проти.'],
  ['wreckers_grotto', 'bleed', 'lightning', 'Wreckers\' Hook', 'Гак берегових розбійників', 'It has pulled in better ships than this.', 'Він витягав і кращі кораблі.'],
  ['sunken_colonnade', 'hex', 'arcane', 'Struck From the Record', 'Викреслено зі списків', 'One line of ink, and it was never here.', 'Одна риска чорнилом, і його тут ніколи не було.'],
  ['blackdamp_workings', 'sunder', 'shadow', 'Eat the Armor', 'З\'їсти обладунок', 'Iron first. The soft part is for later.', 'Спершу залізо. М\'яке на потім.'],
  ['forsaken_lode', 'heavy', 'physical', 'End of the Shift', 'Кінець зміни', 'A bell rings, and something comes down.', 'Дзвонить дзвін, і щось падає згори.'],
  ['quiet_vaults', 'guard', 'shadow', 'Keeper of the Key', 'Хранитель ключа', 'He never lost one. He never opened one either.', 'Він жодного не загубив. І жодним нічого не відчинив.'],
  ['brood_tunnels', 'poison', 'poison', 'Breathe In', 'Вдихніть', 'It is already too late to hold it.', 'Затримувати подих уже пізно.'],
  ['weeping_catacombs', 'enfeeble', 'shadow', 'Weep for Me', 'Плач за мною', 'It is sorry now. It does not know what for.', 'Йому вже шкода. Чого саме, воно не знає.'],
  ['saint_odrans_undercroft', 'drain', 'shadow', 'Hollow Blessing', 'Порожнє благословення', 'Both hands on the head. Then he takes it back.', 'Обидві долоні на чоло. Потім він забирає його назад.'],
  ['lychfield_barrow', 'pierce', 'physical', 'The King\'s Long Reach', 'Довга рука короля', 'There was armor in the way. There was a crown behind it.', 'На шляху був обладунок. За ним була корона.'],
  ['slag_deeps', 'burn', 'fire', 'Never Put Out', 'Не погасити', 'They tried water. They tried sand. They tried running.', 'Пробували водою. Пробували піском. Пробували тікати.'],
  ['sea_kings_cellar', 'daze', 'frost', 'Bell Under the Sea', 'Дзвін під морем', 'You hear it in your teeth.', 'Його чути зубами.'],
  ['halls_of_the_brass_oath', 'counter', 'lightning', 'Objection Noted', 'Заперечення занесено', 'It goes into the book. The book hits back.', 'Його записано до книги. Книга дає здачі.'],
  ['glaciers_gullet', 'flurry', 'frost', 'Icefall', 'Льодоспад', 'First one piece of ice. Then the rest of the mountain.', 'Спершу одна крижина. Тоді решта гори.'],
  ['mothers_larder', 'mend', 'poison', 'Out of the Old Skin', 'Геть зі старої шкіри', 'The wounds stay on the floor with it.', 'Рани лишаються на підлозі разом із нею.'],
  ['imperial_undercourt', 'steal', 'arcane', 'Unpaid Balance', 'Неоплачений залишок', 'With interest. He wrote it down somewhere.', 'З відсотками. Він це десь записав.'],
  ['singing_shafts', 'windup', 'physical', 'Three Knocks', 'Три стуки', 'One. Two. Nobody waits for three.', 'Раз. Два. Третього ніхто не чекає.'],
  ['cistern_of_a_thousand_steps', 'mana_burn', 'arcane', 'By Imperial Order', 'З наказу імператора', 'The form is correct. The seal is correct. Hand it over.', 'Бланк правильний. Печатка правильна. Віддавайте.'],
  ['hammerfall_deeps', 'poison', 'poison', 'Blackdamp', 'Чорний газ', 'The lamp goes out first. That is how you know.', 'Першою гасне лампа. Так і дізнаєтеся.'],
  ['shuttered_treasury', 'guard', 'physical', 'Shutters Down', 'Віконниці донизу', 'Nothing gets out. He forgot to ask about in.', 'Назовні нічого не вийде. Про всередину він спитати забув.'],
  ['saltmaw_caves', 'drain', 'frost', 'Low Water', 'Мала вода', 'The sea goes out, and takes its share.', 'Море відходить і забирає свою частку.'],
  ['lampless_galleries', 'hex', 'shadow', 'Fool\'s Vein', 'Жила для дурнів', 'It shone. He dug. It shone.', 'Воно блищало. Він копав. Воно блищало.'],
  ['candleless_crypt', 'silence', 'shadow', 'Behind the Veil', 'За серпанком', 'She lifts it a little. Nobody has finished a sentence after that.', 'Вона ледь його піднімає. Після цього ще ніхто не договорив речення.'],
  ['greeds_end_mine', 'rally', 'physical', 'The King Digs Tonight', 'Цієї ночі король копає', 'Every pick in the dark goes up at once.', 'У темряві разом здіймаються всі кайла.'],
  ['sundered_seam', 'heavy', 'physical', 'All of the Mountain', 'Уся гора', 'You borrowed it. Put it down carefully. Or not.', 'Ви її позичили. Поставте обережно. Або ні.'],
  ['kelp_cathedral', 'barrier', 'frost', 'Mother of Pearl', 'Перламутр', 'Layer on layer, around the thing that hurt.', 'Шар за шаром, довкола того, що боліло.'],
  ['vaults_of_the_last_vigil', 'pierce', 'shadow', 'Measured for the Box', 'Мірка на труну', 'One look. He is never wrong about the length.', 'Один погляд. З довжиною він ніколи не помиляється.'],
  ['korrins_folly', 'bleed', 'physical', 'Gallows Pick', 'Шибеничне кайло', 'It was made for rock. It was used for other things.', 'Його робили для каменю. Уживали для іншого.'],
  ['crawling_dark', 'enfeeble', 'poison', 'Hung to Cure', 'Підвісити в\'ялитися', 'It needs a few more weeks. He can wait.', 'Треба ще кілька тижнів. Він почекає.'],
  ['emberwrights_descent', 'burn', 'fire', 'One Good Breath', 'Один добрий подих', 'In through the leather. Out through everything.', 'Вдих крізь шкіру міхів. Видих крізь усе.'],
  ['wardens_deep', 'barrier', 'arcane', 'It Thought of That', 'Воно про це подумало', 'There is a lock on the inside as well.', 'Зсередини теж є замок.'],
  ['hall_of_tally', 'flurry', 'lightning', 'Seven Goes On', 'Сім працює далі', 'One to Six have stopped. Nobody told Seven.', 'Від Першого до Шостого вже стали. Сьомому ніхто не сказав.'],
  ['thornroot_warren', 'poison', 'poison', 'Under Every Stone', 'Під кожним каменем', 'You lift one. You put it back.', 'Ви піднімаєте один. Ви кладете його назад.'],
  ['lost_mint', 'mana_burn', 'arcane', 'Struck Anew', 'Перекарбовано', 'Your face on it. Somebody else\'s metal.', 'Обличчя на ньому ваше. Метал чужий.'],
  ['silent_hoist', 'hex', 'arcane', 'Come and See', 'Підійдіть і гляньте', 'A small light, a long way down.', 'Маленьке світло, дуже глибоко внизу.'],
  ['proctors_descent', 'sunder', 'arcane', 'Audit', 'Ревізія', 'He takes it apart to see what it cost.', 'Він розбирає його, щоб дізнатися, скільки воно коштувало.'],
  ['mycelial_stair', 'mend', 'arcane', 'Everything Grows Back', 'Усе відростає', 'He is patient, and he is mostly underground.', 'Він терплячий, і здебільшого він під землею.'],
  ['underpick_warrens', 'rally', 'shadow', 'One More Shift', 'Ще одна зміна', 'They were told it was the last. They were told that before.', 'Їм казали, що це остання. Їм і раніше так казали.'],
  ['unsung_tombs', 'guard', 'fire', 'Wax Over the Door', 'Двері під воском', 'By morning you cannot tell where the door was.', 'На ранок і не скажеш, де були двері.'],
  ['oathbound_cellars', 'counter', 'arcane', 'A Promise Is a Promise', 'Обіцянка є обіцянка', 'It was given before there was anyone to hear it.', 'Її дали, коли ще не було кому чути.'],
  ['mourners_descent', 'daze', 'shadow', 'Second Burial', 'Другий похорон', 'The first one did not hold.', 'Перший не втримав.'],
  ['glimmer_pits', 'steal', 'shadow', 'Unstitched', 'Розпорото', 'One thread. The whole coat.', 'Одна нитка. І все пальто.'],
  ['burrowdeep', 'windup', 'poison', 'First One Out', 'Перший назовні', 'Nobody saw the others.', 'Решти ніхто не бачив.'],
  ['barrow_of_cold_hands', 'pierce', 'frost', 'Cold Hands', 'Холодні руки', 'There were six of them once. He carries it alone now.', 'Колись їх було шестеро. Тепер він несе сам.'],
  ['greywick_ossuary', 'mana_burn', 'arcane', 'Still Awake', 'Досі не спить', 'It has not blinked. It would like to know why you did.', 'Воно не кліпнуло. Воно хотіло б знати, чому кліпнули ви.'],
  ['chittering_pits', 'silence', 'arcane', 'The Choir Comes In', 'Вступає хор', 'All at once, and a little too early.', 'Усі разом і трохи зарано.'],
];

// ---- hides: the traits of monsters, worn by a Ravener. [trait, trait EN, UK, what EN, UK, effects, flavour, UK]
export const HIDES = [
  ['shell', 'Shell', 'Панцир', { 'start:shield': 0.14 }, 'You start behind it. So did it.', 'Ви починаєте за ним. Воно теж так починало.'],
  ['coward', 'Coward', 'Боягуз', { 'low:shield': 0.18 }, 'It ran. You learned when.', 'Воно тікало. Ви навчилися, коли саме.'],
  ['phasing', 'Phasing', 'Зсув фази', { 'first:taken': -0.6 }, 'You are not quite here yet.', 'Вас тут іще не зовсім.'],
  ['frenzy', 'Frenzy', 'Шал', { 'hurt:dmg': 0.28 }, 'It hurts. Good.', 'Болить. Добре.'],
  ['caller', 'Caller', 'Закликач', { pet: 0.12, 'ally:dmg': 0.04 }, 'You shout in a voice that is not yours. They come anyway.', 'Ви кричите чужим голосом. Вони однаково приходять.'],
  ['thorns', 'Thorned hide', 'Колюча шкура', { thorns: 0.25 }, 'Nobody hugs you now.', 'Тепер вас ніхто не обіймає.'],
  ['pack_leader', 'Pack leader', 'Ватажок зграї', { 'ally:dmg': 0.05, hp_pct: 0.05 }, 'You walk in front. Nobody asked you to stop.', 'Ви йдете попереду. Ніхто не просив вас зупинитися.'],
  ['martyr', 'Death burst', 'Передсмертний вибух', { 'save:once': 0.25 }, 'You were going to burst. You changed your mind.', 'Ви збиралися вибухнути. Ви передумали.'],
  ['tenacity', 'Tenacity', 'Стійкість', { tenacity: 0.2, def_pct: 0.06 }, 'You have been hit by worse. You wear it.', 'Вас били й сильніше. Тепер ви це носите.'],
  ['evasive', 'Evasive', 'Невловимий', { dodge: 0.06 }, 'It was never where they thought. Neither are you.', 'Воно ніколи не було там, де думали. Ви теж.'],
  ['splitter', 'Splitter', 'Розщеплювач', { double_strike: 0.12 }, 'For a moment there are two of you. Both of them hit.', 'На мить вас двоє. Б\'ють обоє.'],
  ['unbreakable', 'Unbreakable', 'Незламність', { 'any:taken': -0.08 }, 'It would not break. It wore out in the end. You will not.', 'Воно не ламалося. Урешті зносилося. Ви не зноситеся.'],
  ['regrowth', 'Regrowth', 'Відростання', { regen: 0.014 }, 'You leave a scar, and in the morning it is gone.', 'Лишається шрам, а на ранок його нема.'],
  ['devour', 'Devour', 'Пожерти', { lifesteal: 0.06 }, 'It eats when you do.', 'Воно їсть, коли їсте ви.'],
  ['hoarder', 'Hoarder', 'Скнара', { gold_pct: 0.25, loot_pct: 0.12 }, 'It has pockets. You did not expect pockets.', 'У ній є кишені. Кишень ви не чекали.'],
  ['adaptive', 'Adaptive hide', 'Пристосовна шкура', { res_all: 0.09 }, 'It remembers fire. It remembers frost. It remembers you.', 'Вона пам\'ятає вогонь. Вона пам\'ятає холод. Вона пам\'ятає вас.'],
  ['retribution', 'Retribution', 'Відплата', { 'ans:pow': 0.3 }, 'It keeps a list.', 'Вона веде список.'],
  ['enrage', 'Enrage', 'Лють', { 'ramp:dmg': 0.02 }, 'It gets worse the longer you wait.', 'Що довше ви чекаєте, то гірше.'],
];

export const ANSWERS = [
  { id: 'same_to_you', name: ['Same to You', 'Навзаєм'], when: ['a blow wounds you', null], what: ['You strike back for 65% of your attack and your skills are ready one turn sooner.', 'Ви б\'єте у відповідь на 65% вашої атаки, а ваші вміння готові на хід раніше.'],
    line: ['Same place. Same way. A little harder.', 'Туди само. Так само. Трохи сильніше.'], trig: ['hit'], level: 12, cd: 4, dtype: 'physical', fx: { hit: 0.65, cds: 1 } },
  { id: 'seen_it_before', name: ['Seen It Before', 'Це ми вже бачили'], when: ['an announced blow comes', null], what: ['The blow is halved, a shield worth 12% of your health goes up and the foe is left Marked.', 'Удар удвічі слабший, здіймається щит у 12% вашого здоров\'я, а ворог отримує Мітку.'],
    line: ['The ending was known, so nobody stood there.', 'Кінець був відомий, тож там уже ніхто не стояв.'], trig: ['heavy'], level: 18, cd: 6, dtype: 'physical', fx: { brace: true, shield: 0.12, opens: 'marked' } },
  { id: 'play_dead', name: ['Play Dead', 'Прикинутися мертвим'], when: ['a blow would kill you', null], what: ['You stay on your feet with 10% health and a shield worth 25%. Once a fight.', 'Ви лишаєтеся на ногах із 10% здоров\'я та щитом у 25%. Раз за бій.'],
    line: ['It was a very good death. Practice helps.', 'Смерть вийшла дуже гарна. Тренування допомогли.'], trig: ['death'], level: 24, cd: 999, dtype: 'physical', fx: { save: 0.1, shield: 0.25 } },
];

export const COMPANION = {
  titles: ['Ravener', 'Doppelganger'],
  a: [ // branch "class"
    [['Same Step', 'Крок у крок'], ['+2% to your attack and spell power per rank while it fights beside you.', null], 3, 'minor', { h_atk_pct: 0.02 }],
    [['Borrowed Hide', 'Позичена шкура'], ['+3% to your armor per rank while it fights beside you.', null], 3, 'minor', { h_def_pct: 0.03 }],
    [['Bared Teeth', 'Вишкірені зуби'], ['+4% attack per rank.', null], 3, 'minor', { atk_pct: 0.04 }],
    [['Smells the Wound', 'Чує рану'], ['While you are under 35% HP it deals 30% more damage.', null], 1, 'notable', { rally: 0.3 }],
    [['Shared Meal', 'Спільна трапеза'], ['Heals you 0.4% of your max HP every turn, per rank.', null], 2, 'minor', { heal: 0.004 }],
    [['Second Mouth', 'Другий рот'], ['Skill, every 5 turns: a bite for 170% damage that heals you 5%.', 'Уміння, кожні 5 ходів: укус на 170% шкоди, що зцілює вас на 5%.'], 1, 'skill', { sk_mimic_a: 1 }],
    [['Twice the Animal', 'Удвічі більший звір'], ['Keystone: +25% to all its stats.', null], 1, 'key', { all_pct: 0.25 }],
  ],
  b: [ // branch "class2"
    [['Your Walk', 'Ваша хода'], ['+3% critical chance per rank.', null], 3, 'minor', { crit: 0.03 }],
    [['Your Voice', 'Ваш голос'], ['+4% chance to strike twice, per rank.', null], 3, 'minor', { dbl: 0.04 }],
    [['Your Eyes', 'Ваші очі'], ['+1% to your critical chance per rank while it fights beside you.', null], 3, 'minor', { h_crit: 0.01 }],
    [['Every Fourth One Is Real', 'Кожен четвертий справжній'], ['Every 4th hit deals 60% more.', null], 1, 'notable', { every4: 0.6 }],
    [['Knows Where It Hurts', 'Знає, де болить'], ['Ignores 4% of the foe\'s resistance per rank.', null], 2, 'minor', { pen: 0.04 }],
    [['Stolen Trick', 'Украдений фокус'], ['Skill, every 4 turns: does what the foe did last, for 180% damage.', 'Уміння, кожні 4 ходи: повторює останнє, що зробив ворог, на 180% шкоди.'], 1, 'skill', { sk_mimic_b: 1 }],
    [['Nobody Can Tell', 'Ніхто не відрізнить'], ['Keystone: +25% to all its stats.', null], 1, 'key', { all_pct: 0.25 }],
  ],
};
export const MERCENARY = { id: 'masked_stranger', name: ['Masked Stranger', 'Незнайомець у масці'], icon: '🎭', role: 'archer', dmg_type: 'physical', verb: 'strikes', hp_share: 0.42, atk_share: 0.42, def_share: 0.3, heal_pct: 0, taunt: false, min_level: 5, base_cost: 1250, level_cost: 330,
  blurb: ['Never says a name, never takes the mask off, and fights exactly like whoever is standing opposite.', 'Ніколи не називає імені, ніколи не знімає маски й б\'ється точнісінько так, як той, хто навпроти.'], sort: 13 };

export const TRAINER = { name: ['Tamsin Twice', 'Тамсін Двічі'], spot: ['Mimic trainer', 'Наставник міміків'], at: [6, 0, 1], fac_at: [25, 80, 38], fac: ['A Mimic who was somebody else last week. The lessons are good either way.', 'Мімік, що минулого тижня був кимось іншим. Уроки добрі в обох випадках.'],
  quest: { kind: 'zone', target: 'mossy_hollow', need: 3, title: ['The Borrowed Trick', 'Позичений фокус'], intro: ['Anybody can win a fight. I want you to watch one. Go to Mossy Hollow, win three, and look at how they do it: where the weight goes, what the feet do before the teeth. Then come back and do it to me.',
    'Перемогти в бою може будь-хто. Я хочу, щоб ви його роздивилися. Ідіть до Мохової Улоговини, переможіть тричі й придивіться, як вони це роблять: куди йде вага, що роблять ноги перед зубами. А тоді вертайтеся й зробіть це зі мною.'] } };

export const WEAPON = { wtype: 'chain', prof: 'chains', starter: 'dock_chain', hands: 2, reach: 3, crit: 0.03, dodge: 0.02, brace: 0.4, scale: 'agi', attrs: ['agi', 'vit'], sort: 19, profSort: 28,
  shop: 'weaponsmith', craft: 'smithing', station: 'melee', recipeSort: 980, inputs: "jsonb_build_object('ingot_' || r.tier, 2, 'leather_' || r.tier, 1)", tierName: ([en, uk]) => [`${en} Chain Blade`, `${uk} ланцюгове лезо`], name: ['Chain blade', 'Ланцюгове лезо'], profName: ['Chain blades', 'Ланцюгові леза'],
  blurb: ['Two-handed. A blade on a chain: it hits with Agility from 3 steps, +3% crit, +2% dodge. Brace: a foe that steps closer inside your reach takes a free strike at 40%.', 'Дворучне. Лезо на ланцюгу: б\'є Спритністю з 3 кроків, +3% до крит. удару, +2% до ухилення. Відсіч: ворог, що підступає ближче в межах вашої досяжності, отримує безкоштовний удар на 40%.'],
  profBlurb: ['Blades on a chain, for the Mimic.', 'Леза на ланцюгу, для Міміка.'],
  starterName: ['Dock Chain', 'Портовий ланцюг'], starterFlavor: ['A hook, a chain and an idea.', 'Гак, ланцюг і задум.'],
  tiers: [['Bronze', 'Бронзове'], ['Iron', 'Залізне'], ['Steel', 'Сталеве'], ['Fenforged', 'Болотоковане'], ['Ashsteel', 'Попелосталеве'], ['Stormsteel', 'Грозосталеве'], ['Thornsteel', 'Терносталеве'], ['Duskiron', 'Сутінкове'], ['Skyforged', 'Небосталеве'], ['Heartstone', 'Серцекам\'яне']],
  flavor: 'Market-made. Plain, honest work.' };
export const SHOP_SORT = 1;
export const HEADGEAR = { id: 'mask', attrs: ['agi', 'vit'], recipeSort: 20, tierName: ([en, uk]) => [`${en} Mask`, `Маска ${uk}`], tiers: [['Fox', 'лисиці'], ['Badger', 'борсука'], ['Boar', 'вепра'], ['Wolf', 'вовка'], ['Bear', 'ведмедя'], ['Harpy', 'гарпії'], ['Wyvern', 'віверни'], ['Basilisk', 'василіска'], ['Griffon', 'грифона'], ['Wyrm', 'змія']],
  flavor: ['Somebody else\'s face, in good leather.', 'Чуже обличчя з доброї шкіри.'] };
// named chain blades: [level, rarity, monster that carries it is chosen by the builder, EN, UK, flavour, UK]
export const NAMED = [
  [6, 'common', 'Rat-Catcher\'s Line', 'Щуроловова снасть', 'Nine small hooks. The ninth is for the rat that knows about the other eight.', 'Дев\'ять малих гачків. Дев\'ятий для щура, що знає про решту вісім.', 'slipway_rat'],
  [11, 'uncommon', 'Ferryman\'s Hook', 'Перевізників гак', 'It has pulled in boats, nets and one bishop.', 'Він витягав човни, сіті й одного єпископа.', 'drowned_deckhand'],
  [16, 'common', 'Kennel Chain', 'Псарний ланцюг', 'Whatever was on the other end is not there now.', 'Того, що було на другому кінці, там уже немає.', 'stray_hound_marlford'],
  [26, 'uncommon', 'Bell Rope and Clapper', 'Мотузка й серце дзвону', 'It still wants to ring.', 'Воно досі хоче дзвонити.', 'bell_wraith_brine_drownings'],
  [21, 'common', 'Grave Robber\'s Swing', 'Розмах могильного злодія', 'Good for locks. Good for whoever locked them.', 'Добре на замки. Добре й на тих, хто їх замкнув.', 'battlefield_ghoul_grey_battlefields'],
  [31, 'rare', 'The Leash', 'Повідець', 'Hold the handle end. It is important to hold the handle end.', 'Тримайте за руків\'я. Дуже важливо тримати саме за руків\'я.', 'white_drake_kald_glaciers'],
  [36, 'uncommon', 'Anchor\'s Little Brother', 'Менший брат якоря', 'It dreams of the sea floor.', 'Йому сниться морське дно.', 'trench_crab_weepdeep'],
  [42, 'uncommon', 'Drawbridge Links', 'Ланки звідного мосту', 'The bridge is still up. Nobody can get it down now.', 'Міст досі піднятий. Опустити його вже нічим.', 'legion_revenant_hollowvia'],
  [48, 'rare', 'Twice-Broken Chain', 'Двічі розірваний ланцюг', 'Both times by the same prisoner.', 'Обидва рази тим самим в\'язнем.', 'hollow_knight_old_mistlands'],
  [54, 'uncommon', 'Censer of Knives', 'Кадило з ножів', 'It smells of incense and of something else.', 'Пахне ладаном і чимось іще.', 'forgebound_thrall_kesh_fire_pits'],
  [60, 'rare', 'Wyrm Tether', 'Зміїна прив\'язь', 'The peg is still in the ground. The rope is here. You do the sums.', 'Кілок досі в землі. Прив\'язь тут. Далі рахуйте самі.', 'obsidian_drake_khar_slag_fields'],
  [66, 'rare', 'The Long Goodbye', 'Довге прощання', 'It comes back. They do not.', 'Воно повертається. Вони ні.', 'thorn_crowned_wraith_first_grey_halls'],
];

/** Effects that exist from this update on (src/lib/whenfx.ts has their words). */
export const NEW_EFFECTS = ['echo:dmg', 'clash:heal', 'clash:mana', 'clash:shield', 'hunger:cap', 'hunger:keep', 'likeness:need', 'likeness:copy'];
/** The first steps of the shared tree beside the Mimic's crest: Agility, not Intellect. */
export const WEB_TRAVEL = ['w_p8', 'w_p9', 'w_p10'].map((id) => [id, { a_agi: 4 }, 'Agility']);
export const COMPANION_SKILLS = { cols: 'id, every, kind, mult, n, pct, self_pct, name', rows: [['mimic_a', 5, 'drain', 1.7, 1, 0.05, null, 'Second Mouth'], ['mimic_b', 4, 'blow', 1.8, 1, null, null, 'Stolen Trick']] };
