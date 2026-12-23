// v0.38.1: the Ukrainian texts of the shapes of armor. UI = [English key, Ukrainian], CODE = [code, Ukrainian, English], CONTENT = [English, Ukrainian].
// The names of the shapes and of their materials stand in scripts/shapes/data.mjs: "Moonplate {0}" and "Great Helm" make "Великий шолом з місячної сталі" (lib/i18n).
import { ARMOR, rows, WORDS } from '../shapes/data.mjs';

export const UI = [
  // the plain shapes
  ...Object.values(ARMOR).map(([, plain]) => plain),
  // the guide
  ['Weapons and shields', 'Зброя й щити'], ['Heavy armor', 'Важка броня'], ['Medium armor', 'Середня броня'], ['Light armor', 'Легка броня'], ['Robes', 'Мантії'],
  ['⚔ Shapes: one pattern, many pieces', '⚔ Форми: одне креслення, багато речей'],
  ['Every weapon, shield and piece of armor from the workshops can be made in <strong>several shapes</strong>. A Steel Sword can be a Steel Sabre, a Steel Falchion or a Steel Broadsword, a Steel Helm can be a Steel Great Helm or a Steel Winged Helm. You pick the shape in the forge window, right under the kind of piece you make.', 'Кожну зброю, щит і частину броні в майстернях можна зробити в <strong>кількох формах</strong>. Замість сталевого меча може вийти шабля, фальшіон або палаш зі сталі, замість сталевого шолома великий чи крилатий шолом. Форму обирають у вікні кузні, одразу під тим, що саме ви робите.'],
  ['<strong>Each shape gives something and takes something.</strong> A sabre is quick but hits less hard, a broadsword the other way round. Shapes of armor give up some armor for something else, or take more armor and cost attack speed. No shape is simply the best one: take the one that fits your hero.', "<strong>Кожна форма щось дає і щось забирає.</strong> Шабля швидка, але б'є слабше, палаш навпаки. Форми обладунку віддають частину броні за щось інше або дають більше броні й забирають швидкість атаки. Найкращої форми немає: беріть ту, що пасує вашому герою."],
  ['<strong>What stays the same:</strong> the materials, the fee, the level, the attributes you need, the skills of a weapon and what the Junk Dealer pays.', '<strong>Що лишається однаковим:</strong> матеріали, плата, рівень, потрібні характеристики, уміння зброї і те, скільки платить Лахмітник.'],
  ['<strong>One shape only:</strong> masks, plumed helms, circlets, paper hats and the other special things for the head are patterns of their own.', '<strong>Лише одна форма:</strong> маски, шоломи з плюмажем, обручі, паперові капелюхи та інші особливі речі для голови мають власні креслення.'],
  // the news
  ['Great Helms, Kaftans and Wizard Hats', 'Великі шоломи, каптани й капелюхи чарівників'],
  ["Armor and robes have shapes now, as weapons and shields do: 80 new ones, each with its own name and its own drawing. A breastplate can be a lamellar, a field harness, a spiked or a winged cuirass. A robe can be a kaftan, a battle robe, a vestment, a rune robe or a stargazer's robe.", 'Броня й мантії теж мають форми, як зброя і щити: 80 нових, і в кожної власна назва та власний малюнок. Замість звичайної кіраси можна зробити ламелярний чи польовий обладунок, шипасту або крилату кірасу. Замість звичайної мантії каптан, бойову мантію, ризу, рунну мантію або мантію зоречота.'],
  ['A shape gives up a part of the armor for something else: critical hits, dodge, health, mana, stronger healing, thorns, less damage from the first blow. Or it gives more armor and costs a little attack speed.', "Форма віддає частину броні за щось інше: критичні удари, ухилення, здоров'я, ману, сильніше лікування, шипи, менше шкоди від першого удару. Або дає більше броні й забирає трохи швидкості атаки."],
  ['Every place on the body has at least three, so two heroes in Moonplate no longer have to look or fight the same. Mix them as you like.', "Для кожної частини тіла є щонайменше три форми, тож двоє героїв у латах з місячної сталі вже не мусять мати однаковий вигляд і битися однаково. Поєднуйте їх, як завгодно."],
  ['They open with your skill in the trade at 5, 15, 25, 40 and 55, and cost what the plain piece costs.', 'Вони відкриваються з навичкою в ремеслі: на 5, 15, 25, 40 і 55 рівні. Коштують стільки ж, скільки звичайна річ.'],
  ['Masks, plumed helms, circlets, paper hats and the other special things for the head stay as they are.', 'Маски, шоломи з плюмажем, обручі, паперові капелюхи та інші особливі речі для голови лишаються такими, як були.'],
  ['The page about shapes in the guide shows the armor too.', 'Сторінка про форми в посібнику показує і броню.'],
];
export const CODE = [];
export const CONTENT = [...rows().filter((s) => ARMOR[s.family]).map((s) => [s.name, s.uk]), ...[...WORDS.plate, ...WORDS.scale, ...WORDS.cloth].map(([en, uk]) => [`${en} {0}`, `{0} ${uk}`])];
