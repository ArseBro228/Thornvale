// v0.31.3: Ukrainian for big workshop jobs, the coin mark on selling places and the Junk Dealer's two tabs.
// Wording follows the live dictionary (Лахмітник, Сумка ресурсів, ранг, Виготовити максимум, Продати йому).
export const UI = [
  [
    "<strong>How many</strong>: every recipe has a quantity box. <strong>Craft</strong> starts a job for that many, and <strong>Craft max</strong> for everything your materials, gold and (for gear) free bag slots allow, however many that is. Hover a button for the total time. The job keeps running while you are away, and Stop makes the pieces already finished. The status line at the top shows the job from every tab, and a notice tells you how it came out.",
    "<strong>Скільки</strong>: у кожного рецепта є поле кількості. <strong>Виготовити</strong> запускає роботу на вказану кількість, а <strong>Виготовити максимум</strong> — на все, що дозволяють твої матеріали, золото й (для спорядження) вільні слоти сумки, хоч би скільки того було. Наведи курсор на кнопку, щоб побачити загальний час. Робота триває, поки тебе немає, а «Зупинити» видає вже готові штуки. Рядок стану вгорі показує роботу на кожній вкладці, а сповіщення розповість, чим вона завершилася."
  ],
  [
    "<strong>Crafting takes time</strong>: materials 4 + 2 seconds per tier, brews and arrows 6 + 3 per tier, items 12 + 8 per tier, made 1% faster per profession level, never under 3 seconds a piece. One job takes as many pieces as you have materials for. Everything is checked when you start; materials are used and results rolled when the job ends, also while you are away. <em>Stop</em> makes the pieces already finished and costs nothing for the rest. You stay at the bench while you work.",
    "<strong>Ремесло потребує часу</strong>: матеріали — 4 + 2 секунди за ранг, зілля та стріли — 6 + 3 за ранг, предмети — 12 + 8 за ранг; кожен рівень професії пришвидшує роботу на 1%, але не менше ніж 3 секунди на штуку. Одна робота вміщує стільки штук, на скільки тобі вистачить матеріалів. Усе перевіряється на старті; матеріали витрачаються, а результати визначаються, коли робота завершується, зокрема й поки тебе немає. <em>Зупинити</em> видає вже готові штуки й нічого не коштує за решту. Поки працюєш, ти лишаєшся біля верстата."
  ],
  [
    "<strong>Where you can sell</strong>: a gold coin ◉ marks every place that buys from you, on the map and in a city's list of buildings. <strong>Buys your items</strong> is the Junk Dealer (items, materials and spare consumables); <strong>Buys trade goods</strong> is a Market or a village's trade post; <strong>Sell to other heroes</strong> is the auction house. At the Junk Dealer's stall, <strong>Sell to him</strong> and <strong>Buy from his cart</strong> are two tabs, and selling opens first.",
    "<strong>Де можна продавати</strong>: золота монета ◉ позначає кожне місце, яке купує в тебе, — на мапі та в списку будівель міста. <strong>Купує твої предмети</strong> — це Лахмітник (предмети, матеріали й зайві витратні матеріали); <strong>Купує торгові товари</strong> — це Ринок або торговий пост села; <strong>Продаж іншим героям</strong> — це Аукціон. У ятці Лахмітника <strong>Продати йому</strong> та <strong>Купити з його візка</strong> — дві вкладки, і першою відкривається продаж."
  ],
  [
    "In your bag: {0}",
    "У сумці: {0}"
  ],
  [
    "· materials",
    "· матеріали"
  ],
  [
    "· consumables",
    "· витратні матеріали"
  ],
  [
    "Nothing to sell right now",
    "Зараз нема чого продавати"
  ],
  [
    "Buy from his cart",
    "Купити з його візка"
  ],
  [
    "{0} on the cart · new in {1}",
    "На візку: {0} · оновлення через {1}"
  ],
  [
    "He pays ready gold for items, materials and spare consumables. Tap a price to sell one thing at once, or tick several and sell them together.",
    "Він платить готівкою за предмети, матеріали й зайві витратні матеріали. Торкнися ціни, щоб продати одну річ одразу, або познач кілька й продай їх разом."
  ],
  [
    "You can sell here: he buys items, materials and spare consumables for gold",
    "Тут можна продавати: він купує предмети, матеріали й зайві витратні матеріали за золото"
  ],
  [
    "Buys your items",
    "Купує твої предмети"
  ],
  [
    "You can sell here",
    "Тут можна продавати"
  ],
  [
    "You can sell here: the post buys trade goods, and prices differ from place to place",
    "Тут можна продавати: пост купує торгові товари, а ціни в різних місцях різні"
  ],
  [
    "Buys trade goods",
    "Купує торгові товари"
  ],
  [
    "You can sell here: put items and materials up for other heroes to buy",
    "Тут можна продавати: вистав предмети й матеріали на продаж іншим героям"
  ],
  [
    "Sell to other heroes",
    "Продаж іншим героям"
  ],
  [
    "No room for what this makes",
    "Немає місця для того, що з цього вийде"
  ],
  [
    " and Resource Bag room",
    " і місце в Сумці ресурсів"
  ],
  [
    "Everything your materials, gold{0}{1} allow: {2} · about {3}",
    "Усе, що дозволяють матеріали, золото{0}{1}: {2} · приблизно {3}"
  ],
  [
    "Big workshop jobs and where to sell",
    "Великі роботи в майстернях і де продавати"
  ],
  [
    "Workshops no longer stop at 500 pieces. Craft max and the quantity box now take everything your materials and gold allow in one job (for gear, also what fits in your bag), so 3,000 ore becomes 1,000 ingots in a single go. The time is still per piece, and Stop still makes the pieces already finished.",
    "Майстерні більше не зупиняються на 500 штуках. «Виготовити максимум» і поле кількості тепер беруть в одну роботу все, що дозволяють твої матеріали й золото (для спорядження — ще й те, що влізе в сумку), тож 3 000 руди стають 1 000 злитків за один раз. Час і далі рахується за штуку, а «Зупинити» так само видає вже готові штуки."
  ],
  [
    "A gold coin ◉ now marks every place where you can sell: on the map (a city's Shops quarter, villages and guild settlements with a trade post) and on the buildings of a city, with what the place buys: Buys your items (Junk Dealer), Buys trade goods (Market, trade posts), Sell to other heroes (auction house).",
    "Золота монета ◉ тепер позначає кожне місце, де можна продавати: на мапі (квартал Крамниць у місті, села й поселення гільдій із торговим постом) і на будівлях міста — разом із тим, що там купують: «Купує твої предмети» (Лахмітник), «Купує торгові товари» (Ринок, торгові пости), «Продаж іншим героям» (Аукціон)."
  ],
  [
    "The Junk Dealer's stall has two clear tabs, Sell to him and Buy from his cart, and it opens on selling. Before, the sell list sat under his whole cart and was easy to miss.",
    "У ятці Лахмітника тепер дві чіткі вкладки — «Продати йому» та «Купити з його візка», і відкривається вона на продажу. Раніше список продажу був під усім його візком, і його легко було не помітити."
  ],
  [
    "Splitting essence can no longer overfill your Resource Bag: Craft max stops at what fits.",
    "Розділення есенції більше не може переповнити Сумку ресурсів: «Виготовити максимум» зупиняється на тому, що влізе."
  ],
  [
    "Fixed: big batches of arrows are worked out much faster, and crafting arrows no longer now and then announced a \"Thornblessed\" bundle in chat.",
    "Виправлено: великі партії стріл обраховуються значно швидше, а виготовлення стріл більше не оголошує час від часу в чаті про «Благословенний тернами» сагайдак."
  ]
];
export const CODE = [];
export const CONTENT = [];
