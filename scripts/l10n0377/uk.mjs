// v0.44.2: the Fletcher sells bolts, shot and the storages; one storage at a time.
export const UI = [
  ['Arrows, bolts and shot have a slot of their own and take no bag space. Bows shoot arrows, crossbows shoot bolts, and pistols, muskets and blunderbusses shoot shot: one for each hit, used up when the fight ends. The Fletcher sells them, and the Ranged Workshop makes them for less. With none left, the weapon hits for 60%.',
    'Стріли, болти й кулі мають власну комірку й не займають місця в сумці. Луки стріляють стрілами, арбалети болтами, а пістолі, мушкети й мушкетони кулями: по одній штуці на влучання, витрачаються, коли бій закінчується. Їх продає Стрілороб, а в Стрілецькій майстерні зробити їх дешевше. Коли запас скінчився, зброя б’є на 60%.'],
  ['You carry up to 500 of each kind. You can wear one storage at a time: a quiver, a bolt pouch or a shot bag. It raises the limit of its kind and helps while you shoot it. The Fletcher sells them, the Ranged Workshop makes them with Leatherworking, and players can sell them to each other.',
    'Кожного виду можна нести до 500 штук. Носити можна лише одне сховище за раз: сагайдак, підсумок для болтів або сумку для куль. Воно збільшує межу свого виду й допомагає, поки ти ним стріляєш. Їх продає Стрілороб, їх роблять у Стрілецькій майстерні (Шкіряна справа), а гравці можуть продавати їх одне одному.'],
  ['No storage worn', 'Сховище не вдягнене'],
  ['You carry up to {0} of each kind.', 'Кожного виду можна нести до {0}.'],
  ['Nothing in your bag fits here. The Fletcher sells them, the Ranged Workshop makes them with Leatherworking, and other players sell them too.',
    'У сумці немає нічого, що сюди пасує. Їх продає Стрілороб, їх роблять у Стрілецькій майстерні (Шкіряна справа), а ще їх продають інші гравці.'],
  ['You have no ammunition for it (60% damage, reach 1), or the monster stands next to you (point blank: a bow loses 10%, a musket 15%). The Fletcher sells arrows, bolts and shot, and the Ranged Workshop makes them; fall back (R) to open the distance.',
    'Для неї немає боєприпасів (60% шкоди, досяжність 1) або монстр стоїть упритул (постріл упритул: лук втрачає 10%, мушкет 15%). Стріли, болти й кулі продає Стрілороб, а ще їх роблять у Стрілецькій майстерні; відступи (R), щоб збільшити відстань.'],
  ['Consumables live in the pouch, arrows, bolts and shot in the ammunition slot; none of it takes bag slots. The belt limits how many consumables you use per fight and carry.',
    'Витратні речі лежать у торбинці, а стріли, болти й кулі в комірці боєприпасів; ніщо з цього не займає місця в сумці. Пояс обмежує, скільки витратних речей ти носиш і використовуєш за бій.'],
  ['<strong>Ammunition</strong> has a slot of its own on the Hero tab, so it never takes bag space. Bows shoot <strong>arrows</strong>, crossbows <strong>bolts</strong>, pistols, muskets and blunderbusses <strong>shot</strong>. The Fletcher sells all three, and the Ranged Workshop makes them for less: arrows and bolts with Woodworking, shot with Smithing. Ammunition can\'t be traded between players. Pick which to shoot, or let the game use your strongest. Each hit uses one; the fight screen shows how many are left. The attack of the ammunition adds to the weapon, and a better made weapon gets more out of it. With none left the weapon hits for 60%.',
    '<strong>Боєприпаси</strong> мають власну комірку на вкладці «Герой», тож ніколи не займають місця в сумці. Луки стріляють <strong>стрілами</strong>, арбалети <strong>болтами</strong>, пістолі, мушкети й мушкетони <strong>кулями</strong>. Стрілороб продає всі три види, а в Стрілецькій майстерні зробити їх дешевше: стріли й болти Обробкою деревини, кулі Ковальством. Боєприпасами гравці обмінюватися не можуть. Обери, чим стріляти, або хай гра бере найсильніші. Кожне влучання витрачає одну штуку; на екрані бою видно, скільки лишилося. Атака боєприпасів додається до зброї, і що краще зроблена зброя, то більше вона з них бере. Коли запас скінчився, зброя б’є на 60%.'],
  ['<strong>Quivers, bolt pouches and shot bags</strong>: with none of them you carry up to 500 arrows, 500 bolts and 500 shot, counted apart. A quiver (arrows), a bolt pouch (bolts) and a shot bag (shot) raise that to between 1,000 and 10,000, by tier. Each also helps while you shoot its kind: a quiver adds critical chance, a bolt pouch ignores more armor, a shot bag stuns more often. You wear one of them at a time. The Fletcher sells those up to level 70; all 18 tiers are made at the Ranged Workshop with Leatherworking, and other players sell them. You can buy or make more while you carry less than the limit, so the last bundle may go a little over. Ammunition you own is never taken away.',
    '<strong>Сагайдаки, підсумки для болтів і сумки для куль</strong>: без них ти несеш до 500 стріл, 500 болтів і 500 куль, кожен вид окремо. Сагайдак (стріли), підсумок (болти) й сумка (кулі) збільшують це до 1000–10 000, залежно від рангу. Кожен ще й допомагає, поки ти стріляєш тим, що в ньому: сагайдак додає шансу крита, підсумок дає ігнорувати більше броні, сумка частіше приголомшує. Носити можна лише одне з них за раз. До 70-го рівня їх продає Стрілороб; усі 18 рангів роблять у Стрілецькій майстерні (Шкіряна справа), а ще їх продають інші гравці. Купувати чи робити боєприпаси можна, поки їх у тебе менше за межу, тож останній пучок може трохи її перевищити. Те, що вже твоє, ніколи не забирають.'],
  ['The <strong>Shops</strong> district of every city has four gear stalls: Weaponsmith (scythes, chain blades, vowblades, twinblades, banner spears, clock hands, grave spades and tridents too), Armorer (with the class headgear), Fletcher (bows, crossbows, guns, ammunition and its storages) and the Curio shop (wands, staves, grimoires, totems, lutes, quills and decks of cards), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.',
    'Квартал <strong>крамниць</strong> кожного міста має чотири ятки зі спорядженням: Зброяр (також коси, ланцюгові леза, мечі клятви, двоклинки, списи зі стягом, годинникові стрілки, заступи й тризуби), Бронник (із класовими головними уборами), Лучник (луки, арбалети, вогнепальна зброя, боєприпаси та сховища для них) та Крамниця дивовиж (жезли, посохи, гримуари, тотеми, лютні, пера й колоди карт), а ще Інструментар з інструментами. Їхнє спорядження просте; найкращі речі випадають із монстрів.'],
  ['Quivers', 'Сагайдаки'],
  ['Bolt pouches', 'Підсумки для болтів'],
  ['Shot bags', 'Сумки для куль'],
  ['{0} bolts to your ammunition slot', 'Болтів у комірку боєприпасів: {0}'],
  ['{0} shot to your ammunition slot', 'Куль у комірку боєприпасів: {0}'],
  ['Bows, crossbows and guns, with arrows, bolts and shot by the bundle and something to carry them in. A bow without arrows is a stick with opinions.',
    'Луки, арбалети й вогнепальна зброя, стріли, болти й кулі пучками, і є в чому їх носити. Лук без стріл це палиця з власною думкою.'],
  ['The Fletcher of any city sells bolts by the bundle, and the Ranged Workshop makes them (Woodworking).', 'Стрілороб у будь-якому місті продає болти пучками, а ще їх роблять у Стрілецькій майстерні (Обробка деревини).'],
  ['The Fletcher of any city sells shot by the bundle, and the Ranged Workshop makes it (Smithing).', 'Стрілороб у будь-якому місті продає кулі пучками, а ще їх роблять у Стрілецькій майстерні (Ковальство).'],
];

