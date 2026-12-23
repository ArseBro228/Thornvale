// v0.35.4: the Marshal. Everything about the class that is data, English and Ukrainian side by side.
// Command = Авторитет, order = наказ, Strike! = Бий!, Shields up! = Щити вгору!, Focus! = На ціль!, banner = стяг, plan = план,
// Countermand = Відставити!, banner spear = спис зі стягом, Linebreaker = Проривник, Tactician = Тактик.
import { P, S } from './lib.mjs';

export const CLASS = { id: 'marshal', prefix: 'ms', name: ['Marshal', null] };
const C = ['Command', 'Авторитету'];
export const RES = { linebreaker: C, tactician: C, class: C };

// ---- skills of the class: [level, mana, cooldown, tome, gold (null = by level), points]
export const CLASS_SLOTS = [[1, 10, 4], [5, 15, 5], [10, 20, 6], [15, 24, 6], [22, 30, 7], [30, 50, 8, true], [38, 45, 9, true], [45, 60, 7, false, 7000, 2], [55, 65, 9, false, 10500, 2], [65, 95, 10, false, 15000, 2]];
export const CLASS_SKILLS = [
  ['Pointed Remark', 'Гостре зауваження', P, 'physical', 'It has a flag on it, so that nobody misses it.', 'Із прапорцем, щоб ніхто не пропустив.', { mult: 1.5 }],
  ['Left, Right, Left', 'Лівою, правою, лівою', P, 'physical', 'The foe is the first to lose count.', 'Ворог збивається з рахунку перший.', { mult: 0.6, hits: 3 }],
  ['Lead by Example', 'Власним прикладом', P, 'physical', 'You go first. Then you check that somebody is behind you.', 'Ви йдете перші. А тоді перевіряєте, чи хтось іде слідом.', { mult: 1.5, fx: { cmd: 1 } }],
  ['A Few Words', 'Кілька слів', S, 'arcane', 'Somebody cries. You were only saying where to stand.', 'Хтось плаче. А ви лише казали, кому де стояти.', { buff: ['atk', 0.18, 3], party: true, fx: { cmd: 1 } }],
  ['The Cavalry Is Coming', 'Кіннота вже їде', P, 'shadow', 'It is not. It works anyway.', 'Ніхто не їде. Але діє.', { mult: 1.7, weak: [0.2, 3] }],
  ['Everybody Push', 'Усі разом', P, 'physical', 'Three of them came for the soup.', 'Троє прийшли по юшку.', { mult: 1.5, fx: { crew: [3, 0.4] } }],
  ['Roll Call', 'Перекличка', S, 'arcane', 'Everybody answers. One of them answers twice.', 'Відгукуються всі. Дехто двічі.', { heal: 0.2, party: true, fx: { cleanse: 1 } }],
  ['Straight Through the Wall', 'Навпростець крізь стіну', P, 'physical', 'The wall was not on the map.', 'На мапі стіни не було.', { mult: 2.1, stun: true }],
  ['Said Loudly', 'Сказано гучно', P, 'lightning', 'That is most of the work.', 'А це вже більша частина роботи.', { mult: 1.6, fx: { held: 0.24 } }],
  ['The Whole Army', 'Усе військо', P, 'physical', 'It is a small army. It has a very large drum.', 'Військо невелике. Зате барабан величезний.', { mult: 2.0, fx: { crew: [5, 0.35], cmd: 2 } }],
];

// ---- what the class carries besides its skills: always at hand, in no slot (scope 'kit')
export const KIT = [
  { id: 'plant_the_banner', level: 10, role: 'linebreaker', mana: 0, cd: 3, sk: ['Plant the Banner', 'Поставити стяг', S, 'physical', 'Here. No, a little to the left.', 'Отут. Ні, трохи лівіше.', { fx: { plant: 1 },
    text: ['The banner stands until you take it up. For every turn it has stood, 5 at most, you and your party deal 4% more damage and take 3% less, and your orders reach everybody. It falls if you step back, or if an announced blow hits you while you are not defending. It costs 1 Command and no turn.',
      'Стяг стоїть, доки ви його не заберете. За кожен хід, який він простояв, щонайбільше 5, ви й ваш загін завдаєте на 4% більше шкоди й отримуєте на 3% менше, а ваші накази чують усі. Він падає, якщо ви відступите або якщо оголошений удар влучить у вас, коли ви не захищаєтеся. Коштує 1 Авторитету й не забирає ходу.'] }] },
  { id: 'charge_with_it', level: 10, role: 'linebreaker', mana: 0, cd: 0, sk: ['Charge!', 'В атаку!', P, 'physical', 'You are running. You have a very large flag. You feel wonderful.', 'Ви біжите. У вас величезний прапор. Вам дуже добре.', { fx: { charge: 0.4 },
    text: ['You take the banner up and run with it: 40% of your attack for every turn it has stood. It takes no turn, and a new banner can be planted 3 turns later.',
      'Ви забираєте стяг і біжите з ним: 40% вашої атаки за кожен хід, який він простояв. Хід на це не йде, а новий стяг можна поставити за 3 ходи.'] }] },
  { id: 'countermand', level: 10, role: 'tactician', mana: 0, cd: 5, sk: ['Countermand', 'Відставити!', S, 'arcane', 'You say it in its own language, in the voice of its mother.', 'Ви кажете це його мовою, голосом його матері.', { fx: { void: 1 },
    text: ['The foe forgets the move it has announced and does not strike this turn. It costs 3 Command and no turn. In the ring your rival hits 40% softer in the next turn.',
      'Ворог забуває прийом, який оголосив, і цього ходу не б\'є. Коштує 3 Авторитету й не забирає ходу. На арені суперник наступного ходу б\'є на 40% слабше.'] }] },
];

