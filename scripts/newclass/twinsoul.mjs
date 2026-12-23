// v0.35.3: the Twinsoul. Everything about the class that is data, English and Ukrainian side by side.
// soul = душа, the Day = День, the Night = Ніч, Rest = Спочинок, Grudge = Образа, to change places = помінятися місцями,
// the one inside = душа всередині, Side by Side = пліч-о-пліч, twinblade = двоклинок, Kindred = Злагода, Riven = Розбрат.
// A skill with fx.soul 'd' or 'n' belongs to the Day or to the Night; without it both of them can do it.
import { P, S } from './lib.mjs';

export const CLASS = { id: 'twinsoul', prefix: 'tw', name: ['Twinsoul', null] };
const R = ['Rest', 'Спочинку'], G = ['Grudge', 'Образи'];
export const RES = { kindred: R, riven: G, class: ['Rest or Grudge', 'Спочинку чи Образи'] };
const d = (fx = {}) => ({ soul: 'd', ...fx }), n = (fx = {}) => ({ soul: 'n', ...fx });

// ---- skills of the class: [level, mana, cooldown, tome, gold (null = by level), points]
export const CLASS_SLOTS = [[1, 10, 4], [5, 15, 5], [10, 20, 6], [15, 24, 6], [22, 30, 7], [30, 50, 8, true], [38, 45, 9, true], [45, 60, 7, false, 7000, 2], [55, 65, 9, false, 10500, 2], [65, 95, 10, false, 15000, 2]];
export const CLASS_SKILLS = [
  ['Four Hands', 'У чотири руки', P, 'physical', 'You only have two. It feels like more.', 'Рук у вас дві. А здається, що більше.', { mult: 1.5 }],
  ['Good Morning', 'Доброго ранку', P, 'fire', 'You mean it. It is also very bright.', 'Ви щиро. А ще дуже яскраво.', { mult: 1.6, fx: d() }],
  ['Cold Side of the Bed', 'Холодний бік ліжка', P, 'frost', 'Somebody was lying there a minute ago. You do not ask who.', 'Щойно там хтось лежав. Ви не питаєте хто.', { mult: 1.4, weak: [0.2, 3], fx: n() }],
  ['Now You', 'Тепер ти', S, 'arcane', 'You say it at the same time.', 'Ви кажете це одночасно.', { shield: 0.18, fx: { change: 1 } }],
  ['Broad Daylight', 'Серед білого дня', P, 'fire', 'Everybody saw it. Nobody will say so.', 'Усі це бачили. Ніхто не зізнається.', { mult: 1.7, dot: [0.35, 3], fx: d() }],
  ['Lights Out', 'Гасимо світло', P, 'shadow', 'The lamp was your idea. So was this.', 'Лампу придумали ви. Це теж ви.', { mult: 2.0, stun: true, fx: n() }],
  ['Breakfast in Bed', 'Сніданок у ліжко', S, 'arcane', 'You carry it up yourself. There is nobody else to carry it, and nobody else to eat it.', 'Ви самі його й несете. Нести більше нікому, їсти теж.', { heal: 0.24, fx: d({ tend: 0.15, cleanse: 1 }) }],
  ['What You Did Yesterday', 'Що ви робили вчора', P, 'shadow', 'You do not remember. It is all written down, in your own hand.', 'Ви не пам\'ятаєте. Усе записано, і почерк ваш.', { mult: 2.1, fx: n({ chorus: 0.14 }) }],
  ['Two Against One', 'Двоє на одного', P, 'physical', 'It did look like a fair fight.', 'Збоку здавалося, що все чесно.', { mult: 2.0, fx: { twin: 1.0 } }],
  ['Noon at Midnight', 'Полудень опівночі', P, 'arcane', 'For one minute you stand in the same place. Nobody should look.', 'На одну хвилину ви стаєте в тому самому місці. Дивитися не варто.', { mult: 2.3, fx: { twin: 1.4, wake: 2 } }],
];

// ---- what the class carries besides its skills: always at hand, in no slot (scope 'kit')
export const KIT = [
  { id: 'side_by_side', level: 10, role: 'kindred', mana: 0, cd: 8, sk: ['Side by Side', 'Пліч-о-пліч', S, 'arcane', 'There is not much room. You manage.', 'Місця небагато. Ви якось вміщаєтеся.', { fx: { side: 2 },
    text: ['For this turn and the next both of you are out: every skill is open, the damage you take is shared, and after each of your blows the other one strikes too, for 40% of your attack. It takes both of you on your feet, no mana and no turn.', 'Цього й наступного ходу назовні ви обоє: відкриті всі вміння, отримана шкода ділиться навпіл, а після кожного вашого удару б\'є й друга душа, на 40% вашої атаки. Потрібно, щоб обидві стояли на ногах. Не забирає ні мани, ні ходу.'] }] },
  { id: 'say_that_again', level: 10, role: 'riven', mana: 0, cd: 3, sk: ['Say That Again', 'Ану повтори', S, 'shadow', 'You heard it the first time.', 'Ви й першого разу почули.', { fx: { provoke: 3, hp_cost: 0.06 },
    text: ['You say something the other one will not forgive: +3 Grudge at once. It costs you 6% of your max HP, no mana and no turn.', 'Ви кажете те, чого друга душа не пробачить: одразу +3 Образи. Коштує 6% макс. ОЗ, не забирає ні мани, ні ходу.'] }] },
];

