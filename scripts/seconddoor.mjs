#!/usr/bin/env node
// v0.42.0: writes supabase/migrations/0330_second_door.sql: one more hunting place in the land of every capital, for the levels that had to
// walk one to three hours to a fair fight, and the Ukrainian for it. Made like the Toll Cellars of Ashcross (scripts/midstory.mjs).
// Change this file, not the SQL. Once 0330 is on the hosted databases, a change needs a new migration.
//
//   node scripts/seconddoor.mjs
import { writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { buildCatalog } from './i18n-catalog.mjs';

// Health, attack: in the middle of what the ordinary monsters of that level have.
const STRONG = { 11: [1150, 82], 13: [1700, 99], 15: [2400, 120], 17: [3300, 142], 19: [4250, 172], 21: [5900, 190], 22: [6500, 211], 23: [8300, 211], 24: [8500, 231],
  25: [11500, 241], 27: [13000, 296], 28: [15500, 303], 29: [17200, 322], 31: [19800, 390], 32: [20500, 401], 33: [26500, 383], 35: [26800, 434], 36: [29300, 440],
  37: [32000, 440], 38: [34000, 451], 41: [28500, 673] };

// Monster: id, level, name, damage, what it stands and fears, its folk, reach, moves, a word about it, and the piece only it leaves.
// `keep`: two pieces of the place itself, one worn there and a keepsake.
const PLACES = [
  { id: 'hh_sun_baths', city: 'aurelis', tiers: [2, 3], name: ['The Sunken Baths', 'Засипані лазні'],
    desc: ['Under the last well lies a bath house of the old Empire. The water left two hundred years ago. Most of the guests did not.', 'Під останнім колодязем лежать лазні старої Імперії. Вода пішла звідти двісті років тому. Більшість гостей ні.'],
    paid: ['Aurelis wants its baths back before the summer.', 'Авреліс хоче повернути собі лазні до літа.'],
    mobs: [
      ['tile_asp', 11, ['Tile Asp', 'Плитковий аспид'], 'poison', { poison: 0.25, frost: -0.2 }, null, 1, 'poison,pierce,windup',
        ['It has the pattern of the floor. The floor had it first.', 'Візерунок у нього такий самий, як на підлозі. Підлога мала його першою.'], ['Tile Asp Ring', 'Перстень плиткового аспида', 'ring', '', { vit: 2, dex: 1 }]],
      ['towel_thief', 13, ['Towel Thief', 'Крадій рушників'], 'physical', { physical: 0.1, lightning: -0.2 }, 'outlaw', 1, 'flurry,pierce,windup,guard',
        ['He came for the towels when the Empire fell. He is still folding.', 'Прийшов по рушники, коли впала Імперія. Досі складає.'], ['Hood of Folded Towels', 'Каптур зі складених рушників', 'head', 'robe', { spirit: 2, intellect: 1 }]],
      ['bath_steam', 15, ['Steam Elemental', 'Паровий елементаль'], 'fire', { fire: 0.3, frost: -0.25 }, null, 4, 'burn,pierce,windup',
        ['The water left. The heat could not find the door.', 'Вода пішла. А жар не знайшов дверей.'], ['Bath-Stone Mace', 'Булава з лазневого каменя', 'weapon', 'blunt1', { str: 2, vit: 1 }]],
      ['scented_mummy', 17, ['Perfumed Mummy', 'Напахчена мумія'], 'shadow', { shadow: 0.2, fire: -0.25 }, 'undead', 1, 'sunder,pierce,windup,rally',
        ['Embalmed for eternity, scented for the evening.', 'Забальзамована навіки, напахчена на один вечір.'], ['Perfumed Wraps', 'Напахчені обмотки', 'hands', 'robe', { spirit: 2, intellect: 1 }]],
    ],
    keep: [['Bath Attendant\'s Sandals', 'Сандалі лазника', 'feet', 'light', { agi: 2, vit: 1 }], ['Locker Tag Thirteen', 'Жетон від шафки тринадцять', 'necklace', '', { vit: 2, resolve: 1, spirit: 1 }]] },
  { id: 'hh_syl_rows', city: 'lirethal', tiers: [4], name: ['The Singing Rows', 'Співучі ряди'],
    desc: ['Lirethal sings its great trees out of the ground, row by row. The singer of these rows went home forty years ago. The trees went on without her.', 'Ліретал виспівує свої великі дерева із землі, ряд за рядом. Співачка цих рядів пішла додому сорок років тому. Дерева співають далі без неї.'],
    paid: ['Nobody in Lirethal has slept well for weeks.', 'У Ліреталі вже тижнями ніхто не висипається.'],
    mobs: [
      ['hymn_moth', 19, ['Hymn Moth', 'Гімнова міль'], 'shadow', { shadow: 0.2, fire: -0.25 }, 'vermin', 1, 'daze,pierce,windup',
        ['It holds one note. The note is your name, a little flat.', 'Тягне одну ноту. Ця нота твоє імʼя, трохи фальшиво.'], ['Hymn Moth Slippers', 'Капці з гімнової молі', 'feet', 'robe', { spirit: 2, intellect: 1 }]],
      ['offkey_dryad', 22, ['Off-Key Dryad', 'Розладнана дріада'], 'arcane', { arcane: 0.2, poison: -0.25 }, null, 4, 'enfeeble,barrier,pierce,windup',
        ['She sang to these trees for a hundred years. The trees have asked her to stop.', 'Вона співала цим деревам сто років. Дерева попросили припинити.'], ['Off-Key Lute', 'Розладнана лютня', 'weapon', 'lute', { dex: 2, vit: 1 }]],
      ['strangler_vine', 25, ['Strangler Vine', 'Ліана-душителька'], 'poison', { poison: 0.25, frost: -0.25 }, null, 1, 'poison,bleed,pierce,windup',
        ['It was told to hold on to something. It was never told what.', 'Їй веліли за щось триматися. За що, не сказали.'], ['Strangler Vine Band', 'Обручка з ліани-душительки', 'ring', '', { vit: 2, dex: 1 }]],
      ['lullaby_treant', 29, ['Lullaby Treant', 'Заколисаний деревень'], 'physical', { physical: 0.15, fire: -0.3 }, null, 1, 'sunder,mend,pierce,windup,guard',
        ['It was sung to sleep as a seedling, eighty feet ago. You woke it.', 'Його приспали співом ще паростком, вісімдесят футів тому. А тепер він прокинувся.'], ['Lullaby Totem', 'Колисковий тотем', 'weapon', 'totem', { intellect: 2, spirit: 2 }]],
    ],
    keep: [['Moss Cloak of the Singer', 'Моховий плащ співачки', 'shoulders', 'robe', { spirit: 2, intellect: 1 }], ['Tuning Fork of Living Wood', 'Камертон із живого дерева', 'artifact', '', { spirit: 1, intellect: 1, vit: 2 }]] },
  { id: 'hh_dusk_stores', city: 'saltgrave', tiers: [4], name: ['The Flooded Warehouses', 'Затоплені склади'],
    desc: ['A row of brick warehouses that went under in a single night, still full to the roof. The harbour master has a list of what lies in them. The list says nothing about teeth.', 'Ряд цегляних складів, що пішли під воду за одну ніч, напхані до самого даху. Начальник порту має список того, що там лежить. Про зуби в списку ні слова.'],
    paid: ['Saltgrave pays for every crate that comes out, and for whatever was sitting on it.', 'Солона Могила платить за кожен винесений ящик і за те, що на ньому сиділо.'],
    mobs: [
      ['bale_spider', 21, ['Bale Spider', 'Тюковий павук'], 'poison', { poison: 0.25, fire: -0.25 }, 'vermin', 1, 'poison,enfeeble,pierce,windup',
        ['It lives in the silk bales. Some of the silk is its own work.', 'Живе в тюках шовку. Частину шовку зробив сам.'], ['Bale Spider Gloves', 'Рукавички з тюкового павука', 'hands', 'light', { dex: 2, agi: 1 }]],
      ['drowned_docker', 24, ['Drowned Docker', 'Потонулий вантажник'], 'physical', { physical: 0.1, lightning: -0.25 }, 'undead', 1, 'sunder,bleed,pierce,windup',
        ['Paid by the crate. He has not been paid for forty years, and he has kept count.', 'Йому платили за ящик. Сорок років не платять, а він рахує.'], ['Docker\'s Cargo Hook', 'Гак вантажника', 'weapon', 'slash1', { str: 2, vit: 1 }]],
      ['hawser_eel', 28, ['Hawser Eel', 'Канатний вугор'], 'lightning', { lightning: 0.3, physical: -0.2 }, null, 1, 'daze,flurry,pierce,windup',
        ['As thick as a ship\'s cable. It likes it when people pull.', 'Завтовшки з корабельний канат. Любить, коли хтось тягне.'], ['Hawser Eel Greaves', 'Поножі з канатного вугра', 'legs', 'medium', { str: 1, dex: 1, vit: 2 }]],
      ['quay_wraith', 32, ['Quay Wraith', 'Причальна мара'], 'shadow', { shadow: 0.3, fire: -0.25 }, null, 4, 'drain,enfeeble,pierce,windup,rally',
        ['It counts the ships that come home. It is still one short, and you will do.', 'Рахує кораблі, що повернулися. Одного досі бракує, і ти підійдеш.'], ['Quay Lantern Staff', 'Посох із причальним ліхтарем', 'weapon', 'staff', { intellect: 2, spirit: 2 }]],
    ],
    keep: [['Oilskin of the Night Shift', 'Дощовик нічної зміни', 'chest', 'medium', { vit: 2, dex: 1 }], ['The Harbour Master\'s List', 'Список начальника порту', 'artifact', '', { intellect: 1, resolve: 1, vit: 2 }]] },
  { id: 'hh_kal_cellars', city: 'skarnhold', tiers: [4], name: ['The Ice Cellars', 'Льодові льохи'],
    desc: ['Skarnhold cuts its cellars into the glacier and hangs a whole winter\'s meat in them. Three winters ago the meat stopped coming out. So did the cooks.', 'Скарнгольд вирубує льохи в льодовику й вішає там мʼяса на цілу зиму. Три зими тому мʼясо перестало повертатися. Кухарі теж.'],
    paid: ['Skarnhold is down to dried fish and bad temper.', 'У Скарнгольді лишилися сушена риба й поганий настрій.'],
    mobs: [
      ['hamfed_wolf', 22, ['Ham-Fed Wolf', 'Відгодований вовк'], 'physical', { frost: 0.2, fire: -0.25 }, 'canine', 1, 'bleed,flurry,pierce,windup',
        ['It has not hunted since the autumn. You are a chance to practise.', 'Не полював від самої осені. З тобою можна згадати, як це.'], ['Ham-Fed Wolf Hood', 'Каптур із відгодованого вовка', 'head', 'medium', { dex: 1, vit: 2 }]],
      ['draugr_butcher', 25, ['Draugr Butcher', 'Драугр-різник'], 'frost', { frost: 0.25, fire: -0.3 }, 'undead', 1, 'bleed,sunder,pierce,windup',
        ['Still open. Out of mutton.', 'Ще відчинено. Баранина скінчилася.'], ['Draugr Butcher\'s Cleaver', 'Тесак драугра-різника', 'weapon', 'slash1', { str: 3, vit: 1 }]],
      ['coldstore_yeti', 29, ['Cold-Store Yeti', 'Льоховий єті'], 'frost', { frost: 0.3, fire: -0.3 }, null, 1, 'sunder,enfeeble,pierce,windup',
        ['It wears the cook\'s apron. The cook did not hand it over.', 'Носить фартух кухаря. Кухар його не віддавав.'], ['The Cook\'s Frozen Apron', 'Замерзлий фартух кухаря', 'chest', 'medium', { str: 1, vit: 2 }]],
      ['cellar_ice_golem', 32, ['Cellar Ice Golem', 'Льодяний голем із льоху'], 'frost', { frost: 0.35, fire: -0.3 }, null, 1, 'barrier,sunder,pierce,windup,guard',
        ['The masons cut blocks out of the glacier. The glacier cut back.', 'Каменярі різали брили з льодовика. Льодовик теж уміє різати.'], ['Ice Golem Maul', 'Молот льодяного голема', 'weapon', 'blunt2', { str: 3, vit: 1 }]],
    ],
    keep: [['Meat Porter\'s Mitts', 'Рукавиці носія мʼяса', 'hands', 'heavy', { str: 1, vit: 2 }], ['Key to the Good Cellar', 'Ключ від доброго льоху', 'necklace', '', { vit: 2, resolve: 2 }]] },
  { id: 'hh_val_menagerie', city: 'crownwatch', tiers: [4, 5], name: ['The King\'s Menagerie', 'Королівський звіринець'],
    desc: ['The kings of Valdremar kept rare beasts behind the orchard, to show to guests. When the thorns came the keepers ran, and nobody thought of the doors.', 'Королі Вальдремару тримали за садом рідкісних звірів, щоб показувати гостям. Коли прийшли терни, доглядачі втекли, а про двері ніхто не згадав.'],
    paid: ['The Crown still owns every beast in the book, and wants none of them back.', 'За книгою звірі досі належать Короні, і жодного вона не хоче назад.'],
    mobs: [
      ['court_panther', 23, ['Court Panther', 'Придворна пантера'], 'physical', { physical: 0.1, fire: -0.2 }, null, 1, 'bleed,flurry,pierce,windup',
        ['She had a silver collar and a name. She kept the collar.', 'Мала срібний нашийник та імʼя. Нашийник залишила собі.'], ['Court Panther Mantle', 'Накидка придворної пантери', 'shoulders', 'light', { agi: 2, dex: 1 }]],
      ['clipped_gryphon', 27, ['Clipped Gryphon', 'Підрізаний грифон'], 'physical', { lightning: 0.2, poison: -0.2 }, null, 1, 'sunder,flurry,pierce,windup',
        ['They clipped its wings. Nobody offered to clip the rest.', 'Крила йому підрізали. Решту підрізати ніхто не зголосився.'], ['Clipped Gryphon Bow', 'Лук підрізаного грифона', 'weapon', 'bow', { dex: 3, agi: 1 }]],
      ['thorn_gamekeeper', 32, ['Thornbound Gamekeeper', 'Оплетений терном єгер'], 'physical', { physical: 0.15, fire: -0.25 }, null, 1, 'bleed,sunder,pierce,windup,guard',
        ['He still makes his rounds. The brambles carry him.', 'Він досі робить обхід. Несе його терня.'], ['Gamekeeper\'s Catch Pole', 'Ловча жердина єгеря', 'weapon', 'pole2', { str: 3, vit: 1 }]],
      ['topiary_hulk', 37, ['Topiary Thorn-Hulk', 'Стрижений терновий велет'], 'poison', { poison: 0.25, fire: -0.3 }, null, 1, 'poison,mend,pierce,windup,guard',
        ['The gardeners cut it as a lion, then as a stag, then as a bishop. It has made up its own mind.', 'Садівники стригли його левом, тоді оленем, тоді єпископом. Тепер він вирішує сам.'], ['Topiary Breastplate', 'Стрижений нагрудник', 'chest', 'heavy', { str: 1, vit: 2 }]],
    ],
    keep: [['Keeper\'s Feeding Gauntlets', 'Рукавиці годувальника', 'hands', 'heavy', { vit: 2, resolve: 1 }], ['Collar with a Name on It', 'Нашийник з імʼям', 'necklace', '', { vit: 2, resolve: 1, str: 1 }]] },
  { id: 'hh_ash_graves', city: 'ashcross', tiers: [5, 6], name: ['The Paid Graves', 'Оплачені могили'],
    desc: ['Behind the Paupers\' Field lie those who could pay. The gate is gilded and the grass is cut, and nobody living has held the scythe for forty years.', 'За Полем вбогих лежать ті, хто міг заплатити. Брама позолочена, трава скошена, і вже сорок років косу не тримав ніхто живий.'],
    paid: ['The families pay well for quiet graves and ask for no names.', 'Родини добре платять за тихі могили й не питають імен.'],
    mobs: [
      ['marble_gargoyle', 29, ['Marble Gargoyle', 'Мармурова гаргуйля'], 'physical', { physical: 0.2, shadow: -0.2 }, null, 1, 'sunder,barrier,pierce,windup,guard',
        ['It was paid to look fierce. It takes the work seriously.', 'Їй заплатили, щоб мала лютий вигляд. Вона ставиться до роботи серйозно.'], ['Marble Gargoyle Pauldrons', 'Наплічники мармурової гаргуйлі', 'shoulders', 'heavy', { str: 1, vit: 2 }]],
      ['skeleton_valet', 31, ['Skeleton Valet', 'Скелет-камердинер'], 'physical', { shadow: 0.2, lightning: -0.2 }, 'undead', 1, 'bleed,flurry,pierce,windup',
        ['Buried with his master, as agreed. He was not asked when it was agreed.', 'Похований разом із паном, як домовлено. Коли домовлялися, його не питали.'], ['The Valet\'s White Gloves', 'Білі рукавички камердинера', 'hands', 'robe', { intellect: 2, spirit: 1 }]],
      ['hired_mourner', 33, ['Hired Mourner', 'Наймана плакальниця'], 'shadow', { shadow: 0.3, fire: -0.25 }, 'undead', 4, 'enfeeble,drain,pierce,windup,rally',
        ['Paid for an hour of weeping. Nobody came to tell her that the hour was up.', 'Їй заплатили за годину плачу. Ніхто не прийшов сказати, що година минула.'], ['The Mourner\'s Black Veil', 'Чорна вуаль плакальниці', 'head', 'robe', { spirit: 2, intellect: 1 }]],
      ['gilded_revenant', 36, ['Gilded Revenant', 'Позолочений вихідець'], 'physical', { physical: 0.15, lightning: -0.25 }, 'undead', 1, 'sunder,steal,pierce,windup,guard',
        ['They told him that he could not take it with him. He is wearing it.', 'Йому казали, що із собою нічого не забереш. Він усе це носить на собі.'], ['Gilded Revenant Blade', 'Клинок позолоченого вихідця', 'weapon', 'slash2', { str: 3, vit: 1 }]],
    ],
    keep: [['Boots Worn Once', 'Чоботи, взуті один раз', 'feet', 'heavy', { vit: 2, str: 1 }], ['The Ring That Stayed On', 'Перстень, що не знявся', 'ring', '', { vit: 2, resolve: 1, dex: 1 }]] },
  { id: 'hh_var_flues', city: 'emberdeep', tiers: [6], name: ['The Old Flues', 'Старі димоходи'],
    desc: ['The flues of the first forges run for miles behind the walls of Emberdeep. Every spring somebody is sent in to sweep them, and then somebody else is sent in to look for him.', 'Димоходи перших горнів тягнуться за мурами Жарової Глибіні на цілі милі. Щовесни когось посилають їх чистити, а потім ще когось, шукати першого.'],
    paid: ['The forges draw badly, and the masters blame whatever sits in the chimney.', 'Горни погано тягнуть, і майстри винять тих, хто сидить у димарі.'],
    mobs: [
      ['flue_bat', 32, ['Flue Bat', 'Димохідний кажан'], 'physical', { fire: 0.2, frost: -0.2 }, 'flock', 1, 'drain,bleed,pierce,windup',
        ['Black, silent, and very bad for the lungs.', 'Чорний, тихий і дуже шкідливий для легень.'], ['Flue Bat Cloak', 'Плащ із димохідного кажана', 'shoulders', 'light', { agi: 2, dex: 1 }]],
      ['soot_salamander', 35, ['Soot Salamander', 'Сажова саламандра'], 'fire', { fire: 0.35, frost: -0.3 }, null, 1, 'burn,flurry,pierce,windup',
        ['The only tenant who never complained about the heat.', 'Єдина мешканка, яка ніколи не скаржилася на спеку.'], ['Soot Salamander Boots', 'Чоботи із сажової саламандри', 'feet', 'light', { agi: 1, dex: 1, vit: 1 }]],
      ['dwarf_sweep', 38, ['Lost Dwarf Sweep', 'Заблуканий гном-сажотрус'], 'physical', { physical: 0.15, shadow: -0.2 }, 'outlaw', 1, 'burn,sunder,pierce,windup,rally',
        ['He went in with a brush and a candle. He ate the candle in the first year.', 'Зайшов зі щіткою та свічкою. Свічку зʼїв ще першого року.'], ['The Sweep\'s Iron Brush', 'Залізна щітка сажотруса', 'weapon', 'pole1', { str: 2, vit: 1 }]],
      ['clinker_golem', 41, ['Clinker Golem', 'Жужільний голем'], 'fire', { fire: 0.4, frost: -0.3 }, null, 1, 'burn,barrier,pierce,windup,guard',
        ['Everything that would not burn, standing up to complain.', 'Усе, що не захотіло горіти, встало поскаржитися.'], ['Clinker Golem Shield', 'Щит із жужільного голема', 'shield', '', { vit: 2, resolve: 1 }]],
    ],
    keep: [['The Sweep\'s Black Hat', 'Чорний капелюх сажотруса', 'head', 'light', { dex: 1, agi: 1, vit: 1 }], ['Candle Stub of the First Sweep', 'Недогарок першого сажотруса', 'artifact', '', { vit: 2, resolve: 1, spirit: 1 }]] },
];

/** The line of the guide that names them. */
const GUIDE = [[
  "<strong>Close to home.</strong> Two hunting places lie behind the gate of every capital: a field for levels 6 to 10, and behind it a harder one. At Aurelis it is the Sunken Baths (levels 11 to 17), at Lirethal the Singing Rows (19 to 29), at Saltgrave the Flooded Warehouses (21 to 32), at Skarnhold the Ice Cellars (22 to 32), at Crownwatch the King's Menagerie (23 to 37), at Ashcross the Paid Graves (29 to 36) and at Emberdeep the Old Flues (32 to 41).",
  '<strong>Близько до дому.</strong> За брамою кожної столиці є два місця для полювання: поле для рівнів 6 до 10, а за ним важче місце. Біля Авреліса це Засипані лазні (рівні 11 до 17), біля Ліретала Співучі ряди (19 до 29), біля Солоної Могили Затоплені склади (21 до 32), біля Скарнгольда Льодові льохи (22 до 32), біля Коронної Варти Королівський звіринець (23 до 37), біля Попелохрестя Оплачені могили (29 до 36), а біля Жарової Глибіні Старі димоходи (32 до 41).',
]];

const q = (s) => (s === null ? 'null' : `'${String(s).replace(/'/g, "''")}'`);
const uk = new Map(), problems = [];
const say = (en, ua) => {
  if (uk.has(en)) problems.push(`twice: "${en}"`);
  if (/[—–]/.test(en + ua) || ua.includes("'")) problems.push(`a dash or a wrong apostrophe: "${en}"`);
  uk.set(en, ua);
  return en;
};
const places = [], mobs = [], items = [], paid = [], tiers = [];
for (const p of PLACES) {
  const [en, ua] = p.name, lvl = p.mobs[0][1];
  places.push(`(${[p.id, p.city, say(en, ua), say(...p.desc)].map(q).join(', ')}, ${lvl})`);
  for (const t of p.tiers) tiers.push(`(${q(p.id)}, ${t})`);
  for (const [id, l, [name, nameUk], dmg, resist, pack, reach, moves, word, [iname, iua, slot, typ, seed]] of p.mobs) {
    const [hp, atk] = STRONG[l];
    mobs.push(`(${[id, p.id, say(name, nameUk)].map(q).join(', ')}, ${l}, ${hp}, ${atk}, ${q(dmg)}, ${q(JSON.stringify(resist))}, ${q(pack)}, ${reach}, '{${moves}}', ${q(say(...word))})`);
    items.push(`(${[`sig_${id}`, say(iname, iua), slot, typ, 'common'].map(q).join(', ')}, ${l}, ${q(JSON.stringify(seed))}, ${q(say(`Only the ${name} of ${en} drops this.`, `Здобич лише з одного ворога: ${nameUk} (${ua}).`))}, null, ${q(id)}, 0.03)`);
  }
  p.keep.forEach(([iname, iua, slot, typ, seed], i) => {
    const flavor = i ? say(`A keepsake of ${en}. Any monster there may carry one, but seldom.`, `Памʼятка з місця «${ua}». Її може мати будь-який тамтешній ворог, але рідко.`)
      : say(`Made and worn only around ${en}; any monster there may drop it.`, `Таке роблять і носять лише тут: ${ua}. Може випасти з будь-якого тамтешнього ворога.`);
    items.push(`(${[`loc_${p.id}_${i + 1}`, say(iname, iua), slot, typ, i ? 'rare' : 'uncommon'].map(q).join(', ')}, ${lvl + (i ? 3 : 1)}, ${q(JSON.stringify(seed))}, ${q(flavor)}, ${q(p.id)}, null, ${i ? 0.0075 : 0.02})`);
  });
  paid.push(`(${[`hunt_${p.id}`, p.id, say(`Bounty: ${en}`, `Винагорода: ${ua}`), say(`${p.paid[0]} Fifteen wins at ${en}.`, `${p.paid[1]} Пʼятнадцять перемог, місце «${ua}».`)].map(q).join(', ')}, ${lvl})`);
}
const keys = new Set(buildCatalog(fileURLToPath(new URL('../', import.meta.url))).ui.map((k) => k[0]));
for (const [en] of GUIDE) if (!keys.has(en)) problems.push(`not in the interface: "${en.slice(0, 60)}"`);
if (problems.length) { console.error(problems.join('\n')); process.exit(1); }

/** Printed by scripts/placegen.ts, see docs/DEVELOPMENT.md (Places inside lands). */
const SPOTS = [
  ['hh_ash_graves', 'ashcross_land', -1.054, 0.937], ['hh_kal_cellars', 'skarnhold_land', -1.233, 0.214], ['hh_sun_baths', 'aurelis_land', -0.344, 1.098],
  ['hh_dusk_stores', 'saltgrave_land', -1.432, -0.862], ['hh_val_menagerie', 'crownwatch_land', -0.679, 0.854], ['hh_var_flues', 'emberdeep_land', -1.182, -0.643],
  ['hh_syl_rows', 'lirethal_land', -0.766, -0.768],
];

writeFileSync(new URL('../supabase/migrations/0330_second_door.sql', import.meta.url), `-- A second door behind every capital. Generated by scripts/seconddoor.mjs; do not edit by hand.
--
-- Between the field at the gate (levels 6 to 10) and the lands of the higher levels every kingdom had a hole: for some levels the nearest fair
-- fight in an own land or one without a crown was one to three hours away on foot. Now one more hunting place lies behind the field at the
-- gate of each capital, two minutes from the city, with four monsters for the levels that were missing there, loot of its own and a bounty
-- on the city's board. (tests/db/home_hunting.test.mjs)
-- It runs in one transaction and may be run again.

drop table if exists pg_temp.tv_sd_place, pg_temp.tv_sd_mon, pg_temp.tv_sd_loot;
create temp table tv_sd_place (id text primary key, city text, name text, description text, lvl int);
create temp table tv_sd_mon (id text primary key, zone text, name text, lvl int, hp int, atk int, dmg text, resist jsonb, pack text, reach int, moves text[], flavor text);
create temp table tv_sd_loot (id text primary key, name text, slot text, typ text, rarity text, lvl int, seed jsonb, flavor text, zone_id text, monster_id text, chance numeric);
insert into tv_sd_place values
${places.join(',\n')};
insert into tv_sd_mon values
${mobs.join(',\n')};
insert into tv_sd_loot values
${items.join(',\n')};

-- ---------------------------------------------------------------- the places
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region)
select p.id, p.name, p.description, p.lvl, 18, 4320 + row_number() over (order by p.lvl, p.id), false, c.region
  from tv_sd_place p join public.zones c on c.id = p.city and c.city
on conflict (id) do update set name = excluded.name, description = excluded.description;
insert into public.zone_paths (a, b, seconds)
select 'hh_' || p.city, p.id, 75 from tv_sd_place p
 where exists (select 1 from public.zones z where z.id = p.id) and exists (select 1 from public.zones z where z.id = 'hh_' || p.city)
   and not exists (select 1 from public.zone_paths x where p.id in (x.a, x.b));
${SPOTS.length ? `-- Where each place stands in the land on the map (laid out by scripts/placegen.ts; saved spots are never moved).
insert into public.place_spots (key, region, dx, dy)
select v.key, v.region, v.dx, v.dy
  from (values ${SPOTS.map(([k, r, x, y]) => `(${q(k)}, ${q(r)}, ${x}, ${y})`).join(', ')}) v(key, region, dx, dy)
 where exists (select 1 from public.zones z where z.id = v.key)
on conflict (key) do nothing;
` : ''}
-- ---------------------------------------------------------------- the monsters
do $$ begin
  if exists (select 1 from tv_sd_mon m join public.monsters o on o.id = m.id and o.zone_id <> m.zone) then raise exception 'a monster id is taken'; end if;
end $$;
insert into public.monsters (id, zone_id, name, level, hp, atk, kind, flavor, dmg_type, resist, reach, move, traits, moves, move_every, pack, pack_max, pack_chance)
select m.id, m.zone, m.name, m.lvl, m.hp, m.atk, 'normal', m.flavor, m.dmg, m.resist, m.reach, 1, '{}', m.moves, 2, m.pack, 0, 0
  from tv_sd_mon m where exists (select 1 from public.zones z where z.id = m.zone)
on conflict (id) do update set name = excluded.name, flavor = excluded.flavor;

-- ---------------------------------------------------------------- the loot: plain pieces of the tier, two of the place, one of each monster
insert into public.zone_loot (zone_id, item_id, chance)
select t.zone, i.id, 0.01
  from (values ${tiers.join(', ')}) t(zone, tier)
  cross join unnest(array['feet', 'hands', 'head', 'legs', 'shoulders']) s(slot)
  join public.item_templates i on i.id = s.slot || '_t' || t.tier
 where exists (select 1 from public.zones z where z.id = t.zone) and not exists (select 1 from public.zone_loot x where x.zone_id = t.zone)   -- once: a later migration may name them otherwise
on conflict (zone_id, item_id) do nothing;
do $$
declare r record; t public.item_templates; base public.item_templates;
begin
  for r in select * from tv_sd_loot u where not exists (select 1 from public.item_templates i where i.id = u.id) order by lvl, id loop
    base := null;
    if r.typ <> '' or r.slot = 'shield' then
      select it.* into base from public.item_templates it
       where it.slot = r.slot and it.rarity = 'trash' and it.base_id is null
         and coalesce(it.wtype, it.armor_type, '') = r.typ
         and exists (select 1 from public.shop_stock s where s.item_id = it.id)
       order by (it.min_level <= r.lvl) desc, abs(it.min_level - r.lvl), it.id ~ '^shop_(heavy|medium|light|robe)_' desc, it.id !~ 'spiked' desc, it.id limit 1;
      if base.id is null then raise exception 'no plain % %', r.slot, r.typ; end if;
    end if;
    t := jsonb_populate_record(coalesce(base, null::public.item_templates),
      jsonb_build_object('id', r.id, 'name', r.name, 'slot', r.slot, 'rarity', r.rarity, 'min_level', r.lvl,
        'flavor', r.flavor, 'str', 0, 'dex', 0, 'agi', 0, 'intellect', 0, 'spirit', 0, 'vit', 0, 'resolve', 0,
        'atk', coalesce(base.atk, 0), 'def', coalesce(base.def, 0), 'value', 1)
      || case when base.id is null then jsonb_build_object('speed', 0, 'capacity', 0, 'belt_uses', 0, 'belt_carry', 0,
             'mount_speed', 0, 'req_str', 0, 'req_agi', 0, 'req_int', 0, 'req_dex', 0, 'spell_power', 0, 'ammo', 0,
             'prof_level', 0, 'spikes', 0, 'res_capacity', 0, 'mods', '{}'::jsonb, 'made_value', 0) else '{}'::jsonb end
      || (select coalesce(jsonb_object_agg(key, value::int), '{}'::jsonb) from jsonb_each_text(r.seed)));
    insert into public.item_templates select t.* on conflict (id) do nothing;
    perform public.named_item_fit(r.id);
    update public.item_templates set value = greatest(1, round(value * 0.7)) where id = r.id;
  end loop;
end $$;
insert into public.monster_loot (monster_id, item_id, chance)
select l.monster_id, l.id, l.chance from tv_sd_loot l join public.monsters m on m.id = l.monster_id
on conflict (monster_id, item_id) do nothing;
insert into public.zone_loot (zone_id, item_id, chance)
select l.zone_id, l.id, l.chance from tv_sd_loot l join public.zones z on z.id = l.zone_id
on conflict (zone_id, item_id) do nothing;

-- ---------------------------------------------------------------- a bounty for each place, paid like the others
insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, land)
select b.id, 'board', b.title, b.intro, b.lvl - 1, 'zone', b.target, 15, b.lvl, public.quest_gold('zone', 15, b.lvl, false), public.quest_xp('zone', 15, b.lvl, false), true, 100 + b.lvl, z.region
  from (values
${paid.join(',\n')}
  ) b(id, target, title, intro, lvl) join public.zones z on z.id = b.target
on conflict (id) do update set title = excluded.title, intro = excluded.intro;

-- ---------------------------------------------------------------- Ukrainian (${uk.size + GUIDE.length}; keyed by the English text)
with t(sec, k, uk) as (values
${[...[...uk].map((x) => ['content', ...x]), ...GUIDE.map((x) => ['ui', ...x])].map((x) => `(${x.map(q).join(', ')})`).join(',\n')}
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, t.sec, t.k, t.uk, t.k, 'v0.42.0 migration' from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.updated_by like '%migration' and translations.text is distinct from excluded.text   -- an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
`);
console.log(`${PLACES.length} places, ${mobs.length} monsters, ${items.length} items, ${paid.length} bounties, ${uk.size} texts, ${SPOTS.length} spots`);