// ---- subclasses
export const ROLES = [
  { id: 'linebreaker', name: ['Linebreaker', 'Проривник'], role: ['Banner in the front line', 'Стяг у першій лаві'],
    blurb: ['Wherever you put the banner is the front. People come and stand by it, and then it moves forward.',
      'Де ви поставили стяг, там і передова. Люди сходяться до нього, а потім він рушає вперед.'],
    effects: { hp_pct: 0.06, def_pct: 0.05, dmg_pct: 0.04 }, lead: 'def_pct',
    drill: [['Holding It Straight', 'Тримати рівно'], ['Linebreaker only. More defense.', 'Лише для Проривника. Більше захисту.'], 'def_pct', 0.02],
    skills: [
      ['Stand Here', 'Стояти тут', S, 'physical', 'You point at the ground. The ground seems surprised.', 'Ви показуєте на землю. Земля ніби здивована.', { guard: true, shield: 0.14, fx: { root: 1 } }],
      ['One Line, Two Halves', 'Одна лава, дві половини', P, 'physical', 'There was one line. Now there are two shorter ones.', 'Була одна лава. Тепер дві коротші.', { mult: 1.6, dot: [0.3, 3] }],
      ['Shoulder to Shoulder', 'Плече до плеча', P, 'physical', 'If you are one shoulder short, you borrow it.', 'Якщо одного плеча бракує, ви його позичаєте.', { mult: 1.4, fx: { flag: 0.14 } }],
      ['Nobody Said Stop', 'Ніхто не казав спинятися', P, 'physical', 'They stopped anyway. You mention it.', 'А вони спинилися. Ви про це згадуєте.', { mult: 1.4, fx: { bid: 'strike' } }],
    ],
    trunk: {
      fork: [['Long Pole', 'Довге держално'], { 'banner:dmg': 0.01 }, ['They can see it from the river.', 'Його видно аж від річки.'],
        ['Heavy Foot', 'Важка п\'ята'], { 'banner:guard': 0.01 }, ['It took four people to pull it out. They did not manage.', 'Витягали вчотирьох. Не витягли.']],
      combo: [['Forward, All of You', 'Уперед, усі'], { 'combo:dmg': 0.05, 'banner:charge': 0.15 }, ['You turn round. They are all looking at you.', 'Ви озираєтеся. Усі дивляться на вас.']],
      curse: [['First Through the Door', 'Першим у двері'], { atk_pct: 0.16, 'first:taken': -0.2, def_pct: -0.1 }, ['It is an honour. They all say so, from behind you.', 'Це честь. Так кажуть усі, стоячи у вас за спиною.']] } },
  { id: 'tactician', name: ['Tactician', 'Тактик'], role: ['A plan three turns long', 'План на три ходи'],
    blurb: ['You have a map, a pencil and an opinion about what happens next. It is annoying how often you are right.',
      'У вас є мапа, олівець і думка про те, що буде далі. Аж прикро, як часто ви маєте рацію.'],
    effects: { dmg_pct: 0.06, crit: 0.03, mregen: 0.01 }, lead: 'skill_pct',
    drill: [['Sharpening Pencils', 'Гострити олівці'], ['Tactician only. Stronger skills.', 'Лише для Тактика. Сильніші вміння.'], 'skill_pct', 0.02],
    skills: [
      ['As the Map Says', 'Як на мапі', P, 'arcane', 'The map also says that there is a lake here.', 'А ще на мапі тут озеро.', { mult: 1.6, fx: { fits: 1 } }],
      ['Look Over There', 'Гляньте туди', P, 'shadow', 'It works on everybody once. On trolls it works twice.', 'На кожного діє раз. На тролів двічі.', { mult: 1.5, weak: [0.2, 3] }],
      ['Second Opinion', 'Інша думка', S, 'arcane', 'It is also yours.', 'Вона теж ваша.', { buff: ['crit', 0.12, 3], fx: { cmd: 1 } }],
      ['Where It Will Be', 'Там, де він буде', P, 'physical', 'You aim at a place where nobody is standing. Somebody is about to.', 'Ви цілите туди, де нікого немає. Зараз буде.', { mult: 1.7, fx: { pierce: 1 } }],
    ],
    trunk: {
      fork: [['Plan A', 'План А'], { 'plan:step': 0.08 }, ['It is the only one with drawings.', 'Єдиний, що з малюнками.'],
        ['Plan B', 'План Б'], { 'order:start': 2 }, ['It is Plan A, but louder.', 'Це план А, тільки гучніше.']],
      combo: [['Everything Is Connected', 'Усе пов\'язано'], { 'combo:mana': 0.03, 'plan:end': 0.15 }, ['With string. Red string.', 'Ниткою. Червоною.']],
      curse: [['No Plan Survives', 'Жоден план не виживає'], { 'plan:end': 0.6, 'early:taken': 0.2 }, ['The first contact is always the hardest.', 'Перша зустріч завжди найважча.']] } },
];
export const ROLE_SLOTS = [[10, 20, 6], [13, 20, 6], [16, 24, 6], [19, 26, 7]];

// ---- masteries: the four of the class, then two in each specialization
export const MASTERIES = [
  ['A Voice That Carries', 'Голос, який чути', { skill_pct: 0.12, atk_pct: 0.08 }],
  ['Boots with a History', 'Чоботи з біографією', { hp_pct: 0.15, def_pct: 0.05 }],
  ['Never Asks Twice', 'Двічі не просить', { atk_pct: 0.15, crit: 0.03, heal_power: -0.1 }],
  ['Regimental Funds', 'Полкова каса', { loot_pct: 0.3, gold_pct: 0.15, xp_pct: 0.08 }],
];
export const TRUNK_MASTERIES = { first: 'm_a_voice_that_carries', m10: 'm_boots_with_a_history', m15: 'm_never_asks_twice', m25: 'm_regimental_funds', dark: 'm_never_asks_twice' };