// ---- subclasses
export const ROLES = [
  { id: 'kindred', name: ['Kindred', 'Злагода'], role: ['Two as one', 'Двоє як одне'],
    blurb: ['You share the body like a good coat. Whoever has rested comes back stronger, and whoever goes in leaves something warm behind.',
      'Ви ділите тіло, як добрий кожух. Хто відпочине, повертається з новою силою, а хто йде всередину, лишає по собі щось тепле.'],
    effects: { hp_pct: 0.06, heal_pow: 0.12, dmg_pct: 0.04 }, lead: 'hp_pct',
    drill: [['One Blanket', 'Одна ковдра на двох'], ['Kindred only. More health.', 'Лише для Злагоди. Більше здоров\'я.'], 'hp_pct', 0.02],
    skills: [
      ['Left You Some', 'Лишилося й тобі', S, 'arcane', 'It is the good half.', 'Це краща половина.', { heal: 0.14, fx: d({ tend: 0.14 }) }],
      ['Hold My Coat', 'Потримай плащ', P, 'physical', 'It only takes a moment. The foe waits politely.', 'Це лише на мить. Ворог чемно чекає.', { mult: 1.7, fx: { change: 1 } }],
      ['Walking You Home', 'Проведу додому', P, 'frost', 'It is the same home. You still like to be asked.', 'Дім у вас один. Але приємно, коли питають.', { mult: 1.6, shield: 0.12, fx: n() }],
      ['The Same Dream', 'Той самий сон', P, 'arcane', 'You compare it in the morning. There is a goose in both.', 'Уранці ви звіряєтеся. В обох снах є гуска.', { mult: 1.5, fx: { chorus: 0.16 } }],
    ],
    trunk: {
      fork: [['Warm Pillow', 'Тепла подушка'], { 'soul:rest': 0.015 }, ['Somebody was here a moment ago.', 'Щойно тут хтось був.'],
        ['Early Riser', 'Рання пташка'], { 'soul:fresh': 0.3 }, ['Up before the body is.', 'На ногах раніше, ніж саме тіло.']],
      combo: [['Finishing Each Other\'s', 'Договорювати одне за'], { 'combo:shield': 0.03, 'soul:gift': 0.15 }, ['Sentences.', 'Одного.']],
      curse: [['One Heart Between You', 'Одне серце на двох'], { 'soul:day': 0.1, 'soul:night': 0.05, hp_pct: -0.12 }, ['It works for two. You can hear it.', 'Воно працює за двох. Його чути.']] } },
  { id: 'riven', name: ['Riven', 'Розбрат'], role: ['Two at odds', 'Двоє у сварці'],
    blurb: ['One body, and two people who want it. The one inside counts every insult, and when the door opens, it opens hard.',
      'Тіло одне, а охочих двоє. Хто сидить усередині, лічить кожну образу, і коли двері відчиняються, то з гуркотом.'],
    effects: { dmg_pct: 0.1, crit: 0.03, tenacity: 0.04 }, lead: 'atk_pct',
    drill: [['Shouting at a Mirror', 'Кричати на дзеркало'], ['Riven only. More damage.', 'Лише для Розбрату. Більше шкоди.'], 'atk_pct', 0.02],
    skills: [
      ['Red Morning', 'Червоний ранок', P, 'fire', 'You did not sleep well. Somebody made sure of it.', 'Ви погано спали. Хтось про це подбав.', { mult: 1.6, dot: [0.3, 3], fx: d() }],
      ['Get Out of the Way', 'Відійди', P, 'physical', 'You push. You are also the one who falls over.', 'Ви штовхаєте. Падаєте теж ви.', { mult: 1.5, fx: { change: 1 } }],
      ['Left the Plate', 'Тарілка лишилася', S, 'shadow', 'You ate in the dark and did not wash up. It will be noticed.', 'Ви поїли потемки й не помили за собою. Це помітять.', { heal: 0.15, fx: n({ wake: 2 }) }],
      ['Elbow from Inside', 'Ліктем ізсередини', P, 'physical', 'You were not going to hit that hard. You had help.', 'Ви не хотіли бити так сильно. Вам допомогли.', { mult: 1.4, fx: { chorus: 0.16 } }],
    ],
    trunk: {
      fork: [['Keeping Score', 'Рахунок ведеться'], { 'soul:grudge': 0.25 }, ['There is a notebook. There are two notebooks.', 'Є зошит. Є два зошити.'],
        ['Short Fuse', 'Короткий ґніт'], { 'soul:start': 3 }, ['It was a long evening.', 'Вечір був довгий.']],
      combo: [['The Last Word', 'Останнє слово'], { 'combo:mana': 0.03, 'soul:grudge': 0.1 }, ['You both want it. So far nobody has had it.', 'Його хочете ви обоє. Досі нікому не дісталося.']],
      curse: [['Chalk Line on the Floor', 'Крейдяна лінія на підлозі'], { 'soul:alone': 0.35, res_all: -0.10 }, ['This half is yours. The door is in the other half.', 'Ця половина ваша. Двері в іншій.']] } },
];
export const ROLE_SLOTS = [[10, 20, 6], [13, 20, 6], [16, 24, 6], [19, 26, 7]];

// ---- masteries: the four of the class, then two in each specialization
export const MASTERIES = [
  ['Both Good Hands', 'Обидві руки добрі', { atk_pct: 0.12, skill_pct: 0.1 }],
  ['Eats for Two', 'Їсть за двох', { hp_pct: 0.15, regen: 0.01 }],
  ['Sleeps for Nobody', 'Не спить ні за кого', { crit: 0.06, crit_dmg: 0.3, hp_pct: -0.06 }],
  ['Two Purses', 'Два гаманці', { loot_pct: 0.3, gold_pct: 0.15, xp_pct: 0.08 }],
];
export const TRUNK_MASTERIES = { first: 'm_both_good_hands', m10: 'm_eats_for_two', m15: 'm_sleeps_for_nobody', m25: 'm_two_purses', dark: 'm_sleeps_for_nobody' };