export const NOTES = [
  ['The Fletcher Stocks Up', 'У Стрілороба поповнення'],
  ['The Fletcher of every city now sells bolts and shot, at the same prices as arrows. Making them at the Ranged Workshop still costs less.',
    'Стрілороб у кожному місті тепер продає болти й кулі за тими самими цінами, що й стріли. Робити їх у Стрілецькій майстерні все одно дешевше.'],
  ['The Fletcher also sells quivers, bolt pouches and shot bags up to level 70. The three highest tiers are still only made by hand.',
    'Стрілороб також продає сагайдаки, підсумки для болтів і сумки для куль до 70-го рівня. Три найвищі ранги, як і раніше, можна лише виготовити.'],
  ['You now wear one ammunition storage at a time: a quiver, a bolt pouch or a shot bag. It raises the limit of its own kind; without it a kind holds 500.',
    'Тепер за раз носиш одне сховище боєприпасів: сагайдак, підсумок для болтів або сумку для куль. Воно збільшує межу свого виду; без нього кожного виду вміщається 500.'],
  ['If you wore more than one, you keep the one that fits your weapon and the others are in your bag. No ammunition is lost.',
    'Якщо на тобі було кілька, лишилося те, що пасує до твоєї зброї, а решта лежить у сумці. Боєприпаси не зникають.'],
];

export const CONTENT = [
  ['Tamsin Reed\'s bows, guns and quivers. Arrows, bolts and shot by the bundle, never by the piece.', 'Луки, вогнепальна зброя й сагайдаки Тамсін Рід. Стріли, болти й кулі пучками, ніколи поштучно.'],
];