export const SPEC_SLOTS = [[20, 22, 5], [26, 34, 6], [33, 46, 7], [40, 65, 9, true]];
export const SPECS = [
  // ------------------------------------------------------------------ Linebreaker
  { id: 'banneret', role: 'linebreaker', name: ['Banneret', 'Хорунжий'], look: ['#e0484f', 'feather', 'wind'], lead: ['atk_pct', 'hp_pct'],
    desc: ['You carry the flag. It is the heaviest thing on the field, and everybody else is allowed a sword.', 'Ви несете прапор. Важчого на полі немає нічого, а всі інші, бачте, з мечами.'],
    skills: [
      ['This Way, Everybody', 'Усі сюди', S, 'fire', 'You wave. Both sides look.', 'Ви махаєте. Дивляться обидва війська.', { buff: ['atk', 0.18, 3], party: true, fx: { root: 1 } }],
      ['Pole First', 'Держалном уперед', P, 'physical', 'The other end has a flag on it and is not for hitting. You learned that late.', 'На другому кінці прапор, ним не б\'ють. Ви дізналися про це запізно.', { mult: 1.7, stun: true }],
      ['Colours High', 'Прапор вище', P, 'fire', 'Higher. Higher. That is a tree.', 'Вище. Вище. Це дерево.', { mult: 1.6, dot: [0.35, 3], fx: { flag: 0.1 } }],
      ['They Will Sing About the Flag', 'Співатимуть про прапор', P, 'fire', 'Not about you. You have asked.', 'Не про вас. Ви питали.', { mult: 1.9, fx: { flag: 0.24 } }],
    ],
    masteries: [['Strong Wrists', 'Міцні зап\'ястки', { atk_pct: 0.12, hp_pct: 0.04 }], ['Seen from Everywhere', 'Видно звідусіль', { hp_pct: 0.12, res_all: 0.04 }]],
    crown: { fork: [['Silk', 'Шовк'], { 'banner:dmg': 0.01 }, ['Canvas', 'Парусина'], { 'banner:guard': 0.01 }],
      grow: [['Holes in the Flag', 'Дірки в прапорі'], { atk_pct: 0.09 }, 'party', 60, 6, ['You will not let anybody mend them.', 'Зашивати ви нікому не даєте.']],
      ring: { 'banner:dmg': 0.01 }, cap: ['Follow That', 'За ним'], high: [['It Fits in a Pocket Now', 'Тепер воно влазить у кишеню'], ['What is left of it. You still carry the pole.', 'Те, що лишилося. А держално ви носите й досі.']],
      last: [['Where It Stands, We Stand', 'Де він, там і ми'], { 'banner:guard': 0.01, 'ally:dmg': 0.08 }, ['Somebody asked "why?" once. You put them next to it.', 'Хтось якось спитав «чому?». Ви поставили його поруч.']] } },
  { id: 'lancer', role: 'linebreaker', name: ['Lancer', 'Гусар'], look: ['#f0a24a', 'blade', 'arrow'], lead: ['atk_pct', 'crit_dmg'],
    desc: ['You were cavalry. The horse retired. You still run in the same way.', 'Ви були в кінноті. Кінь пішов на спочинок. Бігаєте ви й досі так само.'],
    skills: [
      ['At a Gallop', 'Учвал', P, 'physical', 'You make the noise with your mouth.', 'Цокіт ви видаєте самі.', { mult: 1.8 }],
      ['Lower the Point', 'Вістря нижче', P, 'physical', 'Lower. That was a hat.', 'Нижче. Це був капелюх.', { mult: 1.6, dot: [0.4, 3] }],
      ['Catch Your Breath', 'Перевести подих', S, 'physical', 'It is still somewhere behind you, with the horse.', 'Подих іще десь позаду, разом із конем.', { heal: 0.12, buff: ['atk', 0.18, 3], fx: { cmd: 1 } }],
      ['Whole Weight', 'Усією вагою', P, 'physical', 'Yours, the spear\'s, and lunch.', 'Вашою, списа й обіду.', { mult: 2.0, crit: true, fx: { held: 0.16 } }],
    ],
    masteries: [['Rides Without a Horse', 'Верхи без коня', { atk_pct: 0.1, crit: 0.03 }], ['Does Not Brake', 'Не гальмує', { crit_dmg: 0.25, pen: 0.03 }]],
    crown: { fork: [['Run-Up', 'Розгін'], { 'banner:charge': 0.35 }, ['Sudden', 'Зненацька'], { 'early:dmg': 0.14 }],
      grow: [['Lances Broken', 'Зламані списи'], { crit_dmg: 0.3 }, 'crits', 400, 8, ['You keep the ends. There is a shed.', 'Уламки ви бережете. Є окремий сарай.']],
      ring: { 'banner:charge': 0.2 }, cap: ['Through and Out the Other Side', 'Наскрізь і назовні'], high: [['He Eats Apples Now', 'Він тепер їсть яблука'], ['The horse. You visit on Sundays.', 'Кінь. Щонеділі ви до нього навідуєтеся.']],
      last: [['Too Late to Move', 'Уже не відскочити'], { 'banner:charge': 0.35, 'hi:dmg': 0.08 }, ['You saw it think about it.', 'Ви бачили, що воно про це подумало.']] } },
  { id: 'shieldcaptain', role: 'linebreaker', name: ['Shieldcaptain', 'Щитник'], look: ['#9db0c4', 'scale', 'shield'], lead: ['def_pct', 'hp_pct'],
    desc: ['You do not have a shield. You have eleven, and people attached to them.', 'Щита у вас немає. У вас їх одинадцять, і до кожного додається людина.'],
    skills: [
      ['Close the Gap', 'Зімкнути ряди', S, 'physical', 'It was a small gap. It had an axe in it.', 'Щілина була маленька. У ній стирчала сокира.', { shield: 0.18, party: true, fx: { root: 1 } }],
      ['Edge of the Shield', 'Ребром щита', P, 'physical', 'Somebody lends you theirs.', 'Свій вам хтось позичає.', { mult: 1.7, stun: true }],
      ['Shields Up, Pots Down', 'Щити вгору, казанки вниз', P, 'physical', 'They practise it every morning. There is a lot of porridge.', 'Вони вправляються щоранку. Каші багато.', { mult: 1.6, weak: [0.2, 3], fx: { bid: 'shields' } }],
      ['Wall with Feet', 'Стіна з ногами', P, 'physical', 'It walks slowly. It does not walk round things.', 'Ходить вона повільно. І нічого не обходить.', { mult: 1.8, shield: 0.2, fx: { flag: 0.16 } }],
    ],
    masteries: [['Sleeps Standing', 'Спить стоячи', { def_pct: 0.12, hp_pct: 0.06 }], ['Dented on Purpose', 'М\'яте навмисно', { hp_pct: 0.1, thorns: 0.12 }]],
    crown: { fork: [['Overlap', 'Внакладку'], { 'order:shield': 0.05 }, ['Spikes on It', 'І зі шпичаками'], { thorns: 0.35 }],
      grow: [['Arrows Stuck in It', 'Стріли в ньому'], { def_pct: 0.14 }, 'blows', 500, 10, ['You hang your washing on them.', 'Ви сушите на них білизну.']],
      ring: { 'order:shield': 0.03 }, cap: ['Nobody Gets Past', 'Ніхто не пройде'], high: [['The Gap Is You', 'Щілина тепер ви'], ['Somebody has to be the door.', 'Комусь треба бути дверима.']],
      last: [['Eleven Shields and One Umbrella', 'Одинадцять щитів і одна парасоля'], { 'order:shield': 0.04, 'shield:taken': -0.08 }, ['It has saved more lives than the shields. It rains a lot.', 'Життів вона врятувала більше, ніж щити. Дощі тут часті.']] } },
  { id: 'drillmaster', role: 'linebreaker', name: ['Drillmaster', 'Муштрар'], look: ['#e2c65a', 'thorn', 'sword'], lead: ['double_strike', 'atk_pct'],
    desc: ['Again. No. Again. That was nearly it. Again.', 'Ще раз. Ні. Ще раз. Майже вийшло. Ще раз.'],
    skills: [
      ['Again', 'Ще раз', P, 'physical', 'And again, because you smiled.', 'І ще раз, бо хтось усміхнувся.', { mult: 0.85, hits: 2 }],
      ['Push-Ups', 'Віджимання', S, 'physical', 'You do them too. You do them slower, and louder.', 'Ви теж віджимаєтеся. Повільніше й гучніше.', { buff: ['atk', 0.2, 3], fx: { bid: 'strike' } }],
      ['On the Whistle', 'За свистком', P, 'physical', 'Everything on this field that has legs starts running.', 'Усе на цьому полі, що має ноги, зривається бігти.', { mult: 1.5, dot: [0.3, 3], fx: { crew: [2, 0.4] } }],
      ['Until It Is Right', 'Доки не вийде', P, 'physical', 'It was right the third time. You did not say so.', 'Вийшло з третього разу. Ви про це не сказали.', { mult: 0.8, hits: 3, fx: { bid: 'strike' } }],
    ],
    masteries: [['Up Before the Cock', 'Встає раніше за півня', { double_strike: 0.06, atk_pct: 0.05 }], ['Whistle on a String', 'Свисток на мотузці', { double_strike: 0.03, crit: 0.04 }]],
    crown: { fork: [['By Numbers', 'На раз-два'], { 'order:strike': 0.3 }, ['By Heart', 'Напам\'ять'], { 'skill:again': 0.06 }],
      grow: [['Recruits Who Cried', 'Новобранці, що плакали'], { atk_pct: 0.09 }, 'wins', 250, 10, ['They write to you. They have recruits of their own now.', 'Вони вам пишуть. Тепер у них свої новобранці.']],
      ring: { 'crew:dmg': 0.3 }, cap: ['One More Time', 'Ще разочок'], high: [['The Whistle Is Broken', 'Свисток зламався'], ['Nobody has noticed. They run anyway.', 'Ніхто не помітив. Однаково біжать.']],
      last: [['Good. Again', 'Добре. Ще раз'], { 'order:strike': 0.25, 'order:start': 1 }, ['You said "good". They will tell their children.', 'Ви сказали «добре». Вони розкажуть дітям.']] } },
  { id: 'quartermaster', role: 'linebreaker', name: ['Quartermaster', null], look: ['#c9a05a', 'leaf', 'coin'], lead: ['heal_power', 'hp_pct'],
    desc: ['An army walks on its stomach. You have the key to the stomach.', 'Військо крокує животом. Ключ від живота у вас.'],
    skills: [
      ['Hot Soup', 'Гаряча юшка', S, 'fire', 'It is always the same soup. It is never finished.', 'Юшка завжди та сама. І ніколи не закінчується.', { heal: 0.16, party: true, fx: { cmd: 1 } }],
      ['Sign for It', 'Розпишіться', P, 'physical', 'In three places. The foe is still looking for the third.', 'У трьох місцях. Ворог досі шукає третє.', { mult: 1.7, weak: [0.2, 3] }],
      ['Stock Clearance', 'Усе зі складу', P, 'physical', 'You throw the pans first. You were keeping the pans.', 'Спершу летять пательні. А ви ж їх берегли.', { mult: 0.5, hits: 5 }],
      ['Double Rations', 'Подвійна пайка', S, 'arcane', 'There is a form for it. You have eaten the form.', 'Для цього є бланк. Бланк ви з\'їли.', { heal: 0.24, shield: 0.14, party: true, fx: { cmd: 2 } }],
    ],
    masteries: [['Key to the Cellar', 'Ключ від льоху', { heal_power: 0.2, hp_pct: 0.06 }], ['Nothing Is Wasted', 'Нічого не пропадає', { hp_pct: 0.1, mana_pct: 0.12 }]],
    crown: { fork: [['Bread', 'Хліб'], { 'heal:shield': 0.3 }, ['Butter', 'Масло'], { 'order:free': 0.12 }],
      grow: [['Pots Scrubbed', 'Вишкребені казани'], { hp_pct: 0.1 }, 'long', 60, 6, ['Nobody else does the bottoms.', 'Дна ніхто, крім вас, не чистить.']],
      ring: { 'order:free': 0.06 }, cap: ['There Is Enough', 'Вистачить усім'], high: [['One Barrel You Do Not Open', 'Бочка, яку ви не відкриваєте'], ['It says "for later" in your handwriting. You do not remember writing it.', 'На ній вашим почерком «на потім». Ви не пам\'ятаєте, щоб писали.']],
      last: [['The Last to Eat', 'Їсть останнім'], { 'order:free': 0.12, 'kill:heal': 0.05 }, ['You say that you were not hungry. The pot knows.', 'Ви кажете, що не голодні. Казан знає правду.']] } },
  // ------------------------------------------------------------------ Tactician
  { id: 'strategist', role: 'tactician', name: ['Strategist', 'Стратег'], look: ['#7fb4e6', 'rune', 'links'], lead: ['skill_pct', 'res_all'],
    desc: ['You won this fight last Tuesday, on a tablecloth, with two forks and a pea.', 'Ви виграли цей бій ще у вівторок, на скатертині, двома виделками й горошиною.'],
    skills: [
      ['The Fork Goes Here', 'Виделка йде сюди', P, 'arcane', 'And the pea does not get away.', 'І горошині вже нікуди не дітися.', { mult: 1.7, fx: { fits: 1 } }],
      ['Three Moves Ahead', 'На три ходи вперед', S, 'arcane', 'You are already bored of what happens next.', 'Те, що буде далі, вам уже набридло.', { mana: 0.14, fx: { wind: 1, cmd: 1 } }],
      ['Pincers', 'Кліщі', P, 'physical', 'There is one of you. You walk very quickly.', 'Ви одні. Просто дуже швидко ходите.', { mult: 1.0, hits: 2, dot: [0.3, 3] }],
      ['Checkmate, Probably', 'Мат. Мабуть', P, 'arcane', 'It is still moving. That is what "probably" is for.', 'Воно ще ворушиться. Для того й «мабуть».', { mult: 2.2, fx: { held: 0.2, fits: 1 } }],
    ],
    masteries: [['Ink on the Sleeve', 'Чорнило на рукаві', { skill_pct: 0.12, dmg_arcane: 0.1 }], ['Reads Maps at Dinner', 'Читає мапи за обідом', { mana_pct: 0.2, skill_pct: 0.06 }]],
    crown: { fork: [['Long Game', 'Далекий розрахунок'], { 'plan:end': 0.3 }, ['Short Game', 'Близький розрахунок'], { 'plan:step': 0.08 }],
      grow: [['Tablecloths Ruined', 'Зіпсовані скатертини'], { skill_pct: 0.09 }, 'combos', 120, 8, ['The inn keeps them. They have started to frame them.', 'Корчма їх зберігає. Останні вже в рамках.']],
      ring: { 'plan:step': 0.05 }, cap: ['All According to Plan', 'Усе за планом'], high: [['A Drawer Full of Plans', 'Шухляда, повна планів'], ['One of them is for this drawer.', 'Один із них якраз для цієї шухляди.']],
      last: [['Nothing Left to Decide', 'Вирішувати вже нічого'], { 'plan:command': 1, 'plan:end': 0.15 }, ['You go home before the end. You know the end.', 'Ви йдете додому, не дочекавшись кінця. Кінець ви знаєте.']] } },
  { id: 'feinter', role: 'tactician', name: ['Feinter', 'Дурисвіт'], look: ['#c78be0', 'eye', 'mask'], lead: ['crit', 'dodge'],
    desc: ['You were never going to do that. You were never going to do this either.', 'Цього ви робити й не збиралися. Цього, до речі, теж.'],
    skills: [
      ['Not This Hand', 'Не ця рука', P, 'physical', 'Not that one either.', 'І не та.', { mult: 1.8, weak: [0.15, 2] }],
      ['Oh No, I Tripped', 'Ой, я падаю', S, 'physical', 'You say it very clearly, so that everybody hears.', 'Ви вимовляєте це чітко, щоб усі почули.', { shield: 0.14, fx: { counter: 0.7, cmd: 1 } }],
      ['The Letter Was False', 'Лист був підроблений', P, 'shadow', 'You worked on the handwriting for a week.', 'Над почерком ви сиділи цілий тиждень.', { mult: 1.8, fx: { void: 1 } }],
      ['The Real One', 'А оце вже справжній', P, 'shadow', 'You said which one it would be. Nobody believed you.', 'Ви ж казали, котрий із них. Вам не повірили.', { mult: 2.2, crit: true, fx: { fits: 1 } }],
    ],
    masteries: [['Honest Face', 'Чесне обличчя', { crit: 0.05, dodge: 0.02 }], ['Three Hats', 'Три капелюхи', { dodge: 0.04, atk_pct: 0.05 }]],
    crown: { fork: [['Bluff', 'Блеф'], { 'evade:dmg': 0.2 }, ['Double Bluff', 'Подвійний блеф'], { 'order:held': 0.02 }],
      grow: [['Battles That Were Elsewhere', 'Битви, що були не там'], { crit: 0.05 }, 'clean', 60, 6, ['They are still waiting at the bridge.', 'Вони досі чекають біля мосту.']],
      ring: { 'evade:mana': 0.02 }, cap: ['You Believed Me', 'Ви мені повірили'], high: [['The Fourth Hat', 'Четвертий капелюх'], ['Nobody has seen you in it. You have asked.', 'Ніхто вас у ньому не бачив. Ви питали.']],
      last: [['It Was the Truth All Along', 'Увесь час це була правда'], { 'plan:end': 0.2, 'crit:shield': 0.02 }, ['That is what makes it a good one.', 'Тим вона й хороша.']] } },
  { id: 'skirmisher', role: 'tactician', name: ['Skirmisher', 'Застрільник'], look: ['#9ecb63', 'blade', 'wind'], lead: ['atk_pct', 'double_strike'],
    desc: ['In, out, in again, and home before anybody has counted you.', 'Туди, назад, іще раз туди й додому, доки вас не порахували.'],
    skills: [
      ['In and Out', 'Туди й назад', P, 'physical', 'You leave the door open. You will be back.', 'Двері ви не зачиняєте. Ще повернетеся.', { mult: 0.9, hits: 2 }],
      ['Behind the Barrels', 'За бочками', S, 'physical', 'There are always barrels. Nobody has ever asked who brings them.', 'Бочки є завжди. Ніхто не питав, хто їх привозить.', { shield: 0.12, buff: ['crit', 0.12, 3], fx: { fits: 1 } }],
      ['Shins', 'По литках', P, 'physical', 'It is not in any book. You have looked.', 'У жодній книжці цього немає. Ви шукали.', { mult: 1.7, dot: [0.4, 3] }],
      ['Everywhere at Once', 'Скрізь одразу', P, 'physical', 'It is mostly one place, very quickly.', 'Насправді в одному місці, але дуже швидко.', { mult: 0.6, hits: 4, fx: { bid: 'strike' } }],
    ],
    masteries: [['Light Pack', 'Легкий клунок', { dodge: 0.03, atk_pct: 0.06 }], ['Knows the Back Way', 'Знає обхід', { double_strike: 0.06, dodge: 0.02 }]],
    crown: { fork: [['Hit', 'Удар'], { 'order:strike': 0.3 }, ['Run', 'Тікати'], { 'far:taken': -0.12 }],
      grow: [['Doors You Left Open', 'Незачинені двері'], { atk_pct: 0.09 }, 'close', 40, 8, ['There is a draught all over the valley.', 'Протяг гуляє по всій долині.']],
      ring: { 'order:strike': 0.15 }, cap: ['Gone Already', 'Вас уже нема'], high: [['They Counted Forty', 'Нарахували сорок'], ['There was one of you, and a dog.', 'Були ви, і був собака.']],
      last: [['Back for the Hat', 'Повернутися по капелюха'], { 'skill:again': 0.08, 'plan:step': 0.05 }, ['It is a good hat.', 'Хороший капелюх.']] } },
  { id: 'spymaster', role: 'tactician', name: ['Spymaster', 'Вивідач'], look: ['#6f7fb8', 'moon', 'eye'], lead: ['pen', 'crit_dmg'],
    desc: ['You know what it had for breakfast, who cooked it, and where the cook is now.', 'Ви знаєте, що воно їло на сніданок, хто це готував і де тепер кухар.'],
    skills: [
      ['We Know Everything', 'Ми знаємо все', P, 'shadow', 'You do not. But you say it looking at the left pocket.', 'Не все. Але кажете ви це, дивлячись на ліву кишеню.', { mult: 1.6, fx: { mark: [0.15, 3] } }],
      ['A Note Under the Door', 'Записка під дверима', S, 'shadow', 'It says "now". There is no signature.', 'Там написано «зараз». Без підпису.', { buff: ['atk', 0.18, 3], fx: { bid: 'focus' } }],
      ['Something in the Wine', 'Дещо у вині', P, 'poison', 'It was an excellent wine. That part hurts you too.', 'Вино було чудове. Оце болить і вам.', { mult: 1.5, dot: [0.45, 4] }],
      ['Nobody Was Ever Here', 'Тут нікого не було', P, 'shadow', 'You put the chair back. You always put the chair back.', 'Стілець ви ставите на місце. Стілець ви завжди ставите на місце.', { mult: 2.1, exec: 0.35, emult: 3.3, fx: { pierce: 1 } }],
    ],
    masteries: [['Forty Ears', 'Сорок вух', { pen: 0.05, crit: 0.02 }], ['Burns the Letters', 'Палить листи', { crit_dmg: 0.25, dmg_shadow: 0.08 }]],
    crown: { fork: [['Names', 'Імена'], { 'order:focus': 0.03 }, ['Places', 'Місця'], { 'lo:dmg': 0.12 }],
      grow: [['Secrets Kept', 'Збережені таємниці'], { crit_dmg: 0.3 }, 'night', 60, 6, ['You have forgotten which of them were yours.', 'Котрі з них ваші, ви вже й забули.']],
      ring: { 'order:focus': 0.02 }, cap: ['It Was Always You', 'Це завжди були ви'], high: [['The Cook Works for You', 'Кухар працює на вас'], ['So does the breakfast.', 'Сніданок теж.']],
      last: [['Page One Is Missing', 'Бракує першої сторінки'], { 'order:focus': 0.02, 'exec:dmg': 0.2 }, ['You know where it is. You are the only one.', 'Де вона, знаєте лише ви.']] } },
  { id: 'signaller', role: 'tactician', name: ['Signaller', 'Сигнальник'], look: ['#f2d06b', 'flame', 'flame'], lead: ['skill_pct', 'heal_power'],
    desc: ['One flag is attack, two flags is retreat, three flags is laundry.', 'Один прапорець: наступ, два: відступ, три: прання.'],
    skills: [
      ['Green Rocket', 'Зелена ракета', P, 'fire', 'Green means go. Red means go faster.', 'Зелена означає вперед. Червона: швидше вперед.', { mult: 1.7, dot: [0.35, 3] }],
      ['Bugle Before Breakfast', 'Сурма до сніданку', S, 'lightning', 'Everybody is awake. Nobody is grateful.', 'Усі прокинулися. Ніхто не дякує.', { buff: ['crit', 0.12, 3], party: true, fx: { cmd: 1, cleanse: 1 } }],
      ['Mirror on the Hill', 'Дзеркало на пагорбі', P, 'lightning', 'Two short, one long. It means "hello". The foe only sees the long one.', 'Два коротких, один довгий. Це «вітаю». Ворог бачить лише довгий.', { mult: 1.8, stun: true, fx: { fits: 1 } }],
      ['All Signals at Once', 'Усі сигнали одразу', P, 'fire', 'Three armies are on their way. One of them is bringing laundry.', 'Сюди йдуть три війська. Одне несе прання.', { mult: 2.0, heal: 0.14, party: true, fx: { bid: 'strike' } }],
    ],
    masteries: [['Eyes on the Horizon', 'Очі на обрії', { skill_pct: 0.1, dmg_fire: 0.1 }], ['Lungs of Brass', 'Мідні легені', { heal_power: 0.2, mana_pct: 0.08 }]],
    crown: { fork: [['Flags', 'Прапорці'], { 'ally:dmg': 0.08 }, ['Smoke', 'Дим'], { 'order:start': 2 }],
      grow: [['Messages That Arrived', 'Звістки, що дійшли'], { skill_pct: 0.09 }, 'party', 60, 6, ['You are more proud of the ones that did not.', 'Більше ви пишаєтеся тими, що не дійшли.']],
      ring: { 'order:free': 0.05 }, cap: ['Message Received', 'Прийнято'], high: [['Somebody Waved Back', 'Хтось помахав у відповідь'], ['From the hill with nobody on it.', 'З пагорба, де нікого немає.']],
      last: [['Still Sending', 'Досі передаєте'], { 'order:free': 0.1, 'plan:command': 1 }, ['The war ended. The bugle has not been told.', 'Війна скінчилася. Сурмі ще не казали.']] } },
];