export const SPEC_SLOTS = [[20, 22, 5], [26, 34, 6], [33, 46, 7], [40, 65, 9, true]];
// The crowns of the Day stand on the left of the tree, those of the Night on the right, and the one that is both in the middle.
export const SPECS = [
  // ------------------------------------------------------------------ Kindred
  { id: 'lamplighter', role: 'kindred', name: ['Lamplighter', 'Ліхтарник'], look: ['#f0b44a', 'flame', 'flame'], lead: ['skill_pct', 'atk_pct'],
    desc: ['You go down the street before dark and light them all. It is a long street. You have never seen the end of it.', 'Ви йдете вулицею ще завидна й запалюєте всі ліхтарі. Вулиця довга. Кінця її ви ще не бачили.'],
    skills: [
      ['Long Match', 'Довгий сірник', P, 'fire', 'It has to reach.', 'Щоб дістав.', { mult: 1.6, dot: [0.35, 3], fx: d() }],
      ['A Light in the Window', 'Світло у вікні', S, 'fire', 'Somebody is still up. You wave.', 'Там іще не сплять. Ви махаєте рукою.', { buff: ['atk', 0.2, 3], fx: d({ tend: 0.1 }) }],
      ['Moths', 'Нічні метелики', P, 'arcane', 'You did not call them. You only held the lamp.', 'Ви їх не кликали. Ви лише тримали лампу.', { mult: 0.6, hits: 4, fx: n() }],
      ['The Whole Street', 'Уся вулиця', P, 'fire', 'One after another, all the way down.', 'Один за одним, до самого низу.', { mult: 2.2, dot: [0.45, 4] }],
    ],
    masteries: [['Soot on the Cuffs', 'Сажа на манжетах', { skill_pct: 0.12, dmg_fire: 0.1 }], ['Knows Every Door', 'Знає всі двері', { atk_pct: 0.08, crit: 0.03 }]],
    crown: { fork: [['Wick', 'Ґніт'], { 'dot:power': 0.25 }, ['Glass', 'Скло'], { 'early:dmg': 0.14 }],
      grow: [['Lamps Lit', 'Запалені ліхтарі'], { skill_pct: 0.09 }, 'wins', 250, 10, ['You count them from the far end. It feels shorter.', 'Ви лічите їх від дальнього кінця. Так здається ближче.']],
      ring: { 'soul:day': 0.05 }, cap: ['Nobody Goes Home in the Dark', 'Ніхто не йде додому потемки'], high: [['One Is Still Burning', 'Один горить і досі'], ['You know which. You go past it on purpose.', 'Ви знаєте який. І щоразу йдете повз нього навмисно.']],
      last: [['Dawn Does It for Free', 'Світанок робить це задарма'], { 'soul:day': 0.06, 'dot:burst': 0.2 }, ['You try not to take it personally.', 'Ви намагаєтеся не ображатися.']] } },
  { id: 'gardener', role: 'kindred', name: ['Gardener', 'Садівник'], look: ['#8fc46a', 'petal', 'leaf'], lead: ['heal_power', 'hp_pct'],
    desc: ['Things grow under your hands, and at night somebody waters them. The two of you have never met.', 'Під вашими руками все росте, а вночі хтось поливає. Ви одне одного ніколи не бачили.'],
    skills: [
      ['Dirt Under the Nails', 'Земля під нігтями', S, 'arcane', 'You could wash them. It would not help.', 'Можна й помити. Не допоможе.', { heal: 0.18, fx: d({ cleanse: 1 }) }],
      ['Pruning', 'Обрізка', P, 'physical', 'It grows back better. Most things do.', 'Відросте краще. Майже все так відростає.', { mult: 1.8, drain: 0.35, fx: d() }],
      ['Night Dew', 'Нічна роса', S, 'frost', 'Nobody sees who does it. The roses know.', 'Ніхто не бачить, хто це робить. Троянди знають.', { heal: 0.12, shield: 0.12, fx: n({ tend: 0.16 }) }],
      ['All in Bloom', 'Усе зацвіло', P, 'arcane', 'One night, and nobody planted half of it.', 'За одну ніч, і половини ніхто не садив.', { mult: 2.2, heal: 0.18, fx: { chorus: 0.12 } }],
    ],
    masteries: [['Patient Hands', 'Терплячі руки', { heal_power: 0.2, hp_pct: 0.06 }], ['Straw Hat', 'Солом\'яний бриль', { hp_pct: 0.12, regen: 0.01 }]],
    crown: { fork: [['Roots', 'Коріння'], { 'soul:both': 0.4 }, ['Fruit', 'Плоди'], { 'heal:shield': 0.3 }],
      grow: [['Rings in the Stump', 'Кільця на пеньку'], { hp_pct: 0.10 }, 'long', 60, 6, ['You sit on it every evening. It was a good tree.', 'Щовечора ви на ньому сидите. Добре було дерево.']],
      ring: { 'soul:both': 0.2 }, cap: ['Something Is Always in Flower', 'Щось завжди цвіте'], high: [['Someone Moved the Bench', 'Хтось пересунув лавку'], ['It is better there. You would have done the same.', 'Там їй краще. Ви б зробили так само.']],
      last: [['The Gate Was Left Open', 'Хвіртку лишили відчиненою'], { 'soul:last': 0.25 }, ['On purpose. You both do it.', 'Навмисно. Ви обоє так робите.']] } },
  { id: 'gobetween', role: 'kindred', name: ['Go-Between', 'Посередник'], look: ['#d98fb0', 'feather', 'links'], lead: ['double_strike', 'skill_pct'],
    desc: ['You live in the ten minutes when nobody can say if it is day or night. It is crowded in there.', 'Ви живете в тих десяти хвилинах, коли ніхто не скаже, день зараз чи ніч. Там тісно.'],
    skills: [
      ['Shift Change', 'Передача зміни', P, 'physical', 'One hat, two people, no words.', 'Капелюх один, вас двоє, слів жодного.', { mult: 1.4, fx: { twin: 0.7 } }],
      ['Meet Me Halfway', 'Зустріньмося посередині', P, 'arcane', 'You both came early.', 'Ви обоє прийшли зарано.', { mult: 1.9, weak: [0.15, 2], fx: { change: 1 } }],
      ['Ten Minutes', 'Десять хвилин', S, 'arcane', 'It is enough, if nobody talks.', 'Досить, якщо не балакати.', { buff: ['crit', 0.12, 3], fx: { wake: 2 } }],
      ['Neither Day nor Night', 'Ні день ні ніч', P, 'arcane', 'The cocks do not know what to do about it.', 'Півні не знають, що з цим робити.', { mult: 2.1, fx: { twin: 1.3 } }],
    ],
    masteries: [['Two Watches', 'Два годинники', { double_strike: 0.06, crit: 0.03 }], ['Reads Lips', 'Читає з губ', { skill_pct: 0.1, atk_pct: 0.05 }]],
    crown: { fork: [['Day First', 'Спершу День'], { 'soul:day': 0.08 }, ['Night First', 'Спершу Ніч'], { 'soul:night': 0.05 }],
      grow: [['Notes on the Table', 'Записки на столі'], { skill_pct: 0.09 }, 'combos', 120, 8, ['Milk, candles, sorry about the boot.', 'Молоко, свічки, вибач за чобіт.']],
      ring: { 'soul:twin': 0.2 }, cap: ['The Same Minute', 'Та сама хвилина'], high: [['You Shook Hands Once', 'Якось ви потиснули руки'], ['It was awkward. You used both hands.', 'Вийшло незграбно. Руки були обидві ваші.']],
      last: [['Nobody Went In', 'Ніхто не пішов усередину'], { 'soul:side': 1, 'soul:twin': 0.1 }, ['You stood in the doorway until it got cold.', 'Ви стояли на порозі, доки не змерзли.']] } },
  { id: 'nightporter', role: 'kindred', name: ['Night Porter', 'Нічний сторож'], look: ['#7f97c9', 'scale', 'shield'], lead: ['def_pct', 'hp_pct'],
    desc: ['Somebody has to stay up. You have a bell, a stick and a long list of noises that are nothing.', 'Комусь треба не спати. У вас є калатало, палиця й довгий список звуків, які нічого не означають.'],
    skills: [
      ['All Is Well', 'Усе спокійно', S, 'frost', 'You shout it every hour. It helps you, too.', 'Ви гукаєте це щогодини. Вам теж легшає.', { shield: 0.2, buff: ['ward', 0.12, 3], fx: n() }],
      ['The Bell and the Stick', 'Калатало й палиця', P, 'physical', 'First the bell. It is only fair.', 'Спершу калатало. Так чесно.', { mult: 1.6, stun: true, fx: n() }],
      ['Day Shift', 'Денна зміна', P, 'fire', 'You sign the book. The page is still warm.', 'Ви розписуєтеся в книзі. Сторінка ще тепла.', { mult: 2.0, fx: d({ chorus: 0.1 }) }],
      ['Not on My Watch', 'Не в мою зміну', P, 'frost', 'It is always somebody\'s watch.', 'Це завжди чиясь зміна.', { mult: 2.1, shield: 0.24, weak: [0.2, 3], fx: n() }],
    ],
    masteries: [['Thick Socks', 'Теплі шкарпетки', { def_pct: 0.12, hp_pct: 0.06 }], ['Knows the Third Stair', 'Знає третю сходинку', { res_all: 0.06, tenacity: 0.1 }]],
    crown: { fork: [['Lantern', 'Ліхтар'], { 'soul:night': 0.06 }, ['Dog', 'Пес'], { thorns: 0.35 }],
      grow: [['Quiet Nights', 'Тихі ночі'], { def_pct: 0.14 }, 'blows', 500, 10, ['You write "nothing" in the book. You are proud of every one.', 'У книзі ви пишете «нічого». І кожним таким записом пишаєтеся.']],
      ring: { 'soul:night': 0.03 }, cap: ['Four in the Morning', 'Четверта ранку'], high: [['The Kettle Is Always On', 'Чайник завжди гарячий'], ['You fill it. You have never emptied it.', 'Ви його наповнюєте. А спорожняє хтось інший.']],
      last: [['Somebody Else Can Listen Now', 'Тепер хай слухає хтось інший'], { 'turn:shield': 0.02 }, ['You are asleep before you sit down.', 'Ви засинаєте раніше, ніж сідаєте.']] } },
  { id: 'dreamer', role: 'kindred', name: ['Dreamer', 'Сновидець'], look: ['#a48fe0', 'star', 'moon'], lead: ['skill_pct', 'res_all'],
    desc: ['While one of you fights, the other one dreams about it. In the dream it usually goes better.', 'Поки одна душа б\'ється, другій це сниться. Уві сні зазвичай виходить краще.'],
    skills: [
      ['Counting Sheep', 'Лічити овець', P, 'arcane', 'One of them has teeth.', 'В однієї є ікла.', { mult: 1.5, stun: true, fx: n() }],
      ['Falling', 'Падіння', P, 'frost', 'You wake up just before the ground. It does not.', 'Ви прокидаєтеся перед самою землею. Воно ні.', { mult: 1.9, weak: [0.2, 3], fx: n() }],
      ['Nap in the Sun', 'Подрімати на сонечку', S, 'fire', 'Five minutes. The cat joins you.', 'П\'ять хвилин. Кіт приєднується.', { heal: 0.12, mana: 0.06, fx: d({ wake: 3 }) }],
      ['The Same Room Again', 'Знову та сама кімната', P, 'arcane', 'The door is where it always is. You never get to it.', 'Двері там, де й завжди. Ви до них ніколи не доходите.', { mult: 2.0, fx: { chorus: 0.24 } }],
    ],
    masteries: [['Sleeps Anywhere', 'Спить де завгодно', { mana_pct: 0.2, skill_pct: 0.08 }], ['Pencil by the Pillow', 'Олівець біля подушки', { skill_pct: 0.12, res_all: 0.04 }]],
    crown: { fork: [['Deep Sleep', 'Міцний сон'], { 'soul:rest': 0.015 }, ['Light Sleep', 'Чуткий сон'], { 'soul:fresh': 0.3 }],
      grow: [['Pages of Dreams', 'Сторінки снів'], { skill_pct: 0.09 }, 'night', 60, 6, ['Mostly stairs.', 'Переважно сходи.']],
      ring: { 'soul:fresh': 0.2 }, cap: ['You Can Fly Here', 'Тут ви літаєте'], high: [['It Followed You Out', 'Воно вийшло за вами'], ['Small, grey, friendly. It does not like mirrors.', 'Мале, сіре, приязне. Дзеркал не любить.']],
      last: [['Do Not Wake Them', 'Не будіть'], { 'skill:free': 0.10 }, ['Whoever is outside, please be quiet about it.', 'Хто там зараз назовні, будь ласка, тихіше.']] } },
  // ------------------------------------------------------------------ Riven
  { id: 'firebrand', role: 'riven', name: ['Firebrand', 'Баламут'], look: ['#ef6a3a', 'flame', 'flame'], lead: ['atk_pct', 'crit_dmg'],
    desc: ['You say it out loud, and you say it first. Somebody else wakes up in what happens next.', 'Ви кажете це вголос і першим ділом. А прокидається серед наслідків уже хтось інший.'],
    skills: [
      ['Loud and Clear', 'Голосно і ясно', P, 'fire', 'The birds left. You had more to say.', 'Птахи полетіли. А ви ще не закінчили.', { mult: 1.9, fx: d() }],
      ['Shirt on Fire', 'Сорочка горить', P, 'fire', 'It is not your shirt. It is not only your shirt.', 'Сорочка не ваша. Не лише ваша.', { mult: 1.8, dot: [0.5, 3], fx: d({ hp_cost: 0.05 }) }],
      ['Bucket of Water', 'Відро води', P, 'frost', 'It was meant for you.', 'Призначалося воно вам.', { mult: 1.8, weak: [0.2, 2], fx: n({ change: 1 }) }],
      ['Burn the Bridge', 'Спалити міст', P, 'fire', 'You were still on it.', 'Ви ще стояли на ньому.', { mult: 2.3, fx: d({ chorus: 0.2 }) }],
    ],
    masteries: [['Hoarse by Noon', 'До обіду без голосу', { atk_pct: 0.12, crit_dmg: 0.08 }], ['No Eyebrows', 'Без брів', { crit_dmg: 0.25, dmg_fire: 0.1 }]],
    crown: { fork: [['Spark', 'Іскра'], { 'dot:power': 0.25 }, ['Blaze', 'Пожежа'], { 'hi:dmg': 0.12 }],
      grow: [['Inns That Banned You', 'Корчми, куди вас не пускають'], { atk_pct: 0.09 }, 'wins', 250, 10, ['Both of you. It is not fair, and it is never the same reason.', 'Вас обох. Це нечесно, і причина щоразу інша.']],
      ring: { 'soul:day': 0.05 }, cap: ['High Noon', 'Рівно опівдні'], high: [['The Ash Is Still Talking', 'Попіл досі балакає'], ['You answer it.', 'Ви йому відповідаєте.']],
      last: [['You Would Say It Again', 'Ви б сказали це знову'], { 'soul:grudge': 0.2, 'soul:day': 0.05 }, ['You have. Twice, on the way here.', 'Уже й сказали. Двічі, поки йшли сюди.']] } },
  { id: 'rival', role: 'riven', name: ['Rival', 'Суперник'], look: ['#e8cf5a', 'blade', 'sword'], lead: ['crit', 'atk_pct'],
    desc: ['Everything is a contest. You have never lost one. Neither has the other one.', 'Усе на світі змагання. Ви ще жодного не програли. Друга душа теж.'],
    skills: [
      ['Race You', 'Хто швидше', P, 'physical', 'There is one pair of legs. It is close every time.', 'Ноги одні на двох. Щоразу майже нарівно.', { mult: 0.95, hits: 2, fx: d() }],
      ['Watch This', 'Дивись, як треба', S, 'fire', 'Nobody asked. You show it anyway.', 'Ніхто не просив. Ви все одно показуєте.', { buff: ['crit', 0.14, 3], fx: d({ wake: 2 }) }],
      ['I Did It Better', 'У мене вийшло краще', P, 'shadow', 'You do it again, in the dark, with one hand.', 'Ви робите те саме ще раз, потемки й однією рукою.', { mult: 2.0, weak: [0.2, 2], fx: n() }],
      ['Sore Winner', 'Переможців не судять', P, 'physical', 'You bow. It takes longer than the fight did.', 'Ви вклоняєтеся. Це довше, ніж сам бій.', { mult: 2.2, exec: 0.35, emult: 3.4, fx: d({ chorus: 0.1 }) }],
    ],
    masteries: [['Trophy Shelf', 'Полиця з кубками', { crit: 0.05, atk_pct: 0.05 }], ['Double or Nothing', 'Подвійно або нічого', { crit_dmg: 0.25, crit: 0.02 }]],
    crown: { fork: [['First Place', 'Перше місце'], { 'hi:dmg': 0.12 }, ['Rematch', 'Реванш'], { 'lo:dmg': 0.12 }],
      grow: [['Marks on the Wall', 'Риски на стіні'], { crit: 0.05 }, 'crits', 400, 8, ['Two rows. Somebody has been adding to both.', 'Два ряди. Хтось дописує в обидва.']],
      ring: { 'crit:mana': 0.03 }, cap: ['Nobody Kept Count', 'Ніхто не рахував'], high: [['The Other Cup', 'Другий кубок'], ['It is the same cup. You turn it round when you pass.', 'Кубок той самий. Проходячи повз, ви його перевертаєте.']],
      last: [['It Was a Draw', 'Була нічия'], { 'skill:again': 0.08 }, ['You both asked to see the rules.', 'Ви обоє попросили показати правила.']] } },
  { id: 'quarreller', role: 'riven', name: ['Quarreller', 'Сперечальник'], look: ['#c96bd0', 'bolt', 'links'], lead: ['double_strike', 'crit_dmg'],
    desc: ['You change places four times in one sentence. The foe keeps answering the wrong one.', 'За одне речення ви міняєтеся місцями чотири рази. Ворог щоразу відповідає не тій душі.'],
    skills: [
      ['I Was Talking', 'Я ще говорю', P, 'arcane', 'So was I.', 'І я.', { mult: 1.5, weak: [0.15, 2], fx: { change: 1 } }],
      ['Give It Back', 'Віддай', P, 'physical', 'You pull it from both ends. It is a sword.', 'Ви тягнете з обох кінців. Це меч.', { mult: 0.8, hits: 3 }],
      ['That Old Story', 'Стара пісня', S, 'shadow', 'It was nine years ago and it was only soup.', 'Відтоді минуло дев\'ять років, і то була просто юшка.', { buff: ['atk', 0.2, 3], fx: { wake: 3 } }],
      ['Who Started It', 'Хто перший почав', P, 'arcane', 'You both point.', 'Ви обоє показуєте пальцем.', { mult: 2.1, fx: { chorus: 0.16, change: 1 } }],
    ],
    masteries: [['Talks Over Itself', 'Перебиває саме себе', { double_strike: 0.06, atk_pct: 0.05 }], ['Never Forgets Soup', 'Юшки не забуває', { crit_dmg: 0.2, skill_pct: 0.06 }]],
    crown: { fork: [['Louder', 'Голосніше'], { 'soul:grudge': 0.3 }, ['Sooner', 'Раніше'], { 'soul:start': 2, 'early:dmg': 0.08 }],
      grow: [['Doors You Have Slammed', 'Двері, якими грюкнули'], { crit_dmg: 0.3 }, 'combos', 120, 8, ['The good ones echo.', 'Добрі двері ще довго гудуть.']],
      ring: { 'soul:grudge': 0.2 }, cap: ['You Are Both Right', 'Ви обоє праві'], high: [['The Neighbours Moved', 'Сусіди виїхали'], ['They said it was the damp.', 'Сказали, що через вогкість.']],
      last: [['And Another Thing', 'І це ще не все'], { 'soul:grudge': 0.15, 'kill:cds': 1 }, ['It is three in the morning. It is always three in the morning.', 'Третя ночі. Воно завжди о третій ночі.']] } },
  { id: 'cutthroat', role: 'riven', name: ['Cutthroat', 'Горлоріз'], look: ['#8c5ad0', 'fang', 'skull'], lead: ['pen', 'crit'],
    desc: ['By day you shake hands and ask about the children. Then it gets dark.', 'Удень ви тиснете руки й питаєте про дітей. Потім темніє.'],
    skills: [
      ['A Thin Smile', 'Тонка усмішка', P, 'physical', 'It is not on your face.', 'Вона не у вас на обличчі.', { mult: 1.6, dot: [0.35, 3], fx: n() }],
      ['Behind the Door', 'За дверима', P, 'shadow', 'You had been standing there since supper.', 'Ви стояли там ще від вечері.', { mult: 2.0, fx: n({ pierce: 1 }) }],
      ['Forty Witnesses', 'Сорок свідків', S, 'fire', 'You were at the market all day. You were charming.', 'Увесь день ви були на ринку. Були дуже милі.', { shield: 0.16, buff: ['ward', 0.1, 3], fx: d({ wake: 2 }) }],
      ['Nobody Heard a Thing', 'Ніхто нічого не чув', P, 'shadow', 'You ask around in the morning. You are very worried.', 'Уранці ви всіх розпитуєте. Ви дуже занепокоєні.', { mult: 2.1, exec: 0.4, emult: 3.3, fx: n({ chorus: 0.1 }) }],
    ],
    masteries: [['Soft Shoes', 'М\'які черевики', { pen: 0.05, dodge: 0.03 }], ['Clean Cuffs', 'Чисті манжети', { crit: 0.05, dmg_shadow: 0.08 }]],
    crown: { fork: [['Slowly Now', 'Без поспіху'], { 'dot:power': 0.25 }, ['One Move', 'Один рух'], { 'single:dmg': 0.12 }],
      grow: [['Dark Windows', 'Темні вікна'], { crit: 0.05 }, 'night', 60, 6, ['They put a lamp out for you. It does not help.', 'Для вас виставляють лампу. Не допомагає.']],
      ring: { 'lo:dmg': 0.10 }, cap: ['The Candle Was Still Warm', 'Свічка була ще тепла'], high: [['Mud on Your Boots', 'Болото на чоботях'], ['You have not been anywhere. You look at them for a while.', 'Ви нікуди не виходили. Ви довго на них дивитеся.']],
      last: [['Good Day to You', 'І вам доброго дня'], { 'soul:night': 0.04, 'exec:dmg': 0.2 }, ['You tip your hat. It is not your hat.', 'Ви піднімаєте капелюха. Капелюх не ваш.']] } },
  { id: 'lodger', role: 'riven', name: ['Lodger', 'Квартирант'], look: ['#5fa39a', 'eye', 'glass'], lead: ['lifesteal', 'weaken'],
    desc: ['You only came for one night. That was years ago. You have changed the locks.', 'Ви прийшли лише на одну ніч. Відтоді минули роки. Замки вже інші.'],
    skills: [
      ['Borrowed Spoon', 'Позичена ложка', P, 'shadow', 'You will give it back. You say so every time.', 'Ви її повернете. Ви щоразу так кажете.', { mult: 1.7, drain: 0.5, fx: n() }],
      ['Rent Is Due', 'Час платити', P, 'physical', 'Not yours.', 'Не вам.', { mult: 1.9, weak: [0.2, 3], fx: n() }],
      ['Good Neighbours', 'Добрі сусіди', S, 'fire', 'You left soup by the door. You do not ask who ate it.', 'Ви лишили юшку під дверима. І не питаєте, хто її з\'їв.', { heal: 0.1, fx: d({ tend: 0.16, wake: 1 }) }],
      ['The Locks Are Changed', 'Замки вже інші', P, 'shadow', 'It knocks. It lives here. You are not sure it does.', 'Воно стукає. Воно тут живе. Ви вже не певні.', { mult: 2.2, drain: 0.4, fx: n({ chorus: 0.12 }) }],
    ],
    masteries: [['Eats from Your Plate', 'Їсть із вашої тарілки', { lifesteal: 0.03, hp_pct: 0.06 }], ['Keeps the Curtains Shut', 'Завіс не відслоняє', { weaken: 0.08, res_all: 0.04 }]],
    crown: { fork: [['Guest', 'Гість'], { 'drain:more': 0.3 }, ['Owner', 'Господар'], { 'weak:dmg': 0.14 }],
      grow: [['Things That Have Moved', 'Речі не на місці'], { hp_pct: 0.10 }, 'close', 40, 8, ['The chair. The clock. You.', 'Стілець. Годинник. Ви.']],
      ring: { 'soul:night': 0.03 }, cap: ['Whose House Is This', 'Чия це хата'], high: [['Two Names on the Door', 'Два імені на дверях'], ['One of them has been scratched. Not very well.', 'Одне подряпане. Не дуже старанно.']],
      last: [['The Day Did Not Come', 'День не настав'], { 'soul:alone': 0.3, 'soul:last': 0.2 }, ['You waited up for it. You did wait.', 'Ви чекали на нього. Справді чекали.']] } },
];

