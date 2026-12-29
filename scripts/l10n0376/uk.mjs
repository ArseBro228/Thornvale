// v0.44.1: quivers, bolt pouches and shot bags, and the shorter names of the ammunition.
import { WORDS } from '../shapes/data.mjs';

export const UI = [
  ['Quivers and pouches', 'Сагайдаки й підсумки'],
  ['The auction house (from level 5) when someone lists one, or a direct trade with a hero standing beside you.', 'Аукціон (з 5 рівня), коли хтось виставить таку річ, або прямий обмін з героєм, що стоїть поруч.'],
  ['Gives {0} × {1}.', 'Дає {0} × {1}.'],
  ['The Junk Dealer pays about {0} gold for one that a hero made. Or list it at the auction house.', 'Скупник платить приблизно {0} золотих за річ, зроблену героєм. Або вистав її на аукціоні.'],
  ['The Junk Dealer pays about {0} gold for one that a hero made.', 'Скупник платить приблизно {0} золотих за річ, зроблену героєм.'],
  ['Ammunition storage', 'Сховище боєприпасів'],
  ['Quiver', 'Сагайдак'],
  ['Bolt pouch', 'Підсумок для болтів'],
  ['Shot bag', 'Сумка для куль'],
  ['No quiver', 'Без сагайдака'],
  ['No bolt pouch', 'Без підсумка'],
  ['No shot bag', 'Без сумки для куль'],
  ['No room: you carry {0} of {1}', 'Немає місця: у тебе {0} з {1}'],
  ['You carry up to 500 of each kind. A quiver, a bolt pouch and a shot bag raise that and help while you shoot their kind. They are made at the Ranged Workshop with Leatherworking, and players can sell them to each other.',
    'Кожного виду можна нести до 500 штук. Сагайдак, підсумок для болтів і сумка для куль збільшують це число й допомагають, поки ти стріляєш тим, що в них. Їх роблять у Стрілецькій майстерні (Шкіряна справа), а гравці можуть продавати їх одне одному.'],
  ['Nothing in your bag fits here. The Ranged Workshop makes them with Leatherworking, and other players sell them.', 'У сумці немає нічого, що сюди пасує. Їх роблять у Стрілецькій майстерні (Шкіряна справа), а ще їх продають інші гравці.'],
  ['Holds {0} arrows', 'Вміщує стріл: {0}'],
  ['Holds {0} bolts', 'Вміщує болтів: {0}'],
  ['Holds {0} shot', 'Вміщує куль: {0}'],
  ['+{0}% critical chance with arrows', '+{0}% шансу крита зі стрілами'],
  ['+{0}% armor ignored with bolts', '+{0}% броні ігнорується з болтами'],
  ['+{0}% stun chance with shot', '+{0}% шансу приголомшити кулями'],
  ['The Fletcher of any city sells arrows by the bundle, and the Ranged Workshop makes them.', 'Стрілороб у будь-якому місті продає стріли пучками, а ще їх роблять у Стрілецькій майстерні.'],
  ['Bows, crossbows, guns and arrows by the bundle. Bolts and shot you make yourself. A bow without arrows is a stick with opinions.', 'Луки, арбалети, вогнепальна зброя й стріли пучками. Болти й кулі роби сам. Лук без стріл це палиця з власною думкою.'],
  ['Consumables live in the pouch, arrows, bolts and shot in the ammunition slot with their quiver, bolt pouch and shot bag; none of it takes bag slots. The belt limits how many consumables you use per fight and carry.',
    'Витратні речі лежать у торбинці, а стріли, болти й кулі в комірці боєприпасів разом із сагайдаком, підсумком і сумкою для куль; ніщо з цього не займає місця в сумці. Пояс обмежує, скільки витратних речей ти носиш і використовуєш за бій.'],
  ['<strong>Quivers, bolt pouches and shot bags</strong>: with none of them you carry up to 500 arrows, 500 bolts and 500 shot, counted apart. A quiver (arrows), a bolt pouch (bolts) and a shot bag (shot) raise that to between 1,000 and 10,000, by tier. Each also helps while you shoot its kind: a quiver adds critical chance, a bolt pouch ignores more armor, a shot bag stuns more often. Each has its own place in the ammunition slot. They are made at the Ranged Workshop with Leatherworking, and other players sell them. You can buy or make more while you carry less than the limit, so the last bundle may go a little over. Ammunition you own is never taken away.',
    '<strong>Сагайдаки, підсумки для болтів і сумки для куль</strong>: без них ти несеш до 500 стріл, 500 болтів і 500 куль, кожен вид окремо. Сагайдак (стріли), підсумок (болти) й сумка (кулі) збільшують це до 1000–10 000, залежно від рангу. Кожен ще й допомагає, поки ти стріляєш тим, що в ньому: сагайдак додає шансу крита, підсумок дає ігнорувати більше броні, сумка частіше приголомшує. Кожен має власне місце в комірці боєприпасів. Їх роблять у Стрілецькій майстерні (Шкіряна справа), а ще їх продають інші гравці. Купувати чи робити боєприпаси можна, поки їх у тебе менше за межу, тож останній пучок може трохи її перевищити. Те, що вже твоє, ніколи не забирають.'],
  ['<strong>Prices</strong> are measured in fights. An ordinary fight at your level brings about 6 gold per level plus 5, counting what the loot sells for (about 125 at level 20, 185 at level 30). A shop weapon or chest piece of your level costs about 10 fights at level 5, 30 at level 10, 80 at level 20 and 120 at level 30, so a full shop set takes about half of what you earn while you level through its tier. A healing or mana potion of your level costs about one fight, a bundle of 300 to 400 arrows about four, so ammunition is a small tax, not a wall. Crafting the same things costs far less gold but needs materials and proficiency, so loot, crafting and the auction house still matter. Horses, smith upgrades and mercenaries are the big long-term gold sinks.',
    '<strong>Ціни</strong> міряються боями. Звичайний бій твого рівня приносить близько 6 золотих за кожен рівень і ще 5, разом із тим, за що продається здобич (приблизно 125 на 20-му рівні, 185 на 30-му). Крамнична зброя чи нагрудник твого рівня коштує близько 10 боїв на 5-му рівні, 30 на 10-му, 80 на 20-му і 120 на 30-му, тож повний крамничний набір забирає приблизно половину того, що ти заробиш, поки пройдеш його ранг. Зілля лікування чи мани твого рівня коштує близько одного бою, пучок із 300–400 стріл близько чотирьох, тож боєприпаси це невеликий податок, а не стіна. Зробити те саме своїми руками набагато дешевше в золоті, але потрібні матеріали й вправність, тому здобич, ремесло й аукціон і далі важливі. Коні, покращення в коваля й найманці це головні великі витрати золота надовго.'],
];