export const ANSWERS = [
  { id: 'hold_formation', name: ['Hold Formation', 'Тримати стрій'], when: ['a foe steps up to you or wounds you', null], what: ['You strike back for 60% of your attack and a shield worth 8% of your health goes up.', 'Ви б\'єте у відповідь на 60% вашої атаки, і здіймається щит у 8% вашого здоров\'я.'],
    line: ['There is a line. It is behind the foe now.', 'Стрій є. Просто тепер він уже за спиною у ворога.'], trig: ['near', 'hit'], level: 12, cd: 4, dtype: 'physical', fx: { hit: 0.6, shield: 0.08 } },
  { id: 'get_down', name: ['Get Down!', 'Лягай!'], when: ['an announced blow comes', null], what: ['The blow is halved, the foe is left Off balance and you recover 6% of your mana.', 'Удар удвічі слабший, ворог лишається у стані «Втрата рівноваги», а ви відновлюєте 6% мани.'],
    line: ['Everybody gets down. The foe is still standing.', 'Усі лежать. Стоїть лише ворог.'], trig: ['heavy'], level: 18, cd: 6, dtype: 'physical', fx: { brace: true, mana: 0.06, opens: 'offbalance' } },
  { id: 'on_your_feet', name: ['On Your Feet', 'Підйом!'], ally: true, when: ['you or a party member falls below 35% health', null], what: ['Whoever it is recovers 12% of their health, and a shield worth 14% goes up.', 'Хто б це не був, відновлює 12% здоров\'я, і здіймається щит у 14%.'],
    line: ['Lying down was not in the orders.', 'Лежати ніхто не наказував.'], trig: ['low'], level: 24, cd: 10, dtype: 'arcane', fx: { heal: 0.12, shield: 0.14 } },
];