export const ANSWERS = [
  { id: 'wrong_one', name: ['Not Me', 'Це не я'], when: ['a blow wounds you', null], what: ['You strike back for 70% of your attack and leave the foe Cursed.', 'Ви б\'єте у відповідь на 70% вашої атаки й лишаєте на ворогові Прокляття.'],
    line: ['It hit the wrong one. The right one hits back.', 'Удар прийшов не за адресою. Відповідь прийде за адресою.'], trig: ['hit'], level: 12, cd: 4, dtype: 'shadow', fx: { hit: 0.7, opens: 'cursed' } },
  { id: 'we_saw_that', name: ['Four Eyes', 'Чотири ока'], when: ['an announced blow comes', null], what: ['The blow is halved, a shield worth 10% of your health goes up and your skills are ready one turn sooner.', 'Удар удвічі слабший, здіймається щит у 10% вашого здоров\'я, а ваші вміння готові на хід раніше.'],
    line: ['One pair watches the blade, the other one the feet.', 'Одна пара стежить за лезом, друга за ногами.'], trig: ['heavy'], level: 18, cd: 6, dtype: 'physical', fx: { brace: true, shield: 0.1, cds: 1 } },
  { id: 'sit_down_a_minute', name: ['Sit Down a Minute', 'Присядь на хвильку'], when: ['you fall below 35% health', null], what: ['You recover 15% of your health, and a shield worth 12% goes up.', 'Ви відновлюєте 15% здоров\'я, і здіймається щит у 12%.'],
    line: ['There is always somebody to say it.', 'Завжди є кому це сказати.'], trig: ['low'], level: 24, cd: 10, dtype: 'arcane', fx: { heal: 0.15, shield: 0.12 } },
];