export const NOTES = [
  ['Quivers and Pouches', 'Сагайдаки й підсумки'],
  ['Quivers, bolt pouches and shot bags: a storage for each kind of ammunition, each with its own place in the ammunition slot. They come in all 18 tiers. You make them at the Ranged Workshop with Leatherworking, or buy them from other players at the auction house.',
    'Сагайдаки, підсумки для болтів і сумки для куль: своє сховище для кожного виду боєприпасів і своє місце для нього в комірці боєприпасів. Вони є у всіх 18 рангах. Їх роблять у Стрілецькій майстерні (Шкіряна справа) або купують в інших гравців на аукціоні.'],
  ['Without one you carry up to 500 arrows, 500 bolts and 500 shot. A storage raises that to between 1,000 and 10,000, and helps while you shoot its kind: a quiver adds critical chance, a bolt pouch ignores more armor, a shot bag stuns more often.',
    'Без них ти несеш до 500 стріл, 500 болтів і 500 куль. Сховище збільшує це до 1000–10 000 і допомагає, поки ти стріляєш тим, що в ньому: сагайдак додає шансу крита, підсумок дає ігнорувати більше броні, сумка для куль частіше приголомшує.'],
  ['No ammunition you own is taken away. Over the limit you only cannot buy or make more.', 'Боєприпаси, які в тебе вже є, ніхто не забирає. Понад межу лише не можна купити чи зробити ще.'],
  ['Every Artificer has been given a Scrap Leather Bolt Pouch.', 'Кожен Механік отримав Підсумок для болтів з обрізків шкіри.'],
  ['Ammunition has shorter names: the Quiver of Rough Arrows is now Rough Arrows, and bolts and shot lost their cases and pouches the same way.', 'Боєприпаси мають коротші назви: «Сагайдак стріл грубої роботи» тепер просто «Стріли грубої роботи», а болти й кулі так само втратили скриньки й торбинки.'],
];

