// v0.30.0: Ukrainian for the settlement income, garrison and in-game question window patch.
export const UI = [
  ['Question', 'Питання'],
  ['No', 'Ні'],
  ['Yes', 'Так'],
  ["<strong>Camp</strong> (1,500): 40 gold an hour, houses 15. <strong>Village</strong> (8,000): houses 60, 30 gold an hour, +5 stability. Their gold (and how much the stash holds) is <strong>multiplied by the people living there</strong>: ×1, plus ×1 for every 6 residents. A land's people are shared out among its camps, villages and cities by housing, so a level 3 village (60 gold an hour, 120 beds) in a full land earns 1,260 gold an hour, and only 250 if hunger has driven the land down to 19 people. Feed the land to keep it full.",
   '<strong>Табір</strong> (1 500): 40 золота на годину, житло для 15. <strong>Село</strong> (8 000): житло для 60, 30 золота на годину, +5 стабільності. Їхнє золото (і місткість схованки) <strong>множиться на кількість мешканців</strong>: ×1 і ще ×1 за кожних 6 мешканців. Люди краю розподіляються між його таборами, селами й містами за житлом, тож село 3 рівня (60 золота на годину, 120 місць) у повному краї заробляє 1 260 золота на годину, а лише 250, якщо голод зменшив населення краю до 19 людей. Годуйте край, щоб він був повним.'],
  ['👥 {0} residents: gold ×{1} (×1, +1 per 6 residents)', '👥 Мешканців: {0}, золото ×{1} (×1, +1 за кожних 6 мешканців)'],
  ['Soldiers in the garrison', 'Воїнів у гарнізоні'],
  ['Type how many soldiers you want, then press Enter', 'Введіть, скільки воїнів потрібно, і натисніть Enter'],
  ['As many as the garrison holds and the treasury can pay for', 'Стільки, скільки вміщує гарнізон і за скільки може заплатити скарбниця'],
  ['Fill ({0})', 'Заповнити ({0})'],
  ['Fills {0} gold an hour, up to {1}, times its people (×1, +1 per 6 residents).', 'Дає {0} золота на годину, до {1}, помножене на мешканців (×1, +1 за кожних 6 мешканців).'],
  ['Settlements that pay', 'Поселення, що приносять дохід'],
  ["Settlements earn with their people. A camp's or village's gold an hour, and how much its stash holds, is now multiplied by the people living there: ×1, plus ×1 for every 6 residents. A land's people are shared out among its camps, villages and cities by housing. A level 3 village in a full land earns 1,260 gold an hour instead of 60; if hunger drives the land down to 19 people it earns 250. Land taxes come on top as before. The building's panel shows its residents and multiplier.",
   'Поселення заробляють завдяки своїм людям. Золото табору чи села на годину й місткість його схованки тепер множаться на кількість мешканців: ×1 і ще ×1 за кожних 6 мешканців. Люди краю розподіляються між його таборами, селами й містами за житлом. Село 3 рівня в повному краї заробляє 1 260 золота на годину замість 60; якщо голод зменшить населення краю до 19 людей, воно заробить 250. Земельні податки, як і раніше, йдуть зверху. Панель будівлі показує мешканців і множник.'],
  ['Garrisons: type how many soldiers you want and press Enter, or use +5 and Fill (as many as the garrison holds and the treasury can pay for), instead of hiring one at a time.',
   'Гарнізони: введіть, скільки воїнів потрібно, і натисніть Enter, або скористайтеся кнопками +5 і «Заповнити» (стільки, скільки вміщує гарнізон і за скільки може заплатити скарбниця), замість наймати по одному.'],
  ['Questions like "Raise this village to level 4?" now open in the game\'s own window instead of the browser\'s. If you had ticked "Don\'t let this page create more dialogs" (or your browser blocks pop-ups), the browser answered No by itself and buttons such as Upgrade, Hire, Buy and Dismantle seemed to do nothing. That can no longer happen.',
   'Питання на кшталт «Підняти це село до 4 рівня?» тепер відкриваються у власному вікні гри, а не браузера. Якщо ви поставили позначку «Заборонити цій сторінці створювати діалоги» (або браузер блокує спливні вікна), браузер сам відповідав «Ні», і кнопки на кшталт «Покращити», «Найняти», «Купити» чи «Розібрати» ніби нічого не робили. Тепер такого не станеться.'],
];
export const CODE = [];
export const CONTENT = [];