export const COMPANION = {
  titles: ['Kindred', 'Riven'],
  a: [
    [['Sleeps in Both Beds', 'Спить в обох ліжках'], ['+3% to your armor per rank while it fights beside you.', null], 3, 'minor', { h_def_pct: 0.03 }],
    [['Fed Twice', 'Годується двічі'], ['+4% attack per rank.', null], 3, 'minor', { atk_pct: 0.04 }],
    [['Knows You Both', 'Знає вас обох'], ['+2% to your attack and spell power per rank while it fights beside you.', null], 3, 'minor', { h_atk_pct: 0.02 }],
    [['Waits Up', 'Чекає допізна'], ['Heals you 0.4% of your max HP every turn, per rank.', null], 2, 'minor', { heal: 0.004 }],
    [['Good Morning, Good Night', 'Добрий ранок, добра ніч'], ['Every 4th hit deals 60% more.', null], 1, 'notable', { every4: 0.6 }],
    [['Brings Both Slippers', 'Несе обидва капці'], ['Skill, every 5 turns: brings you something warm and heals you for 10%.', 'Уміння, кожні 5 ходів: приносить щось тепле й зцілює вас на 10%.'], 1, 'skill', { sk_twinsoul_a: 1 }],
    [['One of the Family', 'Свій у родині'], ['Keystone: +25% to all its stats.', null], 1, 'key', { all_pct: 0.25 }],
  ],
  b: [
    [['Growls at One of You', 'Гарчить на одне з вас'], ['+3% critical chance per rank.', null], 3, 'minor', { crit: 0.03 }],
    [['Will Not Say Which', 'На кого, не каже'], ['Ignores 4% of the foe\'s resistance per rank.', null], 2, 'minor', { pen: 0.04 }],
    [['Two Collars', 'Два нашийники'], ['+4% chance to strike twice, per rank.', null], 3, 'minor', { dbl: 0.04 }],
    [['Hides Under the Table', 'Ховається під стіл'], ['+1% to your critical chance per rank while it fights beside you.', null], 3, 'minor', { h_crit: 0.01 }],
    [['Picks a Side', 'Стає на чийсь бік'], ['While you are under 35% HP it deals 30% more damage.', null], 1, 'notable', { rally: 0.3 }],
    [['Bites Whoever Is Out', 'Кусає того, хто назовні'], ['Skill, every 5 turns: it has had enough, and bites for 200% damage.', 'Уміння, кожні 5 ходів: терпець уривається, укус на 200% шкоди.'], 1, 'skill', { sk_twinsoul_b: 1 }],
    [['Only Its Own', 'Сама по собі'], ['Keystone: +25% to all its stats.', null], 1, 'key', { all_pct: 0.25 }],
  ],
};
export const COMPANION_SKILLS = { cols: 'id, every, kind, mult, n, pct, self_pct, name', rows: [['twinsoul_a', 5, 'mend', null, null, 0.1, null, 'Brings Both Slippers'], ['twinsoul_b', 5, 'blow', 2.0, 1, null, null, 'Bites Whoever Is Out']] };
export const MERCENARY = { id: 'stray_shadow', name: ['Stray Shadow', 'Приблудна Тінь'], icon: '👤', role: 'fighter', dmg_type: 'shadow', verb: 'reaches for', hp_share: 0.5, atk_share: 0.55, def_share: 0.4, heal_pct: 0, taunt: false, min_level: 14, base_cost: 3000, level_cost: 580,
  blurb: ['It came loose from somebody at a fair. It will walk behind you until it finds them. It is not looking very hard.', 'На якомусь ярмарку вона від когось відчепилася. Ходитиме за вами, доки не знайде господаря. Шукає не дуже старанно.'], sort: 9 };