export const COMPANION = {
  titles: ['Linebreaker', 'Tactician'],
  a: [
    [['Carries the Drum', 'Носить барабан'], ['+3% to your armor per rank while it fights beside you.', null], 3, 'minor', { h_def_pct: 0.03 }],
    [['Knows Its Place in Line', 'Знає своє місце в строю'], ['+4% attack per rank.', null], 3, 'minor', { atk_pct: 0.04 }],
    [['Marches in Step', 'Крокує в ногу'], ['+2% to your attack and spell power per rank while it fights beside you.', null], 3, 'minor', { h_atk_pct: 0.02 }],
    [['Shares the Soup', 'Ділиться юшкою'], ['Heals you 0.4% of your max HP every turn, per rank.', null], 2, 'minor', { heal: 0.004 }],
    [['Every Fourth Step', 'Кожен четвертий крок'], ['Every 4th hit deals 60% more.', null], 1, 'notable', { every4: 0.6 }],
    [['Yes, Sir', 'Слухаюсь'], ['Skill, every 5 turns: does what it is told, for 200% damage.', 'Уміння, кожні 5 ходів: робить, що сказано, на 200% шкоди.'], 1, 'skill', { sk_marshal_a: 1 }],
    [['Medal on a Ribbon', 'Медаль на стрічці'], ['Keystone: +25% to all its stats.', null], 1, 'key', { all_pct: 0.25 }],
  ],
  b: [
    [['Good with Maps', 'Тямить у мапах'], ['+3% critical chance per rank.', null], 3, 'minor', { crit: 0.03 }],
    [['Listens at Doors', 'Слухає під дверима'], ['Ignores 4% of the foe\'s resistance per rank.', null], 2, 'minor', { pen: 0.04 }],
    [['Two Signals', 'Два сигнали'], ['+4% chance to strike twice, per rank.', null], 3, 'minor', { dbl: 0.04 }],
    [['Points at Things', 'Показує лапою'], ['+1% to your critical chance per rank while it fights beside you.', null], 3, 'minor', { h_crit: 0.01 }],
    [['Reserve', 'Резерв'], ['While you are under 35% HP it deals 30% more damage.', null], 1, 'notable', { rally: 0.3 }],
    [['Brings the Dispatches', 'Приносить донесення'], ['Skill, every 5 turns: brings good news and heals you for 10%.', 'Уміння, кожні 5 ходів: приносить добрі новини й зцілює вас на 10%.'], 1, 'skill', { sk_marshal_b: 1 }],
    [['Second in Command', 'Права рука'], ['Keystone: +25% to all its stats.', null], 1, 'key', { all_pct: 0.25 }],
  ],
};
export const COMPANION_SKILLS = { cols: 'id, every, kind, mult, n, pct, self_pct, name', rows: [['marshal_a', 5, 'blow', 2.0, 1, null, null, 'Yes, Sir'], ['marshal_b', 5, 'mend', null, null, 0.1, null, 'Brings the Dispatches']] };
export const MERCENARY = { id: 'lost_drummer', name: ['Lost Drummer', 'Загублений Барабанщик'], icon: '🥁', role: 'fighter', dmg_type: 'physical', verb: 'drums on', hp_share: 0.55, atk_share: 0.5, def_share: 0.45, heal_pct: 0, taunt: false, min_level: 12, base_cost: 2800, level_cost: 560,
  blurb: ['Has been drumming the advance for eleven years. The army turned left. Nobody told him.', 'Одинадцять років вибиває наступ. Військо повернуло ліворуч. Йому не сказали.'], sort: 10 };

