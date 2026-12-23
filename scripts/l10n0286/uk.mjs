// v0.37.8: the Ukrainian texts of reforging. UI = [English key, Ukrainian], CODE = [code, Ukrainian, English], CONTENT = [English, Ukrainian].
export const UI = [
  // the page
  ['Reforge', 'Перекування'],
  ['Reforging takes a piece one tier up. It never fails, and everything on the piece stays: rarity, quality, bonuses, enchantments, runes, temper and heart.', 'Перекування піднімає річ на один ранг. Воно завжди вдається, і все на речі лишається: рідкість, якість, бонуси, зачарування, руни, гарт і серце.'],
  ['Everything that could be reforged here is worn. Take a piece off first.', 'Усе, що тут можна перекувати, зараз на вас. Спершу зніміть річ.'],
  ['There is nothing in your bag that could be reforged here.', 'У вашій сумці немає нічого, що можна було б тут перекувати.'],
  ['What you wear is not listed. Take a piece off to reforge it.', 'Того, що на вас, у списку немає. Зніміть річ, щоб перекувати її.'],
  ['Looking at the piece…', 'Оглядаємо річ…'],
  ['Before and after', 'До і після'],
  ['After', 'Після'],
  ['Item level', 'Рівень предмета'],
  ['Stays as it is:', 'Лишається як є:'],
  ["You can't wear it yet: it asks for {0}.", 'Ви ще не зможете це носити: потрібно {0}.'],
  ['Keep the +{0} of the smith', 'Зберегти +{0} від коваля'],
  [': {0} gold of the price', ': {0} золота з ціни'],
  ['Reforge it', 'Перекувати'],
  ['Reforged: {0}.', 'Перековано: {0}.'],
  ['reforged', 'перековано'],
  ['reforged from {0}', 'перековано з «{0}»'],
  // the guide
  ['⚒ Reforging: a piece you love grows with you', '⚒ Перекування: улюблена річ росте разом із вами'],
  ['Reforging takes a piece <strong>one tier up</strong>. It never fails, and you can do it again and again, up to the last tier. You find it in the <strong>Reforge</strong> tab: weapons, shields and armor at the Melee, Ranged and Arcane Workshop, rings, necklaces and artifacts at the Jewelry Workshop.', 'Перекування піднімає річ <strong>на один ранг</strong>. Воно завжди вдається, і робити це можна знову й знову, аж до останнього рангу. Шукайте вкладку <strong>«Перекування»</strong>: зброя, щити й броня в майстернях зброї ближнього бою, дальнього бою й чародійства, персні, намиста й артефакти в ювелірній майстерні.'],
  ['<strong>What stays:</strong> rarity, quality, bonuses, enchantments, runes, the temper, the heart, the name of the maker and the +N of the smith. Attributes and armor on it grow with the new level, most percentages stay as they are. A temper and a heart grow with the tier, as always.', "<strong>Що лишається:</strong> рідкість, якість, бонуси, зачарування, руни, гарт, серце, ім'я майстра і +N від коваля. Характеристики й броня на речі ростуть із новим рівнем, більшість відсотків не змінюється. Гарт і серце ростуть із рангом, як завжди."],
  ['<strong>What it becomes:</strong> a piece made after a pattern becomes the next pattern, so an Iron Sword turns into a Silver Sword. A piece with a name of its own keeps the name and becomes as strong as a piece of the new level.', '<strong>Чим вона стає:</strong> річ, зроблена за кресленням, стає річчю за наступним кресленням: залізний меч перетворюється на срібний. Річ із власною назвою зберігає назву й стає такою сильною, як річ нового рівня.'],
  ['<strong>Price:</strong> twice the materials and twice the gold of the pattern it goes by, of the new tier. If the smith has improved the piece, you also pay what the same +N would cost more on the new tier. You can leave the +N behind and save that gold.', '<strong>Ціна:</strong> удвічі більше матеріалів і вдвічі більше золота, ніж за відповідним кресленням нового рангу. Якщо коваль уже покращив річ, ви також доплачуєте різницю: на новому ранзі такий самий +N коштує дорожче. Від +N можна відмовитися й заощадити це золото.'],
  ['<strong>Skill:</strong> the same trade and level as for making a piece of the new tier. It teaches twice as much as making one.', '<strong>Навичка:</strong> те саме ремесло й той самий рівень, що й для виготовлення речі нового рангу. Досвіду дає вдвічі більше, ніж виготовлення.'],
  ['<strong>To wear it</strong> you need the level and the attributes of the new tier. The table shows this before you pay. A worn piece has to come off first.', '<strong>Щоб носити її</strong>, потрібні рівень і характеристики нового рангу. Таблиця покаже це до оплати. Річ, яка на вас, спершу треба зняти.'],
  ['<strong>Selling:</strong> the Junk Dealer pays for a reforged piece what he paid before. Other players decide for themselves.', '<strong>Продаж:</strong> Лахмітник платить за перековану річ стільки ж, скільки й раніше. Інші гравці вирішують самі.'],
  ['Tools, belts, backpacks and mounts cannot be reforged. In your own workshop there is no fee for the work, but it takes a workshop good enough for the new tier.', 'Інструменти, пояси, рюкзаки й їздових тварин перекувати не можна. У власній майстерні за роботу не платять, але вона має бути достатньо доброю для нового рангу.'],
  // the news
  ['Reforging', 'Перекування'],
  ['Reforging: take a piece you love one tier up. It keeps its rarity, quality, bonuses, enchantments, runes, temper, heart and the +N of the smith. It never fails, and you can do it again up to the last tier.', 'Перекування: підніміть улюблену річ на один ранг. Вона зберігає рідкість, якість, бонуси, зачарування, руни, гарт, серце і +N від коваля. Це завжди вдається, і повторювати можна аж до останнього рангу.'],
  ['A piece made after a pattern becomes the next pattern: an Iron Sword turns into a Silver Sword. A piece with a name of its own keeps its name and becomes as strong as a piece of the new level.', 'Річ, зроблена за кресленням, стає річчю за наступним кресленням: залізний меч перетворюється на срібний. Річ із власною назвою зберігає її й стає такою сильною, як річ нового рівня.'],
  ['You find it in the new Reforge tab. Weapons, shields and armor go to the Melee, Ranged or Arcane Workshop, rings, necklaces and artifacts to the Jewelry Workshop.', 'Шукайте нову вкладку «Перекування». Зброю, щити й броню несіть до майстерень зброї ближнього бою, дальнього бою чи чародійства, персні, намиста й артефакти до ювелірної майстерні.'],
  ['It costs twice the materials and twice the gold of making a piece of the new tier, and asks for the same skill. For a piece the smith has improved you also pay what the +N would cost more, or you leave the +N behind.', 'Це коштує вдвічі більше матеріалів і вдвічі більше золота, ніж виготовити річ нового рангу, і потребує тієї самої навички. За річ, яку покращив коваль, ви також доплачуєте різницю в ціні +N або відмовляєтеся від нього.'],
  ['The page shows every number before and after, what stays as it is, and whether you can wear the new piece.', 'Сторінка показує кожне число до і після, що лишається як є і чи зможете ви носити нову річ.'],
  ['The Junk Dealer pays for a reforged piece what he paid before. It is made to be worn, not to be sold to him.', 'Лахмітник платить за перековану річ стільки ж, скільки й раніше. Її роблять, щоб носити, а не щоб продавати йому.'],
  ['Comparing two pieces now shows every bonus, also Dexterity, Spirit, Resolve, resistances, tempers and hearts. Before, some lines were missing.', 'Порівняння двох речей тепер показує кожен бонус, також вправність, дух, рішучість, опори, гарт і серце. Раніше деяких рядків бракувало.'],
  ['Item cards in your bag now show how far the smith has improved a piece.', 'Картки речей у вашій сумці тепер показують, наскільки коваль покращив річ.'],
  ['You reforge {0}. It is {1} now, of tier {2}.', 'Ви перекували «{0}». Тепер це «{1}», ранг {2}.'],
];
export const CODE = [
  ['e_reforge_none', 'Жодна майстерня не може перекувати «{0}»', 'No workshop can reforge {0}'],
  ['e_reforge_skill', 'Щоб перекувати «{0}», треба {1} {2} (у вас {3})', 'To reforge {0} you need {1} {2} (you have {3})'],
  ['e_reforge_top', '«{0}»: це вже останній ранг', '{0} is of the last tier already'],
  ['e_reforge_worn', 'Спершу зніміть «{0}»', 'Take {0} off first'],
];
export const CONTENT = [];
