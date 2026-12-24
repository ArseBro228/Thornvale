// v0.39.2: what the plain patterns of the workshops are called. A name says what the body of the piece is made of: an Oak Quarterstaff takes oak planks.
// The words stand in scripts/shapes/data.mjs (WORDS), one for every material and tier. gen.mjs writes the names into 0300.
// family (the id without its number): [words, English, Ukrainian, tiers (all of them when it is left out)]. # is the word.
export const FAMILIES = {
  shop_slash1: ['metal', '# Sword', 'Меч #'], shop_slash2: ['metal', '# Greatsword', 'Дворучний меч #'], shop_pierce1: ['metal', '# Dagger', 'Кинджал #'], shop_pierce2: ['metal', '# Warpick', 'Клевець #'],
  shop_blunt1: ['metal', '# Mace', 'Булава #'], shop_blunt2: ['metal', '# Maul', 'Кувалда #'], shop_pole1: ['metal', '# Spear', 'Спис #'], shop_pole2: ['metal', '# Halberd', 'Алебарда #'],
  shop_knuckles: ['metal', '# Knuckles', 'Кастети #'], shop_gauntlet: ['metal', '# Spiked Gauntlets', 'Шипасті рукавиці #'], shop_chain: ['metal', '# Chain Blade', 'Ланцюгове лезо #'], shop_scythe: ['metal', '# Scythe', 'Коса #'],
  shop_shield: ['metal', '# Shield', 'Щит #'], shop_spiked: ['metal', 'Spiked # Shield', 'Шипастий щит #'],
  shop_bow: ['wood', '# Bow', 'Лук #'], shop_crossbow: ['wood', '# Crossbow', 'Арбалет #'], shop_qstaff: ['wood', '# Quarterstaff', 'Бойовий посох #'], shop_staff: ['wood', '# Staff', 'Посох #'],
  shop_wand: ['wood', '# Wand', 'Жезл #'], shop_totem: ['wood', '# Totem', 'Тотем #'], shop_lute: ['wood', '# Lute', 'Лютня #'], tool_rod: ['carved', "# Enchanter's Rod", 'Жезл зачарувальника #'],
  shop_heavy_chest: ['plate', '# Breastplate', 'Кіраса #'], shop_heavy_feet: ['plate', '# Sabatons', 'Латні чоботи #'], shop_heavy_hands: ['plate', '# Gauntlets', 'Латні рукавиці #'], shop_heavy_head: ['plate', '# Helm', 'Шолом #'],
  shop_heavy_legs: ['plate', '# Greaves', 'Латні поножі #'], shop_heavy_shoulders: ['plate', '# Pauldrons', 'Латні наплічники #'], shop_blindfold: ['plate', '# Blindfold', "Пов'язка на очі #"],
  // Medium armor: scales sewn on leather, and most of it is leather.
  shop_medium_chest: ['hide', '# Hauberk', 'Луската кольчуга #'], shop_medium_feet: ['hide', '# Scale Boots', 'Лускаті чоботи #'], shop_medium_hands: ['hide', '# Scale Gauntlets', 'Лускаті рукавиці #'], shop_medium_head: ['hide', '# Coif', 'Лускатий каптур #'],
  shop_medium_legs: ['hide', '# Chausses', 'Лускаті ногавиці #'], shop_medium_shoulders: ['hide', '# Shoulderguards', 'Лускаті наплічники #'], shop_shroud: ['hide', '# Shroud', 'Саван #'],
  shop_light_chest: ['hide', '# Jerkin', 'Куртка #'], shop_light_feet: ['hide', '# Boots', 'Чоботи #'], shop_light_hands: ['hide', '# Gloves', 'Рукавиці #'], shop_light_head: ['hide', '# Cap', 'Шапка #'],
  shop_light_legs: ['hide', '# Breeches', 'Бриджі #'], shop_light_shoulders: ['hide', '# Spaulders', 'Наплічники #'], shop_twohood: ['hide', '# Two-Sided Hood', 'Двобічний каптур #'], shop_goggles: ['hide', '# Goggles', 'Окуляри #'],
  shop_nightcap: ['cloth', '# Nightcap', 'Нічний ковпак #'], shop_veil: ['cloth', '# Veil', 'Вуаль #'],
  // These keep the names of their own that they have in the other tiers (a Village Clock Hand, a Sea-Chart Paper Hat): only what named a wrong material changes.
  shop_quill: ['wood', '# Quill', 'Перо #', [8, 10, 12, 14, 15, 16, 17, 18]], shop_paperhat: ['cloth', '# Paper Hat', 'Паперовий капелюх #', [8, 10, 12, 14, 15, 16, 17, 18]],
  shop_deck: ['wood', '# Deck of Cards', 'Колода карт #', [6, 7]], shop_gravespade: ['metal', '# Grave Spade', 'Заступ #', [7]], shop_trident: ['metal', '# Trident', 'Тризуб #', [9]],
  shop_mask: ['hide', '# Mask', 'Маска #', [11, 13]], shop_souwester: ['hide', "# Sou'wester", 'Зюйдвестка #', [7]],
};
/** Where the rule would stumble: "Scaled Leather Scale Boots", and in Ukrainian all medium armor of tier 5. */
export const SPECIAL = {
  'Scaled Leather Scale Boots': ['Scaled Leather Mail Boots', 'Кольчужні чоботи з лускатої шкіри'],
  'Scaled Leather Scale Gauntlets': ['Scaled Leather Mail Gauntlets', 'Кольчужні рукавиці з лускатої шкіри'],
  'Scaled Leather Hauberk': ['Scaled Leather Hauberk', 'Кольчуга з лускатої шкіри'],
  'Scaled Leather Coif': ['Scaled Leather Coif', 'Кольчужний каптур з лускатої шкіри'],
  'Scaled Leather Chausses': ['Scaled Leather Chausses', 'Кольчужні ногавиці з лускатої шкіри'],
  'Scaled Leather Shoulderguards': ['Scaled Leather Shoulderguards', 'Кольчужні наплічники з лускатої шкіри'],
};
/** Two pieces that new heroes start with had the names that now belong to the workshops, and a quill of ghostbark was called after the beast of another tier. */
export const OTHERS = { ash_wand: ['Hearth Wand', 'Жезл від домашнього вогнища'], oak_totem: ['Worn Totem', 'Затертий тотем'], shop_quill_8: ['Hippogriff Quill', 'Перо гіпогрифа'] };