export const TRAINER = { name: ['Ilse and Otto', 'Ільза й Отто'], spot: ['Twinsoul trainer', 'Наставник двоєдушців'], at: [-12, 0, 4], fac_at: [30, 32, 41], fac: ['A small house with two front doors. Knock on the right one for the time of day.', 'Маленька хатина з двома дверима. Стукайте в ті, що годяться для цієї пори доби.'],
  quest: { kind: 'kill', target: 'moss_beetle', need: 4, title: ['Two and Two', 'Два й два'], intro: ['There is one chair here, and we take turns in it. Otto has it until dark and leaves crumbs. I am Ilse. No, it is not a trick, and no, you cannot speak to both. There are moss beetles under the floor. Deal with two of them the way you would, and with two the way you never would. Then notice who did it. If it was the same person both times, come back and I will send you to the Wardens. They are always short of people.',
    'Стілець тут один, і сидимо ми на ньому по черзі. До вечора його займає Отто й лишає крихти. А я Ільза. Ні, це не фокус, і ні, поговорити з обома не вийде. Під підлогою завелися мохові жуки. З двома впорайтеся так, як завжди. А ще з двома так, як ніколи б не стали. А тоді зверніть увагу, хто це зробив. Якщо обидва рази та сама душа, приходьте, я відправлю вас до Вартових. Їм завжди бракує людей.'] } };

