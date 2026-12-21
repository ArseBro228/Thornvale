// v0.32.7: Ukrainian for trading goods.
export const UI = [
  ["<strong>🤝 Trade</strong>: swap items, materials, dishes and gold with a hero standing in the same place. They get a request in the corner of the screen and press <strong>Open trade</strong>. Each side puts in up to 12 items from the bag (not worn or locked ones) and some gold, then presses <strong>Update offer</strong>. Under <strong>Materials and dishes</strong> each side can also put in up to 12 kinds of goods by count, from the Resource Bag and the Larder, and press <strong>Update goods</strong>. The other side sees your items with their requirements and can compare each with what they wear. When both press <strong>Accept</strong> on the same offer, the swap happens at once; any change clears both accepts, so nobody can be tricked by a last-second swap. Both of you must still be in the same place, have the gold and the goods, and have room in the bag and the Resource Bag (dishes go to the Larder and need no room). A trade with no changes for 15 minutes closes by itself, and <strong>Call it off</strong> closes it any time.",
   "<strong>🤝 Обмін</strong>: обмінюйтеся речами, матеріалами, стравами й золотом із героєм, що стоїть у тому самому місці. Він отримує запит у кутку екрана й натискає <strong>Відкрити обмін</strong>. Кожна сторона кладе до 12 речей із торби (не вдягнених і не замкнених) та трохи золота, а тоді натискає <strong>Оновити пропозицію</strong>. У розділі <strong>Матеріали й страви</strong> кожна сторона може також покласти до 12 видів товарів за кількістю з Торби ресурсів і Комори страв і натиснути <strong>Оновити товари</strong>. Інша сторона бачить ваші речі з їхніми вимогами й може порівняти кожну з тим, що носить. Коли обидва натискають <strong>Прийняти</strong> на ту саму пропозицію, обмін стається одразу; будь-яка зміна скасовує обидва прийняття, тож нікого не ошукають підміною в останню мить. Обидва мусите й далі бути в тому самому місці, мати золото й товари та місце в торбі й Торбі ресурсів (страви йдуть до Комори й місця не потребують). Обмін без змін 15 хвилин закривається сам, а <strong>Скасувати</strong> закриває його будь-коли."],
  ["Put in items, materials, dishes and gold, then press", "Покладіть речі, матеріали, страви й золото, а тоді натисніть"],
  ["Materials and dishes ({0}/12 kinds)", "Матеріали й страви ({0}/12 видів)"],
  ["{0} · Larder", "{0} · Комора"],
  ["Your Resource Bag and Larder are empty.", "Ваша Торба ресурсів і Комора страв порожні."],
  ["Update goods", "Оновити товари"],
  [" · to your Larder", " · до вашої Комори"],
  ["You give: {0}.", "Ви даєте: {0}."],
  ["Your Resource Bag is too full for this trade.", "Ваша Торба ресурсів надто повна для цього обміну."],
  ["You would get {0} units of materials but have room for {1}.", "Ви отримали б {0} од. матеріалів, а місця маєте на {1}."],
  ["Trading goods", "Обмін товарами"],
  ["The trade window takes materials and dishes too. Under Materials and dishes, put in up to 12 kinds of goods by count from your Resource Bag (ore, logs, herbs, ingots, ingredients and every other material) and your Larder (cooked dishes and drinks), then press Update goods. They change hands with the items and gold when you both accept.",
   "Вікно обміну тепер приймає й матеріали та страви. У розділі «Матеріали й страви» покладіть до 12 видів товарів за кількістю з Торби ресурсів (руда, колоди, трави, злитки, складники й усі інші матеріали) і з Комори страв (зварені страви й напої), а тоді натисніть «Оновити товари». Вони переходять із рук у руки разом із речами й золотом, коли ви обидва приймаєте обмін."],
  ["As with items, any change clears both accepts. The swap checks again that each side still has the goods, and that each Resource Bag has room for what comes in. Dishes go straight to the Larder and need no room.",
   "Як і з речами, будь-яка зміна скасовує обидва прийняття. Під час обміну ще раз перевіряється, що кожна сторона досі має товари і що в кожній Торбі ресурсів є місце для отриманого. Страви йдуть просто до Комори й місця не потребують."],
  ["Trade with {0} done: you gave {1} item(s), {2} stack(s) of goods and {3} gold, got {4} item(s), {5} stack(s) of goods and {6} gold.",
   "Обмін із {0} завершено: ви віддали речей: {1}, стосів товарів: {2} і золота: {3}; отримали речей: {4}, стосів товарів: {5} і золота: {6}."],
];
export const CODE = [
  ['e_trade_goods_bad', 'Невідомі товари', 'Unknown goods'],
  ['e_trade_goods_changed', 'Частина товарів змінилася (використано, продано чи зникло). Перевірте пропозицію ще раз.', 'Some goods changed (used, sold or gone). Check the offer again.'],
  ['e_trade_goods_many', 'Щонайбільше 12 видів товарів з кожного боку', 'At most 12 kinds of goods per side'],
  ['e_trade_goods_short', 'У вас немає стільки: {0}', 'You don\'t have that many: {0}'],
  ['e_trade_res_full', 'Торба ресурсів героя {0} надто повна', '{0}\'s Resource Bag is too full'],
];
export const CONTENT = [];
