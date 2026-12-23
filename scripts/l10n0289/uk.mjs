// v0.38.0: the Ukrainian texts of the shapes of weapons and shields. UI = [English key, Ukrainian], CODE = [code, Ukrainian, English], CONTENT = [English, Ukrainian].
// The names of the shapes and of their materials stand in scripts/shapes/data.mjs: "Bronze {0}" and "Sabre" make "Шабля з бронзи" (lib/i18n).
import { ARMOR, rows, WORDS } from '../shapes/data.mjs';

export const UI = [
  // the forge
  ['Shape', 'Форма'],
  ['its look, a plus and a minus', 'вигляд, плюс і мінус'],
  ['One pattern, several shapes. Each has a name and a look of its own, gives something and takes something: none is simply better than another.', 'Одне креслення, кілька форм. Кожна має власну назву й вигляд, щось дає і щось забирає: жодна не є просто кращою за іншу.'],
  ['All shapes take the same materials and need the same strength to be used. More skill opens more of them.', 'На всі форми йдуть однакові матеріали, і для них потрібна однакова сила. Що вища навичка, то більше форм відкрито.'],
  ['Reforging keeps the shape, and a town order takes the piece in any shape.', 'Перекування зберігає форму, а замовлення міста приймає річ у будь-якій формі.'],
  ['To make a {0} you need {1} {2} (you have {3})', 'Щоб зробити «{0}», треба {1} {2} (у вас {3})'],
  ['The plain shape: nothing more, nothing less.', 'Звичайна форма: ні більше, ні менше.'],
  ['The plain shape', 'Звичайна форма'],
  ['opens at {0} {1}', 'відкриється: {0} {1}'],
  ['skill {0}', 'навичка {0}'],
  ['{0}% more attack', 'на {0}% більше атаки'],
  ['{0}% less attack', 'на {0}% менше атаки'],
  ['{0}% more attack and spell power', 'на {0}% більше атаки й сили чар'],
  ['{0}% less attack and spell power', 'на {0}% менше атаки й сили чар'],
  ['{0}% more spell power', 'на {0}% більше сили чар'],
  ['{0}% less spell power', 'на {0}% менше сили чар'],
  ['{0}% more armor', 'на {0}% більше броні'],
  ['{0}% less armor', 'на {0}% менше броні'],
  // the plain shapes
  ['Sword', 'Меч'], ['Greatsword', 'Дворучний меч'], ['Mace', 'Булава'], ['Maul', 'Кувалда'], ['Dagger', 'Кинджал'], ['Warpick', 'Клевець'], ['Spear', 'Спис'], ['Halberd', 'Алебарда'], ['Knuckles', 'Кастети'],
  ['Spiked Gauntlets', 'Шипасті рукавиці'], ['Chain Blade', 'Ланцюгове лезо'], ['Scythe', 'Коса'], ['Clock Hand', 'Годинникова стрілка'], ['Grave Spade', 'Заступ'], ['Trident', 'Тризуб'], ['Twinblade', 'Двоклинок'],
  ['Vowblade', 'Меч клятви'], ['Banner Spear', 'Спис зі стягом'], ['Quill', 'Перо'], ['Bow', 'Лук'], ['Crossbow', 'Арбалет'], ['Quarterstaff', 'Бойова жердина'], ['Staff', 'Посох'], ['Wand', 'Жезл'], ['Totem', 'Тотем'],
  ['Lute', 'Лютня'], ['Deck of Cards', 'Колода карт'], ['Codex', 'Кодекс'], ['Spiked Shield', 'Щит із шипами'],
  // the guide
  ['⚔ Shapes: one pattern, many weapons', '⚔ Форми: одне креслення, багато зброї'],
  ['Every weapon and shield of the workshops can be made in <strong>several shapes</strong>. A Steel Sword can be a Steel Sabre, a Steel Falchion or a Steel Broadsword. You pick the shape in the forge window, right under the kind of piece you make.', 'Кожну зброю й кожен щит у майстернях можна зробити в <strong>кількох формах</strong>. Замість сталевого меча може вийти шабля, фальшіон або палаш зі сталі. Форму обирають у вікні кузні, одразу під тим, що саме ви робите.'],
  ['<strong>Each shape gives something and takes something.</strong> A sabre is quick but hits less hard, a broadsword the other way round. No shape is simply the best one: take the one that fits your hero.', "<strong>Кожна форма щось дає і щось забирає.</strong> Шабля швидка, але б'є слабше, палаш навпаки. Найкращої форми немає: беріть ту, що пасує вашому герою."],
  ['<strong>What stays the same:</strong> the materials, the fee, the level, the attributes you need, the skills of that weapon and what the Junk Dealer pays.', '<strong>Що лишається однаковим:</strong> матеріали, плата, рівень, потрібні характеристики, уміння цієї зброї і те, скільки платить Лахмітник.'],
  ['<strong>Skill opens them:</strong> the plain shape is always there, the next ones open at 5, 15, 25, 40 and 55 in the trade. The skill counts, not the tier: a master can make a Bronze Cutlass.', '<strong>Форми відкриває навичка:</strong> звичайна доступна завжди, наступні відкриваються на 5, 15, 25, 40 і 55 рівні ремесла. Рахується навичка, а не ранг: майстер може зробити й абордажну шаблю з бронзи.'],
  ['<strong>The plus grows with quality:</strong> a Masterwork falchion wounds deeper with critical hits than a crude one. Only attack speed is the same for all. A temper, a heart, enchantments and runes work on every shape.', '<strong>Плюс росте з якістю:</strong> критичні удари фальшіона найвищої якості болючіші, ніж грубого. Лише швидкість атаки в усіх однакова. Гарт, серце, чари й руни діють на кожній формі.'],
  ['<strong>Later:</strong> reforging keeps the shape, so an Iron Sabre becomes the sabre of the next tier. A town order for a sword takes a sabre too. The shape of a finished piece cannot be changed.', '<strong>Згодом:</strong> перекування зберігає форму, тож шабля із заліза стає шаблею наступного рангу. Замовлення міста на меч приймає і шаблю. Форму готової речі змінити не можна.'],
  // the news
  ['Sabres, Flails and Harps', 'Шаблі, кистені й арфи'],
  ['One pattern, many weapons: everything the workshops make as a weapon or a shield now comes in several shapes. A sword can be a sabre, a battle axe, a falchion, a broadsword or a cutlass. There are 104 new shapes, each with its own name and its own drawing.', 'Одне креслення, багато зброї: уся зброя і всі щити з майстерень тепер мають кілька форм. Замість меча можна зробити шаблю, бойову сокиру, фальшіон, палаш чи абордажну шаблю. Нових форм 104, і в кожної своя назва та свій малюнок.'],
  ['Every shape gives something and takes something. A sabre is quicker but hits less hard, a flail strikes twice more often, a buckler helps you dodge but has less armor. None is simply the best one.', "Кожна форма щось дає і щось забирає. Шабля швидша, але б'є слабше, кистень частіше б'є двічі, баклер допомагає ухилятися, але має менше броні. Найкращої серед них немає."],
  ['You pick the shape in the forge window, right under the kind of piece you make. The materials, the fee, the level and the attributes you need stay the same.', 'Форму обирають у вікні кузні, одразу під тим, що саме ви робите. Матеріали, плата, рівень і потрібні характеристики лишаються ті самі.'],
  ['The plain shape is always open. The others open with your skill in the trade: at 5, 15, 25, 40 and 55.', 'Звичайна форма відкрита завжди. Решту відкриває навичка в ремеслі: на 5, 15, 25, 40 і 55 рівні.'],
  ['A temper, a heart, enchantments and runes work on every shape. Reforging keeps the shape, and a town order takes the piece in any shape.', 'Гарт, серце, чари й руни діють на кожній формі. Перекування зберігає форму, а замовлення міста приймає річ у будь-якій формі.'],
  ['New in the guide, under Gathering & crafting: Shapes, with a picture of every one.', 'Нове в посібнику, у розділі «Збиральництво й ремесла»: форми, з малюнком кожної.'],
];
export const CODE = [
  ['e_shape_none', 'Для «{0}» такої форми немає', 'There is no such shape for {0}'],
  ['e_shape_skill', 'Щоб зробити «{0}», треба {1} {2} (у вас {3})', 'To make a {0} you need {1} {2} (you have {3})'],
];
export const CONTENT = [...rows().filter((s) => !ARMOR[s.family]).map((s) => [s.name, s.uk]), ...[WORDS.metal, WORDS.wood, WORDS.hide].flat().map(([en, uk]) => [`${en} {0}`, `{0} ${uk}`])];