export const TRAINER = { name: ['Agatha Bellows', 'Агата Гучна'], spot: ['Marshal trainer', 'Наставник маршалів'], at: [0, 6, 5], fac_at: [62, 32, 42], fac: ['A yard with a flagpole and nine geese in two rows. The geese are better at it than you.', 'Подвір\'я зі щоглою й дев\'ять гусей у два ряди. У гусей виходить краще, ніж у вас.'],
  quest: { kind: 'kill', target: 'thornrat', need: 5, title: ['Nine Geese and You', 'Дев\'ять гусей і ви'], intro: ['Stand up straight. You are standing straight? Then stand taller. I am Agatha Bellows, and this is my army. Nine geese. They have never lost, because nobody has ever dared. Rats have been at their corn. Take five of them off the field, and shout while you do it. I want to hear you from here. If your throat hurts and you are smiling, come back and I will give you a flag. If you feel silly, the Wardens are down the road, and they are very quiet people.',
    'Рівніше. Уже рівно? Тоді вище. Я Агата Гучна, а це моє військо. Дев\'ять гусей. Ще жодної поразки, бо ніхто не наважувався. До їхньої кукурудзи внадилися щури. Приберіть із поля п\'ятьох, і кричіть при цьому. Я хочу чути вас аж звідси. Якщо горло дере, а ви всміхаєтеся, повертайтеся, дам прапор. А якщо вам ніяково, то Вартові далі по вулиці, і вони дуже тихі люди.'] } };