export const WEAPON = { wtype: 'twinblade', prof: 'twinblades', starter: 'split_twinblade', hands: 2, reach: 2, dbl: 0.05, dodge: 0.02, speed: 1, scale: 'spirit', attrs: ['spirit', 'agi'], req: ['agi', 1], sort: 22, profSort: 31,
  shop: 'weaponsmith', craft: 'smithing', station: 'melee', recipeSort: 460, inputs: "jsonb_build_object('ingot_' || r.tier, 4, 'plank_' || r.tier, 2)", tierName: ([en, uk]) => [`${en} Twinblade`, `${uk} двоклинок`], name: ['Twinblade', 'Двоклинок'], profName: ['Twinblades', 'Двоклинки'],
  blurb: ['Two-handed: one handle with a blade at each end, one bright and one dark. It hits with your Spirit and half of your Agility, strikes twice 5% more often and gives 2% dodge. Reach 2.',
    'Дворучний: одне руків\'я й по клинку з кожного кінця, світлий і темний. Б\'є вашим Духом і половиною вашої Спритності, на 5% частіше завдає подвійного удару й дає 2% ухилення. Досяжність 2.'],
  profBlurb: ['Twinblades, for the Twinsoul.', 'Двоклинки, для Двоєдушця.'],
  starterName: ['Split Twinblade', 'Розколотий двоклинок'], starterFlavor: ['It was one sword. Then there was an argument.', 'Це був один меч. Потім сталася суперечка.'],
  tiers: [['Crooked', 'Кривий'], ['Mended', 'Латаний'], ['Even', 'Рівний'], ['Turning', 'Обертовий'], ['Dusk', 'Присмерковий'], ['Mirrored', 'Дзеркальний'], ['Restless', 'Невсипущий'], ['Solstice', 'Сонцеворотний'], ['Unparted', 'Нерозлучний'], ['Midnight Noon', 'Опівнічно-полудневий']] };
