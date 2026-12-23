// v0.37.6: the Ukrainian texts of the six hearts. UI = [English key, Ukrainian], CODE = [code, Ukrainian, English], CONTENT = [English, Ukrainian].
/** Names of the hearts, and what stands behind the name of a piece that has one: "Залізний меч · серце інею". */
const HEARTS = [
  ['Live Coal', 'Жива жарина', 'Embers', 'Серце жару'], ['Rime Shard', 'Скалка інею', 'Rime', 'Серце інею'], ['Storm Glass', 'Грозове скло', 'Thunder', 'Серце грому'],
  ['Venom Rose', 'Отруйна троянда', 'Rot', 'Серце гнилі'], ['Night Pearl', 'Нічна перлина', 'Night', 'Серце ночі'], ['Prism Splinter', 'Скалка призми', 'Prisms', 'Серце призм'],
];
/** An element: its key, "with it", as damage. */
const ELEMENTS = [['fire', 'вогнем'], ['frost', 'морозом'], ['lightning', 'блискавкою'], ['poison', 'отрутою'], ['shadow', 'темрявою'], ['arcane', 'таємною магією']];
const cap = (s) => s[0].toUpperCase() + s.slice(1);

export const UI = [
  ...HEARTS.map(([en, uk]) => [en, uk]), ...HEARTS.map(([, , w, uk]) => [`Heart of ${w}`, uk]),
  ...ELEMENTS.flatMap(([e, uk]) => [[`Strikes of ${e}`, `Удари ${uk}`], [`${cap(e)} damage`, `Шкода ${uk}`], [`+{0} ${e} damage`, `+{0} шкоди ${uk}`], [e === 'arcane' ? 'with arcane power' : `with ${e}`, uk]]),
  ['one blow in five strikes again {1} for {0} of it', "кожен п'ятий удар б'є ще раз {1} на {0} своєї сили"],
  ['Hearts', 'Серця'], ['Heart', 'Серце'], ['has a heart', 'має серце'], ['heart of the land', 'серце краю'],

  ['volcanoes and ash lands', 'вулкани й попелясті землі'], ['ice and mountains', 'льоди й гори'], ['storm lands and highlands', "грозові землі й нагір'я"], ['fungus woods and fens', 'грибні ліси й болота'],
  ['coasts, the open sea, fog, withered lands and caverns', "узбережжя, відкрите море, туманні й зів'ялі землі, печери"], ['deserts and crystal lands', 'пустелі й кристалічні землі'],
  ['in a heatwave or ashfall', 'у спеку чи попелопад'], ['in snow or a blizzard', 'у сніг чи хуртовину'], ['in a thunderstorm', 'у грозу'], ['in the rain', 'у дощ'], ['in fog', 'у туман'],
  ['under bright skies or in a sandstorm', 'за ясного неба чи в піщану бурю'],

  ['now and then, and twice as often in this weather', 'інколи, а за такої погоди вдвічі частіше'],
  ['now and then, twice as often {0}', 'інколи, удвічі частіше {0}'],
  [' He pays nothing extra for a temper or a heart.', ' За гарт і серце він не доплачує.'],
  ['its element', 'її стихія'], ['🔨 Dismantles into {0}{1}', '🔨 Розбирається на: {0}{1}'], ['🔨 Dismantles into {0}{1}.', '🔨 Розбирається на: {0}{1}.'], [', and {0} one time in two', ', а в половині випадків і {0}'],
  ['Hearts are rare finds without a tier: any of them goes into any weapon, shield or piece of armor. A weapon with a heart strikes again with its element now and then and leaves the foe open for a combo. Armor with a heart resists the element and makes your own blows of it a little stronger.',
    "Серця — рідкісні знахідки без рангу: будь-яке можна вставити в будь-яку зброю, щит чи частину броні. Зброя із серцем інколи б'є ще раз своєю стихією й залишає ворога відкритим для комбо. Броня із серцем опирається стихії та трохи посилює ваші власні удари нею."],
  ['You find them while you gather, about one in 40 finds, and on the monsters of the same lands. In its own weather a heart is found twice as often, and a weapon strikes with it twice as often.',
    "Вони трапляються під час збирання, приблизно в одній знахідці з 40, і на монстрах тих самих країв. За своєї погоди серце трапляється вдвічі частіше, і зброя б'є ним удвічі частіше."],
  ['One heart goes into one piece. A finished piece can get one later, or another one: open "Temper and heart" above.', 'В одну річ іде одне серце. Готовій речі можна дати серце й пізніше або замінити його: відкрийте «Гарт і серце» вгорі.'],
  ['No heart', 'Без серця'], ['One can be set into it later.', 'Серце можна вставити й пізніше.'], ['found in {0}', 'де шукати: {0}'],

  ['You have nothing that takes a temper or a heart. Weapons, shields and armor do; jewelry and tools do not.', 'У вас немає нічого, що можна загартувати чи наділити серцем. Для цього годяться зброя, щити й броня, а прикраси та інструменти ні.'],
  ['Set a heart into it', 'Вставити серце'], ['one heart, no skill needed', 'одне серце, навичка не потрібна'], ['The old heart is lost.', 'Старе серце буде втрачено.'],
  ['its heart now', 'її серце зараз'], ['Set the {0}', 'Вставити: {0}'], ['Pick a heart', 'Оберіть серце'], ['Temper and heart', 'Гарт і серце'],

  ['Found in {0}, while gathering and on monsters. It has no tier: set it into any weapon, shield or piece of armor at the Melee, Ranged or Arcane Workshop, and the piece gets its element.',
    'Де шукати: {0}. Трапляється під час збирання й на монстрах. Рангу не має: вставте його в будь-яку зброю, щит чи частину броні в майстерні зброї ближнього бою, дальнього бою чи чародійства, і річ отримає його стихію.'],
  ['{0}{1} gold each at the Junk Dealer', '{0}{1} зол. за штуку в Лахмітника'],
  ['{0} {1} {2} material resource {3}', '{0} {1} {2} матеріал ресурс {3}'],
  ['{0}, from level {1}', '{0}, від рівня {1}'],
  ['Gathering in its lands ({0})', 'Збирання в його краях ({0})'],
  ['In {0}: about one find in 40 brings one as well, and twice as many {1}. Any place to gather will do, whatever its tier.', 'Де: {0}. Приблизно одна знахідка з 40 приносить і його, а {1} їх удвічі більше. Годиться будь-яке місце для збирання, хоч би якого рангу.'],
  ['Monsters of its lands', 'Монстри його країв'],
  ['One in 100 carries one, an ambusher one in 50, a boss one in 4. Monsters far below your level hardly ever do.', 'Його має один монстр зі 100, один із 50 монстрів із засідки й один бос із 4. Монстри, набагато слабші за ваш рівень, майже ніколи його не мають.'],
  ['Set it into a weapon at the Melee, Ranged or Arcane Workshop: one blow in five strikes again with the element and leaves the foe open for a combo. Twice as often {0}.',
    "Вставте його у зброю в майстерні ближнього бою, дальнього бою чи чародійства: кожен п'ятий удар б'є ще раз цією стихією й залишає ворога відкритим для комбо. Удвічі частіше {0}."],
  ['Shields and armor', 'Щити й броня'],
  ['They resist the element, and your own blows of it get a little stronger.', 'Вони опираються стихії, а ваші власні удари нею стають трохи сильнішими.'],
  ['Heart · no tier', 'Серце · без рангу'],

  ['<strong>When</strong>: while the piece is made, in the forge window, or later in the <strong>Temper and heart</strong> tab of the Melee, Ranged and Arcane Workshop. A piece from a shop or from a monster can be tempered too, and every one of the three benches takes every piece.',
    '<strong>Коли</strong>: поки річ робиться, у вікні кузні, або пізніше на вкладці <strong>«Гарт і серце»</strong> у майстернях зброї ближнього бою, дальнього бою й чародійства. Гартувати можна й річ із крамниці чи з монстра, і кожен із трьох верстатів бере будь-яку річ.'],
  ['✺ The six hearts: a piece with an element', '✺ Шість сердець: річ зі стихією'],
  ['A <strong>heart</strong> is a rare find of the lands. It has no tier: the same heart is good in a piece of level 5 and in one of level 90. One heart goes into one weapon, shield or piece of armor and gives it an element.',
    '<strong>Серце</strong> — рідкісна знахідка країв. Рангу воно не має: те саме серце годиться і для речі 5 рівня, і для речі 90 рівня. Одне серце йде в одну зброю, щит чи частину броні й дає їй стихію.'],
  ['Where you find it', 'Де шукати'], ['What doubles it', 'Коли вдвічі частіше'],
  ['<strong>In a weapon:</strong> about one blow in five strikes a second time with the element, for 20% of the blow with a two-handed weapon of the first tier and 40% with one of the last (one-handed weapons 60% of that). The resistance or the weak spot of the foe counts for the second strike. If no state is open on the foe, it opens one that your next skill can cash in: see Combat, Skill combos.',
    "<strong>У зброї:</strong> приблизно кожен п'ятий удар б'є вдруге цією стихією: на 20% удару для дворучної зброї першого рангу й на 40% для останнього (одноручна отримує 60% від цього). Для другого удару враховується опір або слабке місце ворога. Якщо на ворогові немає відкритого стану, удар відкриває його, і ваше наступне вміння може його розрядити: див. «Бій», «Комбо вмінь»."],
  ['<strong>In armor or a shield:</strong> resistance to the element, 5% at the first tier and 14% at the last, and 0.6% to 1.5% more damage with your own blows of that element. Small pieces give half.',
    '<strong>У броні чи щиті:</strong> опір стихії, 5% на першому рангу й 14% на останньому, а також від 0,6% до 1,5% більше шкоди від ваших власних ударів цією стихією. Малі частини дають половину.'],
  ['<strong>Weather:</strong> in its own weather a heart in a weapon strikes twice as often, and you find that heart twice as often. Underground and in dungeons there is no weather.',
    "<strong>Погода:</strong> за своєї погоди серце у зброї б'є вдвічі частіше, і знаходите ви його теж удвічі частіше. Під землею та в підземеллях погоди немає."],
  ['<strong>Finding them:</strong> while you gather, about one find in 40 has a heart with it (faster hands do not find more of them in an hour). A monster carries the heart of its land one time in 100, an ambusher one in 50, a boss one in 4. Meadows have none. You can also buy and sell them at the Auction House.',
    '<strong>Де взяти:</strong> під час збирання приблизно одна знахідка з 40 приносить і серце (швидші руки не знаходять їх більше за годину). Монстр має серце свого краю один раз зі 100, монстр із засідки — один із 50, бос — один із 4. На луках їх немає. Їх також можна купувати й продавати в Аукціонному домі.'],
  ['<strong>Setting it:</strong> while you craft a piece, in the forge window, it costs nothing extra. Later you do it in the <strong>Temper and heart</strong> tab of the Melee, Ranged and Arcane Workshop, for the same fee as a temper. It asks for no skill and teaches a little Enchanting.',
    '<strong>Як вставити:</strong> поки ви робите річ, у вікні кузні, це нічого не коштує. Пізніше це роблять на вкладці <strong>«Гарт і серце»</strong> у майстернях зброї ближнього бою, дальнього бою й чародійства за ту саму плату, що й гарт. Навичка не потрібна, а Зачарування трохи зростає.'],
  ['<strong>One piece, one heart.</strong> A new one takes the place of the old, and the old one is lost. Dismantling a piece saves its heart one time in two. Auto-dismantle and the orders of the town leave such pieces alone.',
    '<strong>Одна річ — одне серце.</strong> Нове заступає старе, а старе втрачається. Розбирання речі зберігає її серце в половині випадків. Авторозбирання та замовлення міста таких речей не чіпають.'],
  ['<strong>Pieces that already have one:</strong> shops never sell them, but gear from bosses and from dungeon chests has a heart one time in four. You see it in the name: <em>Iron Sword of Rime</em>.',
    '<strong>Речі, що вже мають серце:</strong> у крамницях їх не буває, але спорядження з босів і зі скринь підземель має серце в одному випадку з чотирьох. Це видно з назви: <em>Залізний меч · серце інею</em>.'],

  ['Six Hearts', 'Шість сердець'],
  ['Six new rare finds: Live Coal, Rime Shard, Storm Glass, Venom Rose, Night Pearl and Prism Splinter. They are hearts, and they have no tier. Set one into a weapon, a shield or a piece of armor, and the piece gets an element.',
    'Шість нових рідкісних знахідок: Жива жарина, Скалка інею, Грозове скло, Отруйна троянда, Нічна перлина та Скалка призми. Це серця, і рангу вони не мають. Вставте серце у зброю, щит чи частину броні, і річ отримає стихію.'],
  ['A weapon with a heart strikes a second time with its element, about one blow in five. The second strike can also open a combo state, so a hero without any fire skill can now set a foe alight.',
    "Зброя із серцем б'є вдруге своєю стихією, приблизно кожен п'ятий удар. Другий удар може ще й відкрити стан для комбо, тож тепер підпалити ворога можна й без вогняних умінь."],
  ['Armor and shields with a heart resist the element, up to 14% for the big pieces of the last tier, and make your own blows of that element a little stronger.',
    'Броня й щити із серцем опираються стихії, до 14% для великих частин останнього рангу, і трохи посилюють ваші власні удари цією стихією.'],
  ['Every heart has its lands. You find it there while you gather, about one find in 40, and on the monsters of that land: rarely on common ones, one time in four on bosses. The card of a place tells you which heart it has.',
    'Кожне серце має свої краї. Там воно трапляється під час збирання, приблизно в одній знахідці з 40, і на монстрах того краю: на звичайних рідко, на босах — в одному випадку з чотирьох. Картка місця підкаже, яке серце там є.'],
  ['Weather matters. In a thunderstorm Storm Glass strikes twice as often, and you find twice as much of it. Each heart has weather of its own.',
    "Погода має значення. У грозу Грозове скло б'є вдвічі частіше, і знаходите ви його вдвічі більше. Кожне серце має свою погоду."],
  ['Choose a heart in the forge window while you craft a piece, or set it later in the Temper and heart tab of the Melee, Ranged and Arcane Workshop. Any old piece can get one.',
    'Оберіть серце у вікні кузні, поки робите річ, або вставте його пізніше на вкладці «Гарт і серце» у майстернях зброї ближнього бою, дальнього бою й чародійства. Годиться й будь-яка стара річ.'],
  ['Gear from bosses and from dungeon chests comes with a heart one time in four. You see it in the name, as in Iron Sword of Rime. Shops sell only plain pieces.',
    'Спорядження з босів і зі скринь підземель має серце в одному випадку з чотирьох. Це видно з назви, як-от «Залізний меч · серце інею». Крамниці продають лише прості речі.'],
  ['Hearts can be sold, traded and auctioned like any other material. Dismantling a piece saves its heart one time in two, and auto-dismantle never touches a piece that has one.',
    'Серця можна продавати, обмінювати й виставляти на аукціон, як і будь-який інший матеріал. Розбирання речі зберігає її серце в половині випадків, а авторозбирання ніколи не чіпає речей із серцем.'],
  ['The guide has a new page under Gathering & crafting: The six hearts.', 'У довіднику нова сторінка в розділі «Збиральництво й ремесла»: «Шість сердець».'],

  ['With a heart: {0}.', 'Із серцем: {0}.'], ['You set a {0} into your gear: {1}.', 'Ви вставляєте серце «{0}» у спорядження: {1}.'],
];
export const CODE = [
  ['e_heart_none', '{0}: серце сюди не вставити', '{0} takes no heart'],
  ['e_heart_same', '{0}: таке серце вже є', '{0} has that heart already'],
  ['l_heart', '{0} у вашій зброї спалахує, шкода: {1}{2}{3}.', '{0} in your weapon flares up: {1}{2}{3}.'],
  ['l_heart_opens', '{0} у вашій зброї спалахує, шкода: {1}{2}{3}. {4}: стан «{5}».', '{0} in your weapon flares up: {1}{2}{3}. {4} is left {5}.'],
];
export const CONTENT = HEARTS.map(([en, uk]) => [en, uk]);