export const WEAPON = { wtype: 'bannerspear', prof: 'bannerspears', starter: 'broom_with_a_flag', hands: 2, reach: 2, brace: 0.5, dodge: 0.02, speed: 0.95, scale: 'str', attrs: ['str', 'spirit'], req: ['str', 1], sort: 23, profSort: 32,
  shop: 'weaponsmith', craft: 'smithing', station: 'melee', recipeSort: 480, inputs: "jsonb_build_object('ingot_' || r.tier, 3, 'plank_' || r.tier, 3)", tierName: ([en, uk]) => [`${en} Banner Spear`, `${uk} спис зі стягом`], name: ['Banner Spear', 'Спис зі стягом'], profName: ['Banner spears', 'Списи зі стягом'],
  blurb: ['Two-handed: a long spear with a flag under the point. It hits with your Strength, gives 2% dodge, and strikes a foe that steps in for half a blow. Reach 2.',
    'Дворучний: довгий спис із прапором під вістрям. Б\'є вашою Силою, дає 2% ухилення й зустрічає ворога, що підступає, на половину удару. Досяжність 2.'],
  profBlurb: ['Banner spears, for the Marshal.', 'Списи зі стягом, для Маршала.'],
  starterName: ['Broom with a Flag', 'Мітла з прапорцем'], starterFlavor: ['The flag is a sock. Salute it.', 'Прапорець: шкарпетка. Честь віддавати обов\'язково.'],
  tiers: [['Village', 'Сільський'], ['Militia', 'Ополченський'], ['Company', 'Ротний'], ['Regimental', 'Полковий'], ['Royal', 'Королівський'], ['Crimson', 'Багряний'], ['Gilded', 'Позолочений'], ['Storm-Torn', 'Буремний'], ['Undefeated', 'Непереможний'], ['Last Stand', 'Останній']] };