export const SHOP_SORT = 4;
export const HEADGEAR = { id: 'twohood', attrs: ['spirit', 'agi'], req: ['agi', 0.5], recipeSort: 55, tierName: ([en, uk]) => [`${en} Two-Sided Hood`, `${uk} двобічний каптур`], tiers: [['Patched', 'Латаний'], ['Linen', 'Лляний'], ['Woollen', 'Вовняний'], ['Felt', 'Повстяний'], ['Quilted', 'Стьобаний'], ['Waxed', 'Вощений'], ['Velvet', 'Оксамитовий'], ['Starched', 'Накрохмалений'], ['Brocade', 'Парчевий'], ['Seamless', 'Безшовний']],
  flavor: ['Light on one side, dark on the other. Both sides are the inside.', 'З одного боку світлий, з другого темний. І обидва боки виворітні.'] };
export const NAMED = [
  [6, 'common', 'Spare Key', 'Запасний ключ', 'Under the mat, for whoever comes home.', 'Під килимком, для того, хто прийде додому.', 'well_jackal'],
  [11, 'uncommon', 'Heads and Tails', 'Орел і решка', 'Thrown four hundred times. It always lands on the edge.', 'Кидали чотири сотні разів. Щоразу стає на ребро.', 'moor_hawk_gallmoor'],
  [16, 'common', 'Two Spoons', 'Дві ложки', 'The set had twelve. These two would not lie next to the others.', 'У наборі було дванадцять. Ці дві не хотіли лежати поруч з рештою.', 'squire_turncoat_heathwall'],
  [21, 'uncommon', 'See You Tomorrow', 'До завтра', 'Said at the door every evening. So far it has been true.', 'Кажуть на порозі щовечора. Досі це була правда.', 'lantern_lure_grey_fogmarsh'],
  [26, 'common', 'Crumbs', 'Крихти', 'Somebody eats over it. Somebody else sharpens it.', 'Хтось над ним їсть. Хтось інший його гострить.', 'mirror_eel'],
  [31, 'rare', 'The Other Half of the Story', 'Друга половина історії', 'You have only ever heard the first half. It was you telling it.', 'Ви чули лише першу половину. Самі ж її й розповідали.', 'hollow_monk_ruined_abbey'],
  [36, 'uncommon', 'Late Supper, Early Breakfast', 'Пізня вечеря, ранній сніданок', 'The same plate. It is still warm.', 'Тарілка та сама. Вона ще тепла.', 'star_wisp_paleglow'],
  [42, 'uncommon', 'Two Graves, One Name', 'Дві могили, одне ім\'я', 'The dates do not match. The stonecutter asked twice.', 'Дати не сходяться. Каменяр двічі перепитав.', 'legion_revenant_pale_barrows'],
  [48, 'rare', 'Sunrise over Sunset', 'Схід над заходом', 'Forged in one night by two smiths who never spoke.', 'Його скували за одну ніч двоє ковалів, що не розмовляли.', 'wyvern_broodling_legionspire'],
  [54, 'uncommon', 'Do Not Disturb', 'Не турбувати', 'It hangs on the inside of the door. That is what worries people.', 'Висить із внутрішнього боку дверей. Це й непокоїть.', 'cave_banshee_dunehollow'],
  [60, 'rare', 'Whoever Is Left', 'Хто лишиться', 'There was always one of them left. There still is.', 'Когось одного завжди лишало живим. І досі лишає.', 'tunnel_horror_obsidpit'],
  [66, 'rare', 'You First', 'Спершу ти', 'Two of them stood at the last door, being polite.', 'Двоє стояли біля останніх дверей і поступалися одне одному.', 'crystal_wyrm_firstheart'],
];

/** Effects that exist from this update on (src/lib/whenfx.ts has their words). */
export const NEW_EFFECTS = ['soul:day', 'soul:night', 'soul:rest', 'soul:fresh', 'soul:gift', 'soul:grudge', 'soul:alone', 'soul:start', 'soul:both', 'soul:side', 'soul:twin', 'soul:last'];
