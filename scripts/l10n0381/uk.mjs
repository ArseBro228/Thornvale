// Ukrainian of 0381: a heart in a weapon adds its element to every blow. [English, Ukrainian].
export const UI = [
  ["every blow also strikes {1} for {0} of its damage", "кожен удар б'є ще й {1} на {0} своєї сили"],
  ["Set it into a weapon at the Melee, Ranged or Arcane Workshop: every blow also deals a part of its damage with the element, and one in five leaves the foe open for a combo. Both are doubled {0}.",
    "Вставте його у зброю в майстерні ближнього бою, дальнього бою чи чародійства: кожен удар завдає ще й частину своєї шкоди цією стихією, а кожен п'ятий залишає ворога відкритим для комбо. І те, й інше подвоюється {0}."],
  ["Hearts are rare finds without a tier: any of them goes into any weapon, shield, piece of armor or jewelry. A weapon with a heart adds damage of its element to every blow and now and then leaves the foe open for a combo. Armor with a heart resists the element and makes your own blows of it a little stronger. A ring does only the second, a necklace only the first, an artifact a little of both.",
    "Серця: це рідкісні знахідки без рангу, і будь-яке можна вставити в будь-яку зброю, щит, частину броні чи прикрасу. Зброя із серцем додає шкоду своєї стихії до кожного удару й інколи залишає ворога відкритим для комбо. Броня із серцем опирається стихії та трохи посилює твої власні удари нею. Каблучка лише посилює удари, намисто лише захищає, артефакт робить потроху те й інше."],
  ["You find them while you gather, about one in 40 finds, and on the monsters of the same lands. In its own weather a heart is found twice as often, and in a weapon it deals twice as much.",
    "Вони трапляються під час збирання, приблизно в одній знахідці з 40, і на монстрах тих самих країв. За своєї погоди серце трапляється вдвічі частіше, а у зброї завдає вдвічі більше шкоди."],
  ["<strong>In a weapon:</strong> every blow that lands also deals a part of its damage with the element: 4% with a two-handed weapon of the first tier and 9% with one of the last (one-handed weapons 60% of that). The resistance or the weak spot of the foe counts for it. One blow in five also opens a state on a foe that has none, which your next skill can cash in: see Combat, Skill combos.",
    "<strong>У зброї:</strong> кожен влучний удар завдає ще й частину своєї шкоди цією стихією: 4% з дворучною зброєю першого рангу й 9% з останньою (одноручна отримує 60% від цього). Для цієї шкоди враховується опір або слабке місце ворога. Кожен п'ятий удар ще й відкриває стан на ворогові, якщо жодного немає, і ваше наступне вміння може його розрядити: див. «Бій», «Комбо вмінь»."],
  ["<strong>Weather:</strong> in its own weather a heart in a weapon deals twice as much and opens a state twice as often, and you find that heart twice as often. Underground and in dungeons there is no weather.",
    "<strong>Погода:</strong> за своєї погоди серце у зброї завдає вдвічі більше шкоди й удвічі частіше відкриває стан, а знаходите ви його теж удвічі частіше. Під землею та в підземеллях погоди немає."],
];
export const NOTES = [
  ["Hearts in Every Blow", "Серця в кожному ударі"],
  ["A heart in a weapon no longer strikes by chance. Every blow that lands now also deals a part of its damage with the heart's element: 4% with a two-handed weapon of the first tier up to 9% with one of the last (one-handed weapons 60% of that). On average it is as strong as before, without the luck.",
    "Серце у зброї більше не б'є навмання. Кожен влучний удар тепер завдає ще й частину своєї шкоди стихією серця: від 4% з дворучною зброєю першого рангу до 9% з останньою (одноручна отримує 60% від цього). У середньому серце таке ж сильне, як і раніше, але без гри випадку."],
  ["One blow in five still leaves the foe open for a combo, and in its own weather a heart deals twice as much. Weapons that already have a heart work this way too. In duels the heart's damage can no longer be dodged apart from the blow.",
    "Кожен п'ятий удар, як і раніше, залишає ворога відкритим для комбо, а за своєї погоди серце завдає вдвічі більше шкоди. Зброя, яка вже має серце, теж діє по-новому. У дуелях від шкоди серця більше не можна ухилитися окремо від удару."],
  ["Fixed: a hero with the Proofreader's Strike It Out perks and a heart in the weapon could get a second, nameless strike.",
    "Виправлено: герой із вміннями Коректора для прийому «Викреслити» та серцем у зброї міг отримати другий, безіменний удар."],
];
export const CODE = [
  ["l_heart", "{0} додає шкоди: {1}{2}{3}.", "{0} adds {1}{2}{3}."],
  ["l_heart_opens", "{0} додає шкоди: {1}{2}{3}. {4}: стан «{5}».", "{0} adds {1}{2}{3}. {4} is left {5}."],
];