export const SHOP_SORT = 5;
export const HEADGEAR = { id: 'plumehelm', attrs: ['str', 'spirit'], req: ['str', 0.5], recipeSort: 60, tierName: ([en, uk]) => [`${en} Plumed Helm`, `${uk} шолом із пером`], tiers: [['Goose', 'Гусячий'], ['Rooster', 'Півнячий'], ['Crow', 'Воронячий'], ['Pheasant', 'Фазанячий'], ['Heron', 'Чаплиний'], ['Hawk', 'Яструбиний'], ['Swan', 'Лебединий'], ['Eagle', 'Орлиний'], ['Peacock', 'Павиний'], ['Phoenix', 'Феніксів']],
  flavor: ['The higher the plume, the easier you are to follow. Also to hit.', 'Що вище перо, то легше йти за вами. І влучати теж.'] };
export const NAMED = [
  [6, 'common', 'Sunday Parade', 'Недільний парад', 'It only comes out when it is not raining.', 'Дістають, лише коли немає дощу.', 'nettle_sprite_quarry_road'],
  [11, 'uncommon', 'The Whole Village Is Behind You', 'Усе село за вами', 'About two miles behind you.', 'Десь миль за дві.', 'marsh_wisp_frogmire'],
  [16, 'common', 'White Flag, Washed Red', 'Білий прапор, пратий з червоним', 'It was a mistake. It won the war.', 'Сталося випадково. І виграло війну.', 'frostfang_hound_hvit_pinewood'],
  [21, 'uncommon', 'Turn Left at the Mill', 'Біля млина ліворуч', 'The embroidery is an order. It is a very old order.', 'Вишитий наказ. Дуже давній наказ.', 'rootling_sorrelroot'],
  [26, 'common', 'Borrowed Colours', 'Позичені кольори', 'They will want them back.', 'Їх іще попросять назад.', 'embalmed_priest_liontomb'],
  [31, 'rare', 'Nobody Ran', 'Ніхто не втік', 'Nobody else was there, but it is still true.', 'Нікого, правда, й не було. Але це правда.', 'corrupted_spirit_sorrel_blightwood'],
  [36, 'uncommon', 'The Drum Got Here First', 'Барабан дійшов першим', 'There is a dent in the pole where it was right.', 'На держалні вм\'ятина. Там він мав рацію.', 'shardback_lizard'],
  [42, 'uncommon', 'Thirteen Buttons', 'Тринадцять ґудзиків', 'One from every coat that did not come home.', 'По одному з кожної шинелі, що не повернулася.', 'reef_crusher_crab_legion_wreck_coast'],
  [48, 'rare', 'Hill Number Nine', 'Висота дев\'ять', 'It has been taken eleven times. It is a nice hill.', 'Її брали одинадцять разів. Гарний пагорб.', 'mist_stalker_legion_grey_wood'],
  [54, 'uncommon', 'Orders from Nobody', 'Наказ нізвідки', 'Sealed, stamped, and blank inside.', 'Запечатаний, з гербом, а всередині порожньо.', 'magma_golem_cinder_slag_fields'],
  [60, 'rare', 'After You, General', 'Після вас, генерале', 'He went. It was the last time he was asked.', 'Він пішов. Більше його не просили.', 'magma_golem_scorchcrater'],
  [66, 'rare', 'What They Followed', 'За чим вони йшли', 'The cloth is gone. They still follow the pole.', 'Полотна вже немає. За держалном ідуть і досі.', 'spore_titan_gall_spore_fields'],
];

/** Effects that exist from this update on (src/lib/whenfx.ts has their words). */
export const NEW_EFFECTS = ['order:start', 'order:strike', 'order:shield', 'order:focus', 'order:free', 'order:held', 'banner:dmg', 'banner:guard', 'banner:charge', 'plan:step', 'plan:end', 'plan:command', 'crew:dmg'];
