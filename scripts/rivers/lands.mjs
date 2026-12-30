// v0.45.4: the names of the 154 lands that rose with the rivers, by the family of monsters that lives there (scripts/lib/kingdomfauna.mjs, and the six new
// river families below). Ukrainian has cases, so every name comes with its genitive.
//   LANDS[family]  "English|Ukrainian|of it in Ukrainian|its warlord|its warlord in Ukrainian", one line for each land
//   PLACES[family] "English, % = the first word of the land|Ukrainian, % = the genitive of the land|the same in the genitive"
export const LANDS = {
  k_wolves: `Ulvholt|Вовчий Бір|Вовчого Бору|Sigrun, Wolf-Jarl|Сіґрун, Вовчий Ярл
Fennfell|Мочаристий Схил|Мочаристого Схилу|Fenn Greyhide|Фенн Сіра Шкура
The Birch Snowfields|Березові Сніги|Березових Снігів|Packmother Ylva|Мати Зграї Ільва
Lodmark|Лодмарк|Лодмарка|Lod Halfear|Лод Піввуха
The Crow Pinewood|Воронячий Сосняк|Воронячого Сосняку|Packmother Runa|Мати Зграї Руна
Tarnfell|Озерний Схил|Озерного Схилу|Egil, Wolf-Jarl|Егіль, Вовчий Ярл`,
  k_raiders: `Eldvik|Вогняна Затока|Вогняної Затоки|Orm the Oathless|Орм Безклятвений
The Oar Skerries|Веслові Шхери|Веслових Шхер|Sea-King Hrolf|Морський Король Грольф
Knarrvik|Кнаррвік|Кнаррвіка|Hallgerd Bloodaxe|Гальґерда Кривава Сокира
Sundfirth|Протоковий Фіорд|Протокового Фіорду|Ketil the Oathless|Кетіль Безклятвений
The Whale Longshore|Китове Узбережжя|Китового Узбережжя|Sea-King Eystein|Морський Король Ейстейн
Asksand|Ясеновий Пісок|Ясенового Піску|Gudrun Bloodaxe|Ґудрун Кривава Сокира`,
  k_trolls: `Hollenberg|Порожня Гора|Порожньої Гори|Grandmother Skadi of the Crags|Бабця Скаді зі Скель`,
  k_draugr: `The Oaken Barrows|Дубові Кургани|Дубових Курганів|Barrow-Jarl Asmund|Курганний Ярл Асмунд
Valgrav|Вальграв|Вальграва|Draugr-Lord Sten|Володар Драугрів Стен`,
  d_crabs: `Cocklestrand|Черепашкова Коса|Черепашкової Коси|Old Mabbe of the Tides|Стара Маббе Припливів
Eelcombe|Вугрова Балка|Вугрової Балки|Gwenna Clawmother|Ґвенна Мати Клешень
The Kelp Tidepools|Водоростеві Калюжі|Водоростевих Калюж|Jory Barnaclebeard|Джорі Ракушняк
Whelkcove|Равликова Бухта|Равликової Бухти|Tamsin Clawmother|Темзін Мати Клешень
The Heron Sands|Чаплині Піски|Чаплиних Пісків|Old Perran of the Tides|Старий Перран Припливів
Cormorant Rest|Бакланів Спочинок|Бакланового Спочинку|Mordrey Barnaclebeard|Мордрі Ракушняк`,
  d_smugglers: `Lanternhithe|Ліхтарний Причал|Ліхтарного Причалу|Jenna the Lamplighter|Дженна Ліхтарниця
Rumcove|Ромова Бухта|Ромової Бухти|Captain Talan|Капітан Талан
The Whisper Coves|Шепітні Бухти|Шепітних Бухт|Kitto Halfhand|Кітто Пів-Долоні
Cutlasshaven|Шабельна Гавань|Шабельної Гавані|Captain Merryn|Капітанка Меррін
Oilskin Hithe|Плащовий Причал|Плащового Причалу|Pascoe the Lamplighter|Паско Ліхтарник
The Candle Caves|Свічкові Печери|Свічкових Печер|Lowena Halfhand|Лоуена Пів-Долоні
Tollerscove|Бухта Митника|Бухти Митника|Captain Digory|Капітан Діґорі`,
  d_drowned: `Sorrowmere|Озеро Смутку|Озера Смутку|Drowned Priest Austol|Потонулий Священник Остол`,
  d_fogbeasts: `Hazefen|Мрячне Болото|Мрячного Болота|The Fog-Mother Zenna|Мати Туману Зенна`,
  d_deep: `Fathomdeep|Бездонна Глибінь|Бездонної Глибіні|Abyss-Priest Corantyn|Жрець Безодні Корантін`,
  d_plague: `Gallsump|Жовчна Твань|Жовчної Твані|Plague Doctor Elowen|Чумна Лікарка Еловен`,
  s_jackals: `Thirstwadi|Спрагле Ваді|Спраглого Ваді|Nasrin Laughing-Jaw|Насрін Смішлива Паща
Tawnydune|Руда Дюна|Рудої Дюни|Packlord Cassian|Володар Зграї Кассіан
The Milk Dunes|Молочні Дюни|Молочних Дюн|Livia the Scavenger|Лівія Падальниця
Laughing Reach|Смішливий Край|Смішливого Краю|Zahir Laughing-Jaw|Захір Смішлива Паща
The Fig Scrublands|Фігові Чагарі|Фігових Чагарів|Packlord Behrouz|Володар Зграї Бехруз
Heronwadi|Чаплине Ваді|Чаплиного Ваді|Aelia the Scavenger|Елія Падальниця
Lowdune|Низька Дюна|Низької Дюни|Packlord Tariq|Володар Зграї Тарік`,
  s_bandits: `Bronzegate|Бронзова Брама|Бронзової Брами|Sheikh Mardun|Шейх Мардун
Threewell|Три Криниці|Трьох Криниць|Soraya of the Red Sands|Сорая з Червоних Пісків
The Olive Oasis|Оливкова Оаза|Оливкової Оази|Raider-Prince Farid|Принц Налітників Фарід
Saffron Caravan|Шафрановий Караван|Шафранового Каравану|Drusus of the Red Sands|Друз із Червоних Пісків
Dustgate|Курна Брама|Курної Брами|Raider-Prince Omid|Принц Налітників Омід
The Falcon Wells|Соколині Криниці|Соколиних Криниць|Sheikh Valeria|Шейха Валерія
Oathwell|Криниця Присяги|Криниці Присяги|Raider-Prince Kaveh|Принц Налітників Каве`,
  s_scorpions: `Venompan|Отруйна Западина|Отруйної Западини|Scorpion Queen Shirin|Королева Скорпіонів Ширін
The Copper Saltflats|Мідні Солончаки|Мідних Солончаків|Junia Goldtail|Юнія Золотохвоста`,
  s_tombs: `Ambercrypt|Бурштиновий Склеп|Бурштинового Склепу|High Embalmer Decima|Верховна Бальзамувальниця Децима
The Ibis Tombs|Гробниці Ібіса|Гробниць Ібіса|Tomb-King Artaban|Король Гробниць Артабан`,
  s_sphinx: `Noonglass|Полуденне Скло|Полуденного Скла|Sphinx Theodora|Сфінкс Теодора`,
  s_djinn: `Saltmirage|Соляний Міраж|Соляного Міражу|Efreet Rostam|Іфрит Ростам
The Rose Firesands|Рожеві Вогняні Піски|Рожевих Вогняних Пісків|Djinn-Lord Bahram|Володар Джинів Баграм`,
  v_vermin: `Candledelve|Свічковий Викоп|Свічкового Викопу|Hedda Rusttooth|Гедда Іржавий Зуб
Pebbleshaft|Рінний Ствол|Рінного Ствола|Old Borin of the Pits|Старий Борін із Ям
The Penny Workings|Мідякові Виробки|Мідякових Виробок|Durga Tunnelking|Дурґа Володарка Штреків
Mossdelve|Моховий Викоп|Мохового Викопу|Old Agna of the Pits|Стара Аґна з Ям
Lamppit|Лампова Яма|Лампової Ями|Skorri Rusttooth|Скоррі Іржавий Зуб
The Wheel Tunnels|Колісні Тунелі|Колісних Тунелів|Brokk Tunnelking|Брокк Володар Штреків`,
  v_kobolds: `Kettlegate|Казанова Брама|Казанової Брами|Kobold-Chief Snik|Ватажок Кобольдів Снік
Sparkwarren|Іскристі Нори|Іскристих Нір|Rikka Firetail|Рікка Вогнехвоста
The Copper Slagheaps|Мідні Шлакові Гори|Мідних Шлакових Гір|Trapmaster Zub|Майстер Пасток Зуб
Bellowslag|Міховий Шлак|Міхового Шлаку|Kobold-Chief Yipra|Ватажка Кобольдів Їпра
The Toad Smokepits|Жаб'ячі Димниці|Жаб'ячих Димниць|Dregg Firetail|Дреґґ Вогнехвіст
Tongsgate|Кліщова Брама|Кліщової Брами|Trapmaster Quill|Майстер Пасток Квілл
Hobwarren|Гобові Нори|Гобових Нір|Kobold-Chief Marrak|Ватажок Кобольдів Маррак`,
  v_golems: `Plumbhall|Свинцева Зала|Свинцевої Зали|Rune-Warden Thrain|Рунний Вартовий Траїн
Hammerdeep|Молотова Глибінь|Молотової Глибіні|Dagna the Unsleeping|Даґна Безсонна
The Granite Forgehalls|Гранітні Кузні|Гранітних Кузень|Forgemaster Ivar|Майстер Кузні Івар`,
  v_fire: `Redflow|Червоний Потік|Червоного Потоку|Magma-Lord Surtin|Володар Магми Суртін
The Torch Firefalls|Смолоскипні Вогнеспади|Смолоскипних Вогнеспадів|Helka the Ever-Burning|Гелька Вічнопалаюча`,
  y_beasts: `Hazelglade|Ліщинова Галявина|Ліщинової Галявини|Aelar, Lord of the Glade|Аелар, Володар Галявини
Fawnwood|Оленятковий Ліс|Оленяткового Лісу|Niamh Stagheart|Ніам Оленяче Серце
The Otter Glades|Видрині Галявини|Видриних Галявин|The Great Boar Orvek|Великий Кабан Орвек
Lindendell|Липова Долина|Липової Долини|Sorrel Stagheart|Соррел Оленяче Серце
The Bee Greenwood|Бджолиний Зелений Ліс|Бджолиного Зеленого Лісу|Faelan, Lord of the Glade|Фаелан, Володар Галявини
Brookglade|Струмкова Галявина|Струмкової Галявини|The Great Boar Tusker|Великий Кабан Іклань`,
  y_fey: `Thimblering|Наперсткове Кільце|Наперсткового Кільця|Fey Queen Lunet|Королева Фей Лунет
Dewshine|Росяне Сяйво|Росяного Сяйва|Puck the Trickster|Пак Пустун
The Cricket Fairy Rings|Цвіркунові Чарівні Кільця|Цвіркунових Чарівних Кілець|Thistle-Lord Ossian|Володар Будяків Оссіан
Bellmere|Дзвіночкове Озерце|Дзвіночкового Озерця|Fey Queen Isolde|Королева Фей Ізольда
The Moth Glimmerwood|Метеликовий Мерехтливий Ліс|Метеликового Мерехтливого Лісу|Nim the Trickster|Нім Пустунка
Acornring|Жолудеве Кільце|Жолудевого Кільця|Thistle-Lord Bran|Володар Будяків Бран
Primroseshine|Первоцвітове Сяйво|Первоцвітового Сяйва|Fey Queen Maeve|Королева Фей Мейв`,
  y_spiders: `The Dew Webwood|Росяний Павутинний Ліс|Росяного Павутинного Лісу|Spider-Queen Ailis|Королева Павуків Ейліс`,
  y_treants: `Alderbough|Вільхова Гілка|Вільхової Гілки|Oakfather Caradoc|Батько Дубів Карадок`,
  y_fen: `Coltsfen|Мати-й-мачушне Болото|Мати-й-мачушного Болота|Bog-Hag Morwen|Болотна Відьма Морвен`,
  y_corrupt: `Ashenblight|Попеляста Скверна|Попелястої Скверни|Thorn-Druid Cathal|Терновий Друїд Катал
The Hemlock Withered Groves|Болиголовові Зів'ялі Гаї|Болиголовових Зів'ялих Гаїв|Rhiann the Fallen|Ріанн Полегла`,
  l_bandits: `Appleford|Яблуневий Брід|Яблуневого Броду|Wat the Highwayman|Ват Розбійник з Битого Шляху
Cartley|Возова Луговина|Возової Луговини|Outlaw-Captain Maud|Капітанка Розбійників Мод
The Lark Downs|Жайворонкові Пагорби|Жайворонкових Пагорбів|Hugh Greenhood|Г'ю Зелений Каптур
Tollerton|Митникове Село|Митникового Села|Outlaw-Captain Piers|Капітан Розбійників Пірс
The Quince Hedgerows|Айвові Живоплоти|Айвових Живоплотів|Rosamund Greenhood|Розамунда Зелений Каптур
Millford|Млиновий Брід|Млинового Броду|Joss the Highwayman|Джосс Розбійник з Битого Шляху`,
  l_beasts: `Ewemoor|Овече Пустище|Овечого Пустища|Bertram the Great Bear|Бертрам Великий Ведмідь
Curlewheath|Кроншнепів Верес|Кроншнепового Вересу|Moor-Beast Godiva|Звірина Пусток Ґодіва
The Bracken High Heath|Папоротеве Високе Вересовище|Папоротевого Високого Вересовища|Alaric Blackmane|Аларік Чорногрив
Hawkcrag|Яструбина Скеля|Яструбиної Скелі|Moor-Beast Osric|Звір Пусток Озрік
The Sheep Moors|Овечі Пустки|Овечих Пусток|Matilda the Great Bear|Матильда Велика Ведмедиця
Thistlemoor|Будякове Пустище|Будякового Пустища|Cedric Blackmane|Седрік Чорногрив`,
  l_knights: `Lancekeep|Списова Твердиня|Списової Твердині|Dame Yseult the Unbowed|Леді Ізольт Незламна`,
  l_dead: `Drummerfield|Поле Барабанника|Поля Барабанника|The Dead Marshal Godfrey|Мертвий Маршал Ґодфрі`,
  l_griffons: `Skylarkcliff|Небесна Круча|Небесної Кручі|Storm-Rider Isabeau|Вершниця Бурі Ізабо`,
  t_thorns: `Bristlethorn|Щетинистий Терен|Щетинистого Терену|Rosewyn, Thorn-Herald|Розвін, Терновий Герольд
The Snag Thickets|Корчуваті Хащі|Корчуватих Хащ|Oswin Hookhand|Освін Гакорукий`,
  t_ruins: `Bellfall|Занепалий Дзвін|Занепалого Дзвону|Corvin the Last Mayor|Корвін Останній Мер
The Broken Lost Halls|Розбиті Загублені Зали|Розбитих Загублених Залів|The Hollow Lord Emeric|Порожній Лорд Емерік
Dustwick|Курне Селище|Курного Селища|Ysolt of the Fallen Court|Ізольт із Полеглого Двору`,
  t_wild: `Hornheath|Ріжкове Вересовище|Ріжкового Вересовища|Huntsman Garrick|Ловчий Ґаррік
The Hound Wildlands|Гончі Дикі Землі|Гончих Диких Земель|Master of Hounds Brisa|Володарка Гончих Бріза`,
  a_crater: `Splinterglow|Скалкове Сяйво|Скалкового Сяйва|The Crystal Seer Vael|Кришталевий Провидець Ваель`,
  r_kaldmark: `Isfoss|Крижаний Поріг|Крижаного Порога|Old Nokk of Isfoss|Старий Нокк із Крижаного Порога
Meltmark|Талий Край|Талого Краю|Thawmother Hild|Мати Відлиги Гільд
The Otter Rapids|Видрячі Пороги|Видрячих Порогів|Gorm Undertow|Ґорм Підводна Течія
Silverrun|Срібна Течія|Срібної Течії|Thawmother Solva|Мати Відлиги Сольва
Floebank|Крижинний Берег|Крижинного Берега|Ragna Undertow|Раґна Підводна Течія
The Salmon Weirs|Лососеві Загати|Лососевих Загат|Old Nokk of the Weirs|Старий Нокк із Загат`,
  r_duskmere: `Siltmouth|Мулисте Гирло|Мулистого Гирла|Ferryman Withy|Поромник Візі
Oxbow Rest|Стариця Спочинку|Стариці Спочинку|Granny Undertow|Бабуся Вирва
The Pike Backwaters|Щучі Заводі|Щучих Заводей|Ferryman Colm|Поромник Колм
Rushwater|Ситникова Вода|Ситникової Води|Marl the Weir-Drowner|Марл Загатний Топитель
Bargegrave|Могила Барж|Могили Барж|Ferryman Nance|Поромниця Ненс
The Willow Backwaters|Вербові Заводі|Вербових Заводей|Tibb the Weir-Drowner|Тібб Загатний Топитель
Mudlark Reach|Мулярчин Плин|Мулярчиного Плину|Granny Silt|Бабуся Намул`,
  r_sunreach: `Firstwater|Перша Вода|Першої Води|Flood-Caller Imran|Кликун Повені Імран
Papyrus Bend|Папірусний Закрут|Папірусного Закруту|Old Sobek-Tooth|Старий Собеків Зуб
The Lotus Shallows|Лотосові Мілини|Лотосових Мілин|Flood-Caller Neith|Кликунка Повені Нейт
Reedwadi|Очеретяне Ваді|Очеретяного Ваді|The Thirsty Priest Hanno|Спраглий Жрець Ганнон
Greenbank|Зелений Берег|Зеленого Берега|Old Hundred-Teeth|Старий Сто Зубів
The Ibis Shallows|Мілини Ібіса|Мілин Ібіса|Flood-Caller Dalia|Кликунка Повені Далія`,
  r_varnholt: `Steamford|Паровий Брід|Парового Броду|Boiler-King Grum|Король Котлів Ґрум
Hissing Cut|Шипляча Просіка|Шиплячої Просіки|Scald the Unquenched|Скальд Непогашений
The Kettle Springs|Казанові Джерела|Казанових Джерел|Boiler-Queen Asta|Королева Котлів Аста
Quenchwater|Гартівна Вода|Гартівної Води|Old Rustgill|Старий Іржавий Зябер
Sluicegate|Шлюзна Брама|Шлюзної Брами|Boiler-King Dorn|Король Котлів Дорн
The Warm Springs|Теплі Джерела|Теплих Джерел|Fizz the Unquenched|Фізз Непогашена`,
  r_sylvarran: `Willowrun|Вербова Течія|Вербової Течії|Rusalka Oriel|Русалка Оріель
Minnowbrook|Пічкуровий Струмок|Пічкурового Струмка|Old Man Alderroot|Дід Вільховий Корінь
The Lily Meanders|Лілейні Закрути|Лілейних Закрутів|Rusalka Seren|Русалка Серен
Kingfisher Bend|Рибалоччин Закрут|Рибалоччиного Закруту|Antler-in-the-Reeds|Роги в Очереті
Springmere|Джерельне Озеро|Джерельного Озера|Rusalka Vesna|Русалка Весна
The Bittern Meanders|Бугаєві Закрути|Бугаєвих Закрутів|Old Man Sedge|Дід Осока
Dewbrook|Росяний Струмок|Росяного Струмка|Two-Moons-in-the-Water|Два Місяці у Воді`,
  r_valdremar: `Bridgewick|Мостове Село|Мостового Села|Ser Drustan of the Toll|Сер Драстан Мостовий
Watermeadow|Заливна Лука|Заливної Луки|Miller Gaunt|Мельник Ґонт
The Swan Reaches|Лебедині Плеса|Лебединих Плес|Dame Avice of the Toll|Леді Евіс Мостова
Osierham|Лозове Село|Лозового Села|Miller Threnody|Мельниця Тренодія
Kingsweir|Королівська Загата|Королівської Загати|Ser Wulfric of the Toll|Сер Вульфрік Мостовий
The Mill Reaches|Млинові Плеса|Млинових Плес|Miller Black|Мельник Блек`,
};
export const PLACES = {
  k_wolves: `The % Wolf Runs|Вовчі Гони %|Вовчих Гонів %
The % Den|Лігво %|Лігва %
The % Drifts|Кучугури %|Кучугур %`,
  k_raiders: `The % Longhouses|Довгі Доми %|Довгих Домів %
% Landing|Причал %|Причалу %
The % Boatsheds|Човнярні %|Човнярень %`,
  k_trolls: `The % Boulder Field|Валунне Поле %|Валунного Поля %`,
  k_draugr: `The % Howe|Могильник %|Могильника %
% Ship-Graves|Корабельні Могили %|Корабельних Могил %`,
  d_crabs: `The % Mudflats|Мулисті Обмілини %|Мулистих Обмілин %
The % Rockpools|Скельні Заводі %|Скельних Заводей %
The % Shingle Bank|Рінь %|Ріні %`,
  d_smugglers: `The % Smugglers' Caves|Печери Контрабандистів %|Печер Контрабандистів %
% Hidden Quay|Прихований Пірс %|Прихованого Пірса %
The % Cellars|Льохи %|Льохів %`,
  d_drowned: `The % Drowned Village|Затоплене Село %|Затопленого Села %`,
  d_fogbeasts: `The % Fog Banks|Туманні Пасма %|Туманних Пасом %`,
  d_deep: `The % Leviathan Bones|Кістки Левіафана %|Кісток Левіафана %`,
  d_plague: `The % Plague Pits|Чумні Ями %|Чумних Ям %`,
  s_jackals: `The % Scrub|Чагарник %|Чагарнику %
The % Hyena Rocks|Гієнячі Скелі %|Гієнячих Скель %
The % Dry Wells|Сухі Криниці %|Сухих Криниць %`,
  s_bandits: `The % Caravan Road|Караванний Шлях %|Караванного Шляху %
% Dry Fort|Сухий Форт %|Сухого Форту %
The % Tent Camp|Наметовий Табір %|Наметового Табору %`,
  s_scorpions: `The % Scorpion Nests|Скорпіонові Гнізда %|Скорпіонових Гнізд %
The % Sun-Bleached Bones|Вибілені Кістки %|Вибілених Кісток %`,
  s_tombs: `The % Embalmers' Hall|Зала Бальзамувальників %|Зали Бальзамувальників %
% Sealed Pyramid|Запечатана Піраміда %|Запечатаної Піраміди %`,
  s_sphinx: `The % Sun Temple|Сонячний Храм %|Сонячного Храму %`,
  s_djinn: `The % Smoke Palace|Димовий Палац %|Димового Палацу %
The % Brass City|Латунне Місто %|Латунного Міста %`,
  v_vermin: `The % Old Workings|Старі Виробки %|Старих Виробок %
The % Spoil Heaps|Терикони %|Териконів %
The % Collapsed Seam|Обвалений Пласт %|Обваленого Пласта %`,
  v_kobolds: `The % Kobold Warrens|Кобольдські Нори %|Кобольдських Нір %
The % Slag Camp|Шлаковий Табір %|Шлакового Табору %
The % Firetraps|Вогняні Пастки %|Вогняних Пасток %`,
  v_golems: `The % Rune Forge|Рунна Кузня %|Рунної Кузні %
The % Stone Guard|Кам'яна Варта %|Кам'яної Варти %
The % Abandoned Halls|Покинуті Зали %|Покинутих Залів %`,
  v_fire: `% Magma Pools|Магмові Озера %|Магмових Озер %
The % Black Glass|Чорне Скло %|Чорного Скла %`,
  y_beasts: `The % Deer Paths|Оленячі Стежки %|Оленячих Стежок %
% Hollow|Виярок %|Виярку %
The % Bramble Thickets|Ожинові Хащі %|Ожинових Хащ %`,
  y_fey: `The % Glimmer Pools|Мерехтливі Ставки %|Мерехтливих Ставків %
% Moonglade|Місячна Прогалина %|Місячної Прогалини %
The % Toadstool Circle|Поганкове Коло %|Поганкового Кола %`,
  y_spiders: `The % Silk Trees|Шовкові Дерева %|Шовкових Дерев %`,
  y_treants: `The % Root Halls|Кореневі Зали %|Кореневих Залів %`,
  y_fen: `% Willow Marsh|Вербове Болото %|Вербового Болота %`,
  y_corrupt: `The % Blighted Grove|Осквернений Гай %|Оскверненого Гаю %
The % Dead Ring|Мертве Кільце %|Мертвого Кільця %`,
  l_bandits: `The % Old Mill|Старий Млин %|Старого Млина %
% Crossroads|Роздоріжжя %|Роздоріжжя %
The % Outlaw Camp|Розбійницький Табір %|Розбійницького Табору %`,
  l_beasts: `The % Tor|Стрімчак %|Стрімчака %
% Moorland|Пустки %|Пусток %
The % Standing Stones|Менгіри %|Менгірів %`,
  l_knights: `The % Tourney Field|Турнірне Поле %|Турнірного Поля %`,
  l_dead: `The % Mass Graves|Братські Могили %|Братських Могил %`,
  l_griffons: `The % Wind Ledges|Вітряні Уступи %|Вітряних Уступів %`,
  t_thorns: `The % Briar Wall|Тернова Стіна %|Тернової Стіни %
The % Thorn Maze|Колючий Лабіринт %|Колючого Лабіринту %`,
  t_ruins: `The % Overgrown Palace|Зарослий Палац %|Зарослого Палацу %
% Empty Square|Порожня Площа %|Порожньої Площі %
The % Last Chapel|Остання Каплиця %|Останньої Каплиці %`,
  t_wild: `The % Hunting Ground|Мисливські Угіддя %|Мисливських Угідь %
% Bonefield|Поле Кісток %|Поля Кісток %`,
  a_crater: `The % Glowing Cracks|Сяйні Тріщини %|Сяйних Тріщин %`,
  r_kaldmark: `The % Ice Bridge|Крижаний Міст %|Крижаного Моста %
The % Thaw Pools|Талі Озерця %|Талих Озерець %
% Falls|Водоспад %|Водоспаду %`,
  r_duskmere: `The % Sunken Ferry|Затонулий Пором %|Затонулого Порома %
The % Reed Beds|Очерети %|Очеретів %
% Oxbow|Стариця %|Стариці %`,
  r_sunreach: `The % Flooded Shrine|Затоплене Святилище %|Затопленого Святилища %
The % Reed Banks|Очеретяні Береги %|Очеретяних Берегів %
% Ford|Брід %|Броду %`,
  r_varnholt: `The % Steam Vents|Парові Отвори %|Парових Отворів %
The % Flooded Shaft|Затоплений Ствол %|Затопленого Ствола %
% Sluices|Шлюзи %|Шлюзів %`,
  r_sylvarran: `The % Drowned Roots|Затоплене Коріння %|Затопленого Коріння %
The % Silver Pools|Срібні Плеса %|Срібних Плес %
% Shallows|Мілина %|Мілини %`,
  r_valdremar: `The % Drowned Mill|Затоплений Млин %|Затопленого Млина %
The % Towpath|Бечівник %|Бечівника %
% Weir|Загата %|Загати %`,
};
// What came up with the water, one family for each kingdom, for levels 6 to 14: [English, Ukrainian] everywhere. kin: how it fights (tank, glass, avg).
export const RIVER = {
  kaldmark: { terrain: 'ice', dmg: 'frost', pack: null,
    desc: ['A river runs here again, under ice as thin as a promise. Forty years it lay in the roots of the thorns, and it has not come back alone.', 'Тут знову тече річка, під кригою, тонкою, мов обіцянка. Сорок років вона пролежала в корінні терну й повернулася не сама.'],
    place: ['Meltwater, black stones and ice that groans when you step on it.', 'Тала вода, чорне каміння й крига, що стогне під ногою.'],
    boss: ['It drank with the thorns for forty years, and it does not want to give the water back.', 'Воно сорок років пило разом із терном і не хоче віддавати воду.'],
    mons: [['Ice Pike', 'Крижана щука', 'крижаної щуки', 'glass', 'frost', 'You see the hole in the ice. It sees you.', 'Ти бачиш ополонку. Щука бачить тебе.'],
      ['River Troll', 'Річковий троль', 'річкового троля', 'tank', 'physical', 'It has found a bridge to live under. It has waited forty years for one.', 'Він знайшов міст, під яким можна жити. Чекав на нього сорок років.'],
      ['Snowmelt Wraith', 'Талий привид', 'талого привида', 'glass', 'frost', 'Somebody who tried the ice in the first spring after the Thornfall.', 'Хтось, хто спробував кригу в першу весну після Тернопаду.'],
      ['Tusked Otter', 'Іклата видра', 'іклатої видри', 'avg', 'physical', 'It cracks shields the way other otters crack mussels.', 'Трощить щити так, як інші видри трощать мушлі.'],
      ['Frost Heron', 'Морозна чапля', 'морозної чаплі', 'avg', 'frost', 'It stands so still that the ice has grown around its legs.', 'Стоїть так нерухомо, що крига обросла їй ноги.']] },
  duskmere: { terrain: 'fen', dmg: 'poison', pack: null,
    desc: ['Brown water, reeds and a ferry that nobody rows. The old river maps of Duskmere are right again, and nobody likes what is on them.', 'Бура вода, очерет і пором, яким ніхто не править. Старі річкові мапи Дускміру знову правдиві, і нікому не подобається те, що на них.'],
    place: ['Mud up to the knee, and the river talks in its sleep.', 'Мулу по коліна, а річка балакає уві сні.'],
    boss: ['The fare is one coin or one passenger.', 'Плата за перевіз: одна монета або один пасажир.'],
    mons: [['Mud Lamprey', 'Мулова мінога', 'мулової міноги', 'glass', 'poison', 'All mouth. The rest of it is there to carry the mouth around.', 'Суцільна паща. Решта потрібна лише для того, щоб ту пащу носити.'],
      ['Reed Drowner', 'Очеретяний топитель', 'очеретяного топителя', 'avg', 'frost', 'It asks for the time in a very polite voice, from under the water.', 'Дуже чемно питає, котра година, з-під води.'],
      ['Barge Rat', 'Баржовий щур', 'баржового щура', 'glass', 'physical', 'The barge went down. The rat did not.', 'Баржа потонула. Щур ні.'],
      ['Snapping Turtle', 'Кусюча черепаха', 'кусючої черепахи', 'tank', 'physical', 'Older than the war, and in no hurry about you either.', 'Старша за війну, і з тобою теж не поспішає.'],
      ['River Wrecker', 'Річковий мародер', 'річкового мародера', 'avg', 'physical', 'New river, old trade.', 'Річка нова, а ремесло старе.']] },
  sunreach: { terrain: 'desert', dmg: 'physical', pack: null,
    desc: ['There is a river in the sand, brown and wide, where there was none last week. The priests of Aurelis measure it every morning to be sure.', 'Посеред піску тече річка, бура й широка, хоча ще минулого тижня її не було. Жерці Авреліса щоранку міряють її, щоб пересвідчитися.'],
    place: ['Green banks a hundred steps wide, and beyond them only sand.', 'Зелені береги завширшки сто кроків, а далі самий пісок.'],
    boss: ['The flood obeys this one, or at least it says so.', 'Повінь його слухає. Принаймні так воно каже.'],
    mons: [['River Crocodile', 'Річковий крокодил', 'річкового крокодила', 'tank', 'physical', 'Nobody knows where it waited for forty years. It is not telling.', 'Ніхто не знає, де він чекав сорок років. Сам не каже.'],
      ['Reed Cobra', 'Очеретяна кобра', 'очеретяної кобри', 'glass', 'poison', 'The reeds hiss when the wind blows. And when it does not.', 'Очерет шипить, коли дме вітер. І коли не дме, теж.'],
      ['Flood Scarab', 'Повеневий скарабей', 'повеневого скарабея', 'avg', 'physical', 'It rolls balls of river mud, and now and then a boot.', 'Котить кульки з річкового мулу, а часом і чобіт.'],
      ['Water Raider', 'Водний налітник', 'водного налітника', 'avg', 'physical', 'He robbed caravans until the caravans took to boats.', 'Грабував каравани, аж поки каравани пересіли на човни.'],
      ['Mud Hippo', 'Мулистий бегемот', 'мулистого бегемота', 'tank', 'physical', 'It looks like an island. Do not land on it.', 'Схожий на острівець. Не висаджуйся на нього.']] },
  varnholt: { terrain: 'cavern', dmg: 'fire', pack: null,
    desc: ['The river came back through the oldest shafts, met the fire, and the two are still arguing. You can hear the hissing from a mile away.', 'Річка повернулася крізь найстаріші стволи, зустріла вогонь, і вони досі сперечаються. Шипіння чути за милю.'],
    place: ['Hot fog, wet rock and a floor that is warm in the wrong places.', 'Гарячий туман, мокра скеля й підлога, тепла не там, де треба.'],
    boss: ['It was put out once. It did not care for it.', 'Його вже раз погасили. Йому не сподобалося.'],
    mons: [['Steam Imp', 'Паровий біс', 'парового біса', 'glass', 'fire', 'A fire imp fell into the river. This came out.', 'Вогняний біс упав у річку. Виліз ось цей.'],
      ['Cave Newt', 'Печерний тритон', 'печерного тритона', 'avg', 'poison', 'It is blind, wet and as long as a mine cart.', 'Сліпий, мокрий і завдовжки з вагонетку.'],
      ['Rust Golem', 'Іржавий голем', 'іржавого голема', 'tank', 'physical', 'Forty years dry, one week wet.', 'Сорок років у сухому, тиждень у мокрому.'],
      ['Boiled Crab', 'Варений краб', 'вареного краба', 'tank', 'fire', 'It lives in water that would cook you. It is already cooked and does not mind.', 'Живе у воді, яка зварила б тебе. Сам він уже варений і не скаржиться.'],
      ['Drowned Miner', 'Потонулий шахтар', 'потонулого шахтаря', 'avg', 'frost', 'The water found him before the rescue party did.', 'Вода знайшла його раніше за рятувальників.']] },
  sylvarran: { terrain: 'meadow', dmg: 'arcane', pack: null,
    desc: ['The Covenant sang to dry stream beds for forty years. Now that the water answers, the singers are not sure it is the same water.', 'Сорок років Ковенант співав висохлим річищам. Тепер, коли вода відповідає, співці не певні, що це та сама вода.'],
    place: ['Clear water over white stones, and willows that were not here in autumn.', 'Чиста вода над білим камінням і верби, яких восени тут не було.'],
    boss: ['The river dreamed for forty years. This is one of the dreams.', 'Річка бачила сни сорок років. Це один із них.'],
    mons: [['Willow Nixie', 'Вербова мавка', 'вербової мавки', 'glass', 'arcane', 'She combs her hair with a fishbone and hums your name.', "Розчісується риб'ячою кісткою й наспівує твоє ім'я."],
      ['Brook Elemental', 'Струмковий елементаль', 'струмкового елементаля', 'avg', 'frost', 'A brook that got up to see where it was going.', 'Струмок, який підвівся глянути, куди тече.'],
      ['Moss Toad', 'Мохова жаба', 'мохової жаби', 'tank', 'poison', 'It swallows ducks whole. You are a little bigger than a duck.', 'Ковтає качок цілими. Ти трохи більший за качку.'],
      ['River Stag', 'Річковий олень', 'річкового оленя', 'avg', 'physical', 'Water runs from its antlers and never stops.', 'З його рогів стікає вода й ніяк не стече.'],
      ['Dragonfly Swarm', 'Рій бабок', 'рою бабок', 'glass', 'lightning', 'Beautiful, until they notice you.', 'Краса, доки тебе не помітять.']] },
  valdremar: { terrain: 'meadow', dmg: 'physical', pack: null,
    desc: ['Water-meadows, mills and toll bridges that charged nobody for forty years. The king wants his tolls back, and so do some others.', 'Заливні луки, млини й мостові застави, де сорок років ні з кого не брали мита. Король хоче повернути своє мито, і не лише король.'],
    place: ['The mill wheel turns again. Nobody has opened the mill yet.', 'Млинове колесо знову крутиться. Млина ще ніхто не відчиняв.'],
    boss: ['Forty years of tolls, all collected here. The books are a little behind.', 'Воно збирає мито сорок років. Трохи відстало від справ.'],
    mons: [['Toll Knight', 'Мостовий лицар', 'мостового лицаря', 'tank', 'physical', 'The bridge fell long ago. His orders did not.', 'Міст давно впав. Його наказ ні.'],
      ['Mill Ghost', 'Млиновий привид', 'млинового привида', 'glass', 'shadow', 'White from head to foot. That is not flour.', 'Білий з голови до ніг. І це не борошно.'],
      ['Bank Boar', 'Береговий кабан', 'берегового кабана', 'avg', 'physical', 'It learned to swim last week and is very proud of it.', 'Минулого тижня навчився плавати й дуже цим пишається.'],
      ['Weir Eel', 'Загатний вугор', 'загатного вугра', 'glass', 'lightning', 'The miller used to light his lamp with one.', 'Мельник колись засвічував таким лампу.'],
      ['River Poacher', 'Річковий браконьєр', 'річкового браконьєра', 'avg', 'physical', 'All fish belong to the king. He disagrees.', 'Уся риба належить королю. Він так не вважає.']] },
};
// The four new lands of Hearthmoor Isle: hand-made, in the order of their level.
export const ISLE = [
  { id: 'gull_meadows', terrain: 'meadow', name: ['Gull Meadows', 'Чайчині Луки', 'Чайчиних Лук'], place: ['The Tern Banks', 'Крячкові Береги', 'Крячкових Берегів'],
    desc: ['The sea took these meadows forty years ago and gave them back in one night. The grass still tastes of salt, and the goats of the isle love it.', 'Сорок років тому море забрало ці луки, а тоді повернуло за одну ніч. Трава досі солона, і острівні кози її обожнюють.'],
    placeDesc: ['Wet grass, white shells and nests you should not step on.', 'Мокра трава, білі мушлі й гнізда, на які краще не наступати.'],
    boss: ['The Goose of Gull Meadows', 'Гуска з Чайчиних Лук', 'Nobody on the isle laughs about the goose.', 'На острові з цієї гуски ніхто не сміється.'],
    mons: [['Salt Hare', 'Солоний заєць', 'солоного зайця', 'glass', 'physical', 'It kicks first and runs later.', 'Спершу хвицяє, а тікає потім.'],
      ['Nest Robber Crow', 'Ворона-гніздорийка', 'ворони-гніздорийки', 'avg', 'physical', 'It came for the eggs. You will do.', 'Прилетіла по яйця. Згодишся й ти.'],
      ['Marsh Beetle', 'Болотний жук', 'болотного жука', 'tank', 'poison', 'The size of a bucket, and as hard to dent.', 'Завбільшки з відро, і пробити його так само важко.']] },
  { id: 'driftwood_shore', terrain: 'coast', name: ['Driftwood Shore', 'Берег Плавуну', 'Берега Плавуну'], place: ['The Ribs of the Sea Ox', 'Ребра «Морського Вола»', 'Ребер «Морського Вола»'],
    desc: ['A long beach of grey timber. Half of it was ships. On the night the rivers came back, the oldest wrecks came up as well.', 'Довгий пляж, укритий сірим деревом. Половина з нього колись була кораблями. Тієї ночі, коли повернулися річки, піднялися й найстаріші враки.'],
    placeDesc: ['The ribs of a cargo ship stand in the sand like a gate.', 'Ребра вантажного корабля стоять у піску, мов брама.'],
    boss: ['Bosun Halloway', 'Боцман Галловей', 'He still wants the deck scrubbed.', 'Він і досі вимагає вишкребти палубу.'],
    mons: [['Driftwood Crab', 'Плавуновий краб', 'плавунового краба', 'tank', 'physical', 'It wears a piece of a ship, and you can still read the name on it.', 'Носить на собі шматок корабля, і назву ще можна прочитати.'],
      ['Beach Scavenger', 'Береговий збирач', 'берегового збирача', 'avg', 'physical', 'He says he saw it first, whatever it is.', 'Каже, що побачив це першим, хоч би що то було.'],
      ['Drowned Cabin Boy', 'Потонулий юнга', 'потонулого юнги', 'glass', 'frost', 'He was told to wait for the captain.', 'Йому сказали чекати на капітана.']] },
  { id: 'cloudberry_moor', terrain: 'fen', name: ['Cloudberry Moor', 'Морошкове Болото', 'Морошкового Болота'], place: ['The Lantern Path', 'Ліхтарна Стежка', 'Ліхтарної Стежки'],
    desc: ['Orange berries, black water. Old Mag pays well for the berries and does not say what for.', 'Помаранчеві ягоди, чорна вода. Стара Маґ добре платить за ці ягоди й не каже, навіщо вони їй.'],
    placeDesc: ['Planks across the bog. Somebody has moved a few of them.', 'Дошки через трясовину. Хтось кілька з них пересунув.'],
    boss: ['Mother Quag', 'Матінка Трясовина', 'The bog has a face, and it is not a friendly one.', 'Болото має обличчя, і воно не привітне.'],
    mons: [['Bog Wisp', 'Болотяний вогник', 'болотяного вогника', 'glass', 'arcane', 'It would like to show you the way. Its way.', 'Він залюбки покаже дорогу. Свою.'],
      ['Berry Bear', 'Ягідний ведмідь', 'ягідного ведмедя', 'tank', 'physical', 'Orange up to the ears, and not in the mood to share.', 'Помаранчевий по самі вуха, і ділитися не в настрої.'],
      ['Moor Adder', 'Болотна гадюка', 'болотної гадюки', 'glass', 'poison', 'The third plank from the left.', 'Третя дошка зліва.']] },
  { id: 'beacon_hill', terrain: 'highland', name: ['Beacon Hill', 'Маяковий Пагорб', 'Маякового Пагорба'], place: ['The Cold Beacon', 'Холодний Маяк', 'Холодного Маяка'],
    desc: ['From up here you can see the coast of the great land, and how far away it is now. The beacon has been cold since the Thornfall, but something keeps it swept.', 'Звідси видно берег великої землі й те, як далеко вона тепер. Маяк холодний від самого Тернопаду, але хтось і досі тут підмітає.'],
    placeDesc: ['A round tower without a roof. The stairs are clean.', 'Кругла вежа без даху. Сходи чисті.'],
    boss: ['Keeper Aldous', 'Доглядач Елдос', 'The light went out in his watch. He would like somebody to blame.', 'Світло згасло в його зміну. Він шукає, кого б звинуватити.'],
    mons: [['Hill Ram', 'Гірський баран', 'гірського барана', 'tank', 'physical', 'It has never met anything it would step aside for.', 'Ще не траплялося такого, кому він дав би дорогу.'],
      ['Soot Imp', 'Сажовий біс', 'сажового біса', 'glass', 'fire', 'All that is left of a very big fire.', 'Усе, що лишилося від дуже великого вогню.'],
      ['Tower Sentry', 'Вежовий вартовий', 'вежового вартового', 'avg', 'shadow', 'He asks for the password. It changed forty years ago.', 'Питає пароль. Його змінили сорок років тому.']] },
];
// The fourteen main bridges, by the two sides they join.
export const BRIDGES = {
  'sunreach|varnholt': ['The Ledger Bridge', 'Рахунковий міст'], 'sylvarran|wild': ['The Last Lantern Bridge', 'Міст Останнього Ліхтаря'],
  'kaldmark|valdremar': ['The Diadem Bridge', 'Міст Діадеми'], 'ashcross|sunreach': ['The Prism Bridge', 'Призматичний міст'],
  'duskmere|sunreach': ['The Salt and Gold Bridge', 'Міст Солі й Золота'], 'ashcross|kaldmark': ['The Thunder Bridge', 'Громовий міст'],
  'duskmere|kaldmark': ['The Longship Bridge', 'Міст Драккарів'], 'sylvarran|valdremar': ['The Hart Bridge', 'Оленячий міст'],
  'varnholt|wild': ['The Obsidian Bridge', 'Обсидіановий міст'], 'ashcross|varnholt': ['The Glowworm Bridge', 'Міст Світляків'],
  'ashcross|duskmere': ['The Lantern Bridge', 'Ліхтарний міст'], 'ashcross|sylvarran': ['The Willow Bridge', 'Вербовий міст'],
  'ashcross|valdremar': ['The Oathstone Bridge', 'Міст Каменя Клятви'], 'ashcross|wild': ['The Briar Bridge', 'Терновий міст'],
};
// Monsters of the old families whose names nobody had to translate until now.
export const OLD = {
  'Hill Yeti': 'Гірський єті', 'It hunts in blizzards.': 'Полює в хуртовину.', 'Excise Turncoat': 'Митник-перекинчик',
  'He used to hunt smugglers. Now he is paid better.': 'Колись він ловив контрабандистів. Тепер йому платять більше.', 'A ripple in the sand, then pain.': 'Брижі на піску, а тоді біль.',
  'Dune Lizard': 'Дюнна ящірка', 'Basking until you come too close.': 'Гріється, доки не підійдеш заблизько.', 'Mirage Stalker': 'Міражний переслідувач',
  'It is never where you see it.': 'Воно ніколи не там, де ти його бачиш.', 'Rock Beetle': 'Скельний жук', 'It eats ore. And picks.': 'Їсть руду. І кайла теж.',
  'Mine Bat': 'Шахтний кажан', 'A cloud of them in every shaft.': 'Їх по цілій хмарі в кожному стволі.', 'Clockwork Spider': 'Заводний павук', 'Tick, tick, bite.': 'Цок, цок, кусь.',
  'Fire Salamander': 'Вогняна саламандра', 'It swims in molten rock.': 'Плаває в розтопленому камені.', 'A ghost of soot and heat.': 'Привид із сажі та жару.',
  'Pixie': 'Піксі', 'Tiny, quick and very spiteful.': 'Маленька, прудка й дуже злостива.',
};