export const CODE = [
  ['e_ammo_room', 'Місця вистачить лише ще на стільки пучків: {0}', 'There is room for only {0} more bundles'],
  ['e_arrows_full', 'Стріл можна нести: {0}. Кращий сагайдак вміщує більше', 'You can carry {0} arrows. A better quiver holds more'],
  ['e_bolts_full', 'Болтів можна нести: {0}. Кращий підсумок вміщує більше', 'You can carry {0} bolts. A better bolt pouch holds more'],
  ['e_shot_full', 'Куль можна нести: {0}. Краща сумка вміщує більше', 'You can carry {0} shot. A better shot bag holds more'],
  ['e_holder_no_upgrade', 'Сагайдаки й підсумки не можна покращити', 'Quivers and pouches cannot be upgraded'],
];

// ---- the names of things ----
/** A storage is named after its leather, like the bags and belts: "Drake Quiver", "Сагайдак зі шкіри дрейка". */
const storages = [['Quiver', 'Сагайдак'], ['Bolt Pouch', 'Підсумок для болтів'], ['Shot Bag', 'Сумка для куль']]
  .flatMap(([en, uk]) => WORDS.hide.map(([m, mUk]) => [`${m} ${en}`, `${uk} ${mUk}`]));
/** The 19 patterns of ammunition: [arrows, bolts, shot, the words of the material or null]. */
const AMMO = [
  ['Rough Arrows', 'Rough Bolts', 'Rough Shot', 'грубої роботи'], ['Broadheads', 'Broadhead Bolts', 'Wide Shot', null], ['Pitch Arrows', 'Pitch Bolts', 'Pitch Shot', 'зі смолою'],
  ['Barbed Arrows', 'Barbed Bolts', 'Barbed Shot', null], ['Rime Arrows', 'Rime Bolts', 'Rime Shot', 'з інеєм'], ['Bodkins', 'Bodkin Bolts', 'Piercing Shot', null],
  ['Stormcrag Arrows', 'Stormcrag Bolts', 'Stormcrag Shot', 'з грозової скелі'], ['Thornheart Arrows', 'Thornheart Bolts', 'Thornheart Shot', 'з терносерця'],
  ['Rimesteel Arrows', 'Rimesteel Bolts', 'Rimesteel Shot', 'з паморозевої сталі'], ['Duskiron Arrows', 'Duskiron Bolts', 'Duskiron Shot', 'з сутінкового заліза'],
  ['Moonsteel Arrows', 'Moonsteel Bolts', 'Moonsteel Shot', 'з місячної сталі'], ['Skyforge Arrows', 'Skyforge Bolts', 'Skyforge Shot', 'з небесної сталі'],
  ['Sunbrass Arrows', 'Sunbrass Bolts', 'Sunbrass Shot', 'із сонячної латуні'], ['Heartstone Arrows', 'Heartstone Bolts', 'Heartstone Shot', 'з серцекаменю'],
  ['Kingsgold Arrows', 'Kingsgold Bolts', 'Kingsgold Shot', 'з королівського золота'], ['Vaelsteel Arrows', 'Vaelsteel Bolts', 'Vaelsteel Shot', 'з ваельської сталі'],
  ['Godmarrow Arrows', 'Godmarrow Bolts', 'Godmarrow Shot', 'з божої кістки'], ['Gloomsilver Arrows', 'Gloomsilver Bolts', 'Gloomsilver Shot', 'з морочного срібла'],
  ['Worldsteel Arrows', 'Worldsteel Bolts', 'Worldsteel Shot', 'зі світової сталі'],
];
const PLAIN = { Broadheads: ['Широколезі стріли', 'Широколезі болти', 'Великі кулі'], 'Barbed Arrows': ['Зазубрені стріли', 'Зазубрені болти', 'Колючі кулі'], Bodkins: ['Бронебійні стріли', 'Бронебійні болти', 'Бронебійні кулі'] };
const ammo = AMMO.flatMap(([arrows, bolts, shot, uk]) => [
  [arrows, uk ? `Стріли ${uk}` : PLAIN[arrows][0]],
  [bolts, uk ? `Болти ${uk}` : PLAIN[arrows][1]],
  [shot, uk ? `Кулі ${uk}` : PLAIN[arrows][2]],
]);

export const CONTENT = [
  ...storages, ...ammo,
  ['Keeps the fletching dry and every arrow where your hand is.', 'Береже оперення сухим, а кожну стрілу під рукою.'],
  ['Short, heavy and in easy reach.', 'Короткі, важкі й завжди напохваті.'],
  ['Balls, patches and spare flints, all in one place.', 'Кулі, пижі й запасні кремені, усе в одному місці.'],
  ["Tamsin Reed's bows and quivers. Arrows by the bundle, never by the piece.", 'Луки й сагайдаки Тамсін Рід. Стріли пучками, ніколи поштучно.'],
];
