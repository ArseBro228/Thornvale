// v0.38.0: the shapes of gear. A pattern (Iron Sword) can be made in several shapes (Iron Sabre, Iron Falchion): another name, another look, a plus and a minus. v0.38.1: armor too. v0.38.3: rings, necklaces and artifacts. v0.38.5: tools, belts, backpacks, camp gear and arrows.
// gen.mjs turns this into the rows of the table shapes and into src/lib/shapesdata.ts. The drawings are in src/lib/shapeart.ts, armorart.ts, jewelart.ts and toolart.ts.
import { TIERS } from '../tiers18/words.mjs';

/** What a shape is good at: k = what is left of attack, spell power and armor, speed = more or less of it, mods = its lines. For a one-handed weapon; a two-handed one gets TWO times as much. */
export const THEMES = {
  quick: { k: 0.85, speed: 0.055 }, heavy: { k: 1.17, speed: -0.047 },
  keen: { k: 0.93, mods: { crit: 0.04 } }, cruel: { k: 0.93, mods: { crit_dmg: 0.12 } }, sharp: { k: 0.93, mods: { pen: 0.08 } }, sure: { k: 0.95, mods: { acc: 0.06 } },
  double: { k: 0.88, mods: { double: 0.045 } }, first: { k: 0.93, mods: { first_strike: 0.16 } }, end: { k: 0.93, mods: { 'lo:dmg': 0.13 } }, breaker: { k: 0.93, mods: { 'broke:dmg': 0.15 } },
  wary: { k: 0.93, mods: { dodge: 0.024 } }, hurt: { k: 0.93, mods: { 'hurt:dmg': 0.12 } }, firm: { k: 0.95, mods: { tenacity: 0.12 } }, hale: { k: 0.93, mods: { hp_pct: 0.04 } },
  arcane: { k: 0.93, mods: { spen: 0.06 } }, deep: { k: 0.93, mods: { mana_pct: 0.1 } }, clear: { k: 0.95, mods: { mregen: 0.006 } }, kind: { k: 0.93, mods: { heal_pow: 0.1 } }, pack: { k: 0.93, mods: { ally_dmg: 0.1 } },
  // shields
  small: { k: 0.82, mods: { dodge: 0.026 } }, tall: { k: 1.16, speed: -0.045 }, kite: { k: 0.9, mods: { block: 0.04 } }, round: { k: 0.9, mods: { 'first:taken': -0.08 } }, horns: { k: 0.9, mods: { thorns: 0.03 } }, blades: { k: 0.92, mods: { first_strike: 0.1 } },
};
export const TWO = 1.6;

/** family: [hands, material its names begin with, [the plain shape, English and Ukrainian], [[id, English, Ukrainian, theme], ...]]. The order says which skill they ask for. */
export const WEAPONS = {
  slash1: [1, 'metal', ['Sword', 'Меч'], [['sabre', 'Sabre', 'Шабля', 'quick'], ['axe', 'Battle Axe', 'Бойова сокира', 'end'], ['falchion', 'Falchion', 'Фальшіон', 'cruel'], ['broadsword', 'Broadsword', 'Палаш', 'heavy'], ['cutlass', 'Cutlass', 'Абордажна шабля', 'wary']]],
  slash2: [2, 'metal', ['Greatsword', 'Дворучний меч'], [['claymore', 'Claymore', 'Клеймор', 'heavy'], ['greataxe', 'Greataxe', 'Велика сокира', 'end'], ['flamberge', 'Flamberge', 'Фламберг', 'cruel'], ['zweihander', 'Zweihander', 'Цвайгендер', 'wary']]],
  blunt1: [1, 'metal', ['Mace', 'Булава'], [['warhammer', 'War Hammer', 'Бойовий молот', 'heavy'], ['morningstar', 'Morning Star', 'Моргенштерн', 'sharp'], ['flail', 'Flail', 'Кистень', 'double'], ['flanged', 'Flanged Mace', 'Пернач', 'breaker']]],
  blunt2: [2, 'metal', ['Maul', 'Кувалда'], [['spikedclub', 'Spiked Club', 'Шипаста довбня', 'sharp'], ['greathammer', 'Great Hammer', 'Великий молот', 'heavy'], ['greatflail', 'Great Flail', 'Бойовий ціп', 'double'], ['stonebreaker', 'Stonebreaker', 'Каменелом', 'breaker']]],
  pierce1: [1, 'metal', ['Dagger', 'Кинджал'], [['stiletto', 'Stiletto', 'Стилет', 'sharp'], ['dirk', 'Dirk', 'Дирк', 'first'], ['rapier', 'Rapier', 'Рапіра', 'keen'], ['kris', 'Kris', 'Крис', 'cruel'], ['parrying', 'Parrying Dagger', 'Дага', 'wary']]],
  pierce2: [2, 'metal', ['Warpick', 'Клевець'], [['estoc', 'Estoc', 'Есток', 'keen'], ['crowbeak', "Crow's Beak", 'Воронячий дзьоб', 'cruel'], ['spikehammer', 'Spike Hammer', 'Чекан', 'breaker']]],
  pole1: [1, 'metal', ['Spear', 'Спис'], [['javelin', 'Javelin', 'Сулиця', 'quick'], ['boarspear', 'Boar Spear', 'Рогатина', 'wary'], ['harpoon', 'Harpoon', 'Гарпун', 'sharp'], ['wingedspear', 'Winged Spear', 'Крилатий спис', 'keen']]],
  pole2: [2, 'metal', ['Halberd', 'Алебарда'], [['pike', 'Pike', 'Піка', 'first'], ['glaive', 'Glaive', 'Глефа', 'keen'], ['bardiche', 'Bardiche', 'Бердиш', 'heavy'], ['partisan', 'Partisan', 'Протазан', 'wary']]],
  knuckles: [1, 'metal', ['Knuckles', 'Кастети'], [['claws', 'Claws', 'Пазурі', 'keen'], ['cestus', 'Cestus', 'Цести', 'heavy'], ['katar', 'Katars', 'Катари', 'sharp']]],
  gauntlet: [1, 'metal', ['Spiked Gauntlets', 'Шипасті рукавиці'], [['hammerfists', 'Hammer Fists', 'Кулаки-молоти', 'heavy'], ['bearpaws', 'Bear Paws', 'Ведмежі лапи', 'cruel'], ['shieldfists', 'Shield Fists', 'Рукавиці-щитки', 'wary']]],
  chain: [2, 'metal', ['Chain Blade', 'Ланцюгове лезо'], [['bladewhip', 'Blade Whip', 'Клинковий батіг', 'quick'], ['chainsickle', 'Chain Sickle', 'Серп на ланцюгу', 'keen'], ['meteor', 'Meteor Hammer', 'Молот-метеор', 'heavy']]],
  scythe: [2, 'metal', ['Scythe', 'Коса'], [['warscythe', 'War Scythe', 'Бойова коса', 'heavy'], ['moonscythe', 'Moon Scythe', 'Місячна коса', 'arcane'], ['twinscythe', 'Twin Scythe', 'Подвійна коса', 'cruel']]],
  clockhand: [2, 'metal', ['Clock Hand', 'Годинникова стрілка'], [['secondhand', 'Second Hand', 'Секундна стрілка', 'quick'], ['pendulum', 'Pendulum', 'Маятник', 'heavy'], ['sundial', 'Sundial Blade', 'Лезо сонячного годинника', 'keen']]],
  gravespade: [2, 'metal', ['Grave Spade', 'Заступ'], [['gravepick', 'Grave Pick', 'Гробарська кирка', 'sharp'], ['tombmaul', 'Tomb Maul', 'Могильний молот', 'heavy'], ['cryptkey', 'Crypt Key', 'Ключ від склепу', 'keen']]],
  trident: [2, 'metal', ['Trident', 'Тризуб'], [['fishspear', 'Fish Spear', 'Остень', 'quick'], ['anchor', 'Anchor', 'Якір', 'heavy'], ['tidefork', 'Tide Fork', 'Хвильові вила', 'keen']]],
  twinblade: [2, 'metal', ['Twinblade', 'Двоклинок'], [['twinsabre', 'Twin Sabre', 'Подвійна шабля', 'quick'], ['twinaxe', 'Twin Axe', 'Подвійна сокира', 'heavy'], ['twincrescent', 'Twin Crescent', 'Подвійний півмісяць', 'keen']]],
  vowblade: [2, 'metal', ['Vowblade', 'Меч клятви'], [['oathhammer', 'Oath Hammer', 'Молот клятви', 'heavy'], ['crossblade', 'Cross Blade', 'Хрестовий меч', 'firm'], ['penitent', "Penitent's Blade", 'Меч каяття', 'hurt']]],
  bannerspear: [2, 'metal', ['Banner Spear', 'Спис зі стягом'], [['pennonlance', 'Pennon Lance', 'Спис із прапорцем', 'first'], ['horsetail', 'Horsetail Standard', 'Бунчук', 'quick'], ['warstandard', 'War Standard', 'Бойовий штандарт', 'pack']]],
  quill: [2, 'metal', ['Quill', 'Перо'], [['stylus', 'Stylus', 'Стилос', 'sharp'], ['brush', 'Great Brush', 'Великий пензель', 'arcane'], ['sealstaff', 'Seal Staff', 'Жезл-печатка', 'heavy']]],
  bow: [2, 'wood', ['Bow', 'Лук'], [['longbow', 'Longbow', 'Довгий лук', 'heavy'], ['recurve', 'Recurve Bow', 'Вигнутий лук', 'quick'], ['hornbow', 'Horn Bow', 'Роговий лук', 'keen'], ['composite', 'Composite Bow', 'Складений лук', 'sharp']]],
  crossbow: [2, 'wood', ['Crossbow', 'Арбалет'], [['lightcrossbow', 'Light Crossbow', 'Легкий арбалет', 'quick'], ['arbalest', 'Arbalest', 'Важкий арбалет', 'heavy'], ['repeater', 'Repeating Crossbow', 'Багатозарядний арбалет', 'double']]],
  qstaff: [2, 'wood', ['Quarterstaff', 'Бойова жердина'], [['longstaff', 'Long Staff', 'Довга жердина', 'wary'], ['shodstaff', 'Iron-Shod Staff', 'Окута жердина', 'heavy'], ['threestaff', 'Three-Part Staff', 'Триланковий ціп', 'double']]],
  staff: [2, 'wood', ['Staff', 'Посох'], [['crook', "Shepherd's Crook", 'Пастуша ґирлиґа', 'kind'], ['orbstaff', 'Orb Staff', 'Посох із кулею', 'deep'], ['gnarled', 'Gnarled Staff', 'Сукуватий посох', 'clear'], ['crescentstaff', 'Crescent Staff', 'Посох-півмісяць', 'arcane']]],
  wand: [1, 'wood', ['Wand', 'Жезл'], [['forkedwand', 'Forked Wand', 'Роздвоєний жезл', 'keen'], ['scepter', 'Scepter', 'Скіпетр', 'deep'], ['spiralwand', 'Spiral Wand', 'Витий жезл', 'arcane'], ['bellwand', 'Bell Wand', 'Жезл із дзвоником', 'kind']]],
  totem: [1, 'wood', ['Totem', 'Тотем'], [['wolftotem', 'Wolf Totem', 'Тотем вовка', 'pack'], ['beartotem', 'Bear Totem', 'Тотем ведмедя', 'hale'], ['raventotem', 'Raven Totem', 'Тотем крука', 'keen'], ['owltotem', 'Owl Totem', 'Тотем сови', 'arcane']]],
  lute: [2, 'wood', ['Lute', 'Лютня'], [['mandolin', 'Mandolin', 'Мандоліна', 'quick'], ['fiddle', 'Fiddle', 'Скрипка', 'keen'], ['harp', 'Harp', 'Арфа', 'kind'], ['bandura', 'Bandura', 'Бандура', 'pack']]],
  deck: [2, 'wood', ['Deck of Cards', 'Колода карт'], [['markeddeck', 'Marked Deck', 'Мічена колода', 'first'], ['bladefan', 'Fan of Blades', 'Віяло з лез', 'double'], ['tarot', 'Tarot Deck', 'Колода таро', 'keen']]],
  grimoire: [1, 'hide', ['Codex', 'Кодекс'], [['psalter', 'Psalter', 'Псалтир', 'kind'], ['herbal', 'Herbal', 'Травник', 'clear'], ['blackbook', 'Black Book', 'Чорна книга', 'arcane']]],
  shield: [1, 'metal', ['Shield', 'Щит'], [['buckler', 'Buckler', 'Баклер', 'small'], ['roundshield', 'Round Shield', 'Круглий щит', 'round'], ['kiteshield', 'Kite Shield', 'Каплеподібний щит', 'kite'], ['towershield', 'Tower Shield', 'Баштовий щит', 'tall']]],
  spiked: [1, 'metal', ['Spiked Shield', 'Шипастий щит'], [['hornedshield', 'Horned Shield', 'Рогатий щит', 'horns'], ['bladedshield', 'Bladed Shield', 'Щит із лезами', 'blades']]],
};
/** v0.38.1: the same for armor, as the breastplate has it: the plus only, PIECE says how much of it a smaller piece gets. What it costs is in CUT. "thick" gives armor and costs attack speed. */
export const ARMOR_THEMES = {
  thick: { speed: -0.02 }, quick: { speed: 0.02 },
  keen: { crit: 0.022 }, cruel: { crit_dmg: 0.065 }, sure: { acc: 0.035 }, double: { double: 0.025 }, first: { first_strike: 0.09 }, end: { 'lo:dmg': 0.07 }, breaker: { 'broke:dmg': 0.08 }, hurt: { 'hurt:dmg': 0.065 },
  wary: { dodge: 0.013 }, firm: { tenacity: 0.065 }, hale: { hp_pct: 0.018 }, thorns: { thorns: 0.02 }, block: { block: 0.03 }, lead: { 'first:taken': -0.06 }, far: { 'far:taken': -0.04 },
  arcane: { spen: 0.035 }, deep: { mana_pct: 0.06 }, clear: { mregen: 0.0035 }, kind: { heal_pow: 0.055 }, pack: { ally_dmg: 0.055 }, rich: { gold_pct: 0.08 },
};
export const PIECE = { chest: 1, legs: 0.6, head: 0.5, shoulders: 0.5, hands: 0.5, feet: 0.5 };
/** The part of its armor a shape gives up; "thick" gives a quarter more than that. Small pieces and thin cloth have little armor, so they give up a bigger part of it. */
export const CUT = {
  heavy: { chest: 0.2, legs: 0.25, head: 0.25, shoulders: 0.25, hands: 0.3, feet: 0.3 }, medium: { chest: 0.22, legs: 0.3, head: 0.3, shoulders: 0.3, hands: 0.35, feet: 0.35 },
  light: { chest: 0.25, legs: 0.35, head: 0.35, shoulders: 0.35, hands: 0.4, feet: 0.4 }, robe: { chest: 0.3, legs: 0.4, head: 0.4, shoulders: 0.4, hands: 0.45, feet: 0.45 },
};
/** family (category and place): [material its names begin with, [the plain shape], [[id, English, Ukrainian, theme], ...]]. */
export const ARMOR = {
  heavy_chest: ['plate', ['Breastplate', 'Кіраса'], [['lamellar', 'Lamellar', 'Ламелярний обладунок', 'lead'], ['fieldharness', 'Field Harness', 'Польовий обладунок', 'thick'], ['spikedcuirass', 'Spiked Cuirass', 'Шипаста кіраса', 'thorns'], ['wingedcuirass', 'Winged Cuirass', 'Крилата кіраса', 'first']]],
  heavy_head: ['plate', ['Helmet', 'Шолом'], [['bascinet', 'Bascinet', 'Бацинет', 'firm'], ['greathelm', 'Great Helm', 'Великий шолом', 'thick'], ['hornedhelm', 'Horned Helm', 'Рогатий шолом', 'hurt'], ['wingedhelm', 'Winged Helm', 'Крилатий шолом', 'quick']]],
  heavy_legs: ['plate', ['Greaves', 'Латні поножі'], [['cuisses', 'Cuisses', 'Набедреники', 'firm'], ['fauld', 'Fauld', 'Латна спідниця', 'quick'], ['fullgreaves', 'Full Greaves', 'Суцільні поножі', 'thick']]],
  heavy_hands: ['plate', ['Gauntlets', 'Латні рукавиці'], [['mittens', 'Mitten Gauntlets', 'Латні мітени', 'thick'], ['vambraces', 'Vambraces', 'Наручі', 'block'], ['clawgauntlets', 'Claw Gauntlets', 'Пазуристі рукавиці', 'cruel']]],
  heavy_feet: ['plate', ['Sabatons', 'Латні чоботи'], [['warboots', 'War Boots', 'Бойові чоботи', 'thick'], ['spurredboots', 'Spurred Boots', 'Чоботи зі шпорами', 'quick'], ['spikedboots', 'Spiked Boots', 'Шипасті чоботи', 'firm']]],
  heavy_shoulders: ['plate', ['Pauldrons', 'Латні наплічники'], [['greatpauldrons', 'Great Pauldrons', 'Великі наплічники', 'thick'], ['spikedpauldrons', 'Spiked Pauldrons', 'Шипасті наплічники', 'thorns'], ['lionpauldrons', 'Lion Pauldrons', 'Наплічники-леви', 'pack']]],
  medium_chest: ['scale', ['Hauberk', 'Луската кольчуга'], [['byrnie', 'Byrnie', 'Коротка кольчуга', 'quick'], ['brigandine', 'Brigandine', 'Бригантина', 'thick'], ['mirrorarmor', 'Mirror Armor', 'Зерцало', 'far'], ['furcoat', 'Fur-Lined Coat', 'Обладунок на хутрі', 'hale']]],
  medium_head: ['scale', ['Coif', 'Лускатий каптур'], [['kettlehat', 'Kettle Hat', 'Капелін', 'far'], ['shishak', 'Shishak', 'Шишак', 'firm'], ['wolfhead', 'Wolf Head', 'Вовча голова', 'end']]],
  medium_legs: ['scale', ['Chausses', 'Лускаті ногавиці'], [['warskirt', 'War Skirt', 'Бойова спідниця', 'quick'], ['splinted', 'Splinted Chausses', 'Ногавиці з шинами', 'thick'], ['kneecops', 'Kneecops', 'Наколінники', 'firm']]],
  medium_hands: ['scale', ['Scale Gauntlets', 'Лускаті рукавиці'], [['archerbracers', "Archer's Bracers", 'Наручі стрільця', 'sure'], ['splintgloves', 'Splinted Gloves', 'Рукавиці з шинами', 'thick'], ['wolfpaws', 'Wolf Paws', 'Вовчі лапи', 'keen']]],
  medium_feet: ['scale', ['Scale Boots', 'Лускаті чоботи'], [['ridingboots', 'Riding Boots', 'Чоботи вершника', 'quick'], ['splintboots', 'Splinted Boots', 'Чоботи з шинами', 'thick'], ['furboots', 'Fur Boots', 'Хутряні чоботи', 'hale']]],
  medium_shoulders: ['scale', ['Shoulderguards', 'Лускаті наплічники'], [['singlepauldron', 'Single Pauldron', 'Наплічник на одне плече', 'keen'], ['pelerine', 'Pelerine', 'Пелерина', 'far'], ['furcollar', 'Fur Collar', 'Хутряний комір', 'hale']]],
  light_chest: ['hide', ['Jerkin', 'Куртка'], [['vest', 'Vest', 'Жилет', 'quick'], ['gambeson', 'Gambeson', 'Стьобанка', 'thick'], ['longcoat', 'Longcoat', 'Довге пальто', 'wary'], ['knifeharness', 'Knife Harness', 'Портупея з ножами', 'double']]],
  light_head: ['hide', ['Cap', 'Шапка'], [['bandana', 'Bandana', 'Бандана', 'quick'], ['cowl', 'Cowl', 'Відлога', 'first'], ['tricorn', 'Tricorn', 'Трикутний капелюх', 'rich'], ['furhat', 'Fur Hat', 'Хутряна шапка', 'hale']]],
  light_legs: ['hide', ['Breeches', 'Бриджі'], [['sharovary', 'Sharovary', 'Шаровари', 'quick'], ['chaps', 'Chaps', 'Чапси', 'thick'], ['strapped', 'Strapped Trousers', 'Штани з ременями', 'wary']]],
  light_hands: ['hide', ['Gloves', 'Рукавиці'], [['fingerless', 'Fingerless Gloves', 'Рукавички без пальців', 'quick'], ['longgloves', 'Long Gloves', 'Довгі рукавиці', 'thick'], ['catclaws', 'Cat Claws', 'Котячі кігті', 'keen']]],
  light_feet: ['hide', ['Boots', 'Чоботи'], [['sandals', 'Sandals', 'Сандалі', 'quick'], ['thighboots', 'Thigh Boots', 'Ботфорти', 'thick'], ['softshoes', 'Soft Shoes', "М'які черевики", 'wary']]],
  light_shoulders: ['hide', ['Spaulders', 'Наплічники'], [['cape', 'Cape', 'Плащ', 'wary'], ['studdedspaulders', 'Studded Spaulders', 'Наплічники із заклепками', 'thick'], ['feathermantle', 'Feather Mantle', "Пір'яна накидка", 'keen']]],
  robe_chest: ['cloth', ['Robe', 'Мантія'], [['kaftan', 'Kaftan', 'Каптан', 'quick'], ['battlerobe', 'Battle Robe', 'Бойова мантія', 'thick'], ['vestment', 'Vestment', 'Риза', 'kind'], ['runerobe', 'Rune Robe', 'Рунна мантія', 'deep'], ['starrobe', "Stargazer's Robe", 'Мантія зоречота', 'arcane']]],
  robe_head: ['cloth', ['Hood', 'Каптур'], [['wizardhat', 'Wizard Hat', 'Капелюх чарівника', 'arcane'], ['turban', 'Turban', 'Тюрбан', 'clear'], ['mitre', 'Mitre', 'Митра', 'kind'], ['hornedhood', 'Horned Hood', 'Рогатий каптур', 'keen']]],
  robe_legs: ['cloth', ['Leggings', 'Штани'], [['longskirt', 'Long Skirt', 'Довга спідниця', 'clear'], ['widetrousers', 'Wide Trousers', 'Широкі штани', 'quick'], ['quilted', 'Quilted Leggings', 'Стьобані штани', 'thick']]],
  robe_hands: ['cloth', ['Wraps', 'Обмотки'], [['widesleeves', 'Wide Sleeves', 'Широкі рукави', 'deep'], ['prayercords', 'Prayer Cords', 'Молитовні стрічки', 'kind'], ['runegloves', 'Rune Gloves', 'Рунні рукавички', 'arcane']]],
  robe_feet: ['cloth', ['Slippers', 'Черевички'], [['footwraps', 'Foot Wraps', 'Онучі', 'quick'], ['feltboots', 'Felt Boots', 'Валянки', 'thick'], ['pointedshoes', 'Pointed Shoes', 'Гостроносі черевички', 'clear']]],
  robe_shoulders: ['cloth', ['Mantle', 'Накидка'], [['shawl', 'Shawl', 'Шаль', 'kind'], ['highcollar', 'High Collar', 'Високий комір', 'arcane'], ['starcloak', 'Star Cloak', 'Зоряний плащ', 'deep']]],
};
/** v0.38.3: the same for jewelry. A piece gives up a part of its attributes and armor (JEWEL_K is what is left) for something else. */
export const JEWEL_K = 0.8;
export const JEWEL_THEMES = {
  quick: { speed: 0.016 }, keen: { crit: 0.015 }, cruel: { crit_dmg: 0.035 }, sure: { acc: 0.02 }, first: { first_strike: 0.05 }, end: { 'lo:dmg': 0.04 }, breaker: { 'broke:dmg': 0.045 }, hurt: { 'hurt:dmg': 0.035 },
  wary: { dodge: 0.016 }, firm: { tenacity: 0.04 }, hale: { hp_pct: 0.018 }, thorns: { thorns: 0.012 }, block: { block: 0.015 }, lead: { 'first:taken': -0.035 }, far: { 'far:taken': -0.022 },
  arcane: { spen: 0.02 }, deep: { mana_pct: 0.035 }, clear: { mregen: 0.002 }, kind: { heal_pow: 0.03 }, pack: { ally_dmg: 0.03 }, rich: { gold_pct: 0.05 },
};
/** What a family gives up is not the same: a fifth of a defensive ring or of an idol is more than a fifth of a Band of Might, so its lines are stronger too (measured with char_stats_calc). */
export const JEWEL_WEIGHT = { might: 1, swift: 1.75, sage: 1.4, fang: 1, ward: 1.6, focus: 1.15, idol: 1.4, lens: 1.5 };
/** family (the pattern: craft_might_1 to _18): [material its names begin with, [the plain shape], [[id, English, Ukrainian, theme], ...]]. */
export const JEWELRY = {
  might: ['gem', ['Band of Might', 'Каблучка сили'], [['signet', 'Signet', 'Печатка', 'firm'], ['bearring', 'Bear Ring', 'Каблучка-ведмідь', 'hale'], ['spikedring', 'Spiked Ring', 'Шипаста каблучка', 'cruel'], ['twistedring', 'Twisted Ring', 'Кручена каблучка', 'breaker']]],
  swift: ['gem', ['Band of Swiftness', 'Каблучка спритності'], [['featherring', 'Feather Ring', 'Каблучка-перо', 'quick'], ['serpentring', 'Serpent Ring', 'Каблучка-змія', 'wary'], ['archerring', "Archer's Ring", 'Каблучка лучника', 'sure'], ['catseye', "Cat's-Eye Ring", 'Каблучка «Котяче око»', 'keen']]],
  sage: ['gem', ['Band of Insight', 'Каблучка проникливості'], [['runering', 'Rune Ring', 'Рунна каблучка', 'clear'], ['starring', 'Star Ring', 'Зоряна каблучка', 'deep'], ['eyering', 'All-Seeing Ring', 'Всевидюча каблучка', 'arcane'], ['haloring', 'Halo Ring', 'Каблучка-німб', 'kind']]],
  fang: ['gem', ['Fang Pendant', 'Кулон-ікло'], [['clawnecklace', 'Claw Necklace', 'Намисто з пазурів', 'keen'], ['torc', 'War Torc', 'Бойова гривна', 'first'], ['skullpendant', 'Skull Pendant', 'Кулон-череп', 'end'], ['tuskcollar', 'Tusk Collar', 'Нашийник з іклами', 'hurt']]],
  ward: ['gem', ['Ward Amulet', 'Захисний амулет'], [['locket', 'Locket', 'Медальйон', 'hale'], ['beadnecklace', 'Bead Necklace', 'Разок намиста', 'firm'], ['gorget', 'Gorget', 'Горжет', 'lead'], ['shieldamulet', 'Shield Amulet', 'Амулет-щиток', 'block']]],
  focus: ['gem', ['Focus Pendant', 'Кулон зосередження'], [['moonpendant', 'Moon Pendant', 'Кулон-місяць', 'deep'], ['prayerbeads', 'Prayer Beads', 'Чотки', 'kind'], ['teardrop', 'Teardrop Pendant', 'Кулон-крапля', 'arcane'], ['keypendant', 'Key Pendant', 'Кулон-ключ', 'keen']]],
  idol: ['carved', ['Carved Idol', 'Різьблений ідол'], [['motanka', 'Motanka Doll', 'Лялька-мотанка', 'hale'], ['turtleidol', 'Turtle Idol', 'Ідол-черепаха', 'lead'], ['warhorn', 'War Horn', 'Бойовий ріг', 'pack'], ['hedgehog', 'Hedgehog Idol', 'Ідол-їжак', 'thorns'], ['housespirit', 'Hearth Spirit', 'Домовик', 'rich']]],
  lens: ['gem', ['Ground Lens', 'Шліфована лінза'], [['compass', 'Compass', 'Компас', 'sure'], ['hourglass', 'Hourglass', 'Пісковий годинник', 'quick'], ['musicbox', 'Music Box', 'Музична скринька', 'kind'], ['crystalball', 'Crystal Ball', 'Кришталева куля', 'arcane'], ['lantern', 'Lantern', 'Ліхтар', 'clear']]],
};
/** v0.38.5: tools. A tool has no body to give up, so a shape has a line that helps and one that hurts. Gathering tools and crafting tools read them a little differently (tool_work). */
export const TOOL_THEMES = {
  g: { quick: { w_speed: 0.1, w_yield: -0.06 }, rich: { w_yield: 0.09, w_speed: -0.07 }, fine: { w_finesse: 0.06, w_speed: -0.06 }, careful: { w_steady: 0.14, w_speed: -0.04 } },
  c: { quick: { w_speed: 0.14, w_finesse: -0.03 }, thrift: { w_thrift: 0.05, w_speed: -0.08 }, fine: { w_finesse: 0.05, w_speed: -0.08 }, careful: { w_steady: 0.1, w_speed: -0.06 } },
};
/** kind of tool: [g gathering or c crafting, [the plain shape], [[id, English, Ukrainian, theme], ...]]. Named after its metal, a fishing rod after its wood. */
export const TOOLS = {
  tool_pick: ['g', 'tool', ['Pickaxe', 'Кайло'], [['lightpick', 'Light Pick', 'Легке кайло', 'quick'], ['mattock', 'Mattock', 'Мотика', 'rich'], ['prospector', "Prospector's Hammer", 'Геологічний молоток', 'fine']]],
  tool_axe: ['g', 'tool', ['Woodaxe', 'Сокира лісоруба'], [['hatchet', 'Hatchet', 'Топірець', 'quick'], ['splittingaxe', 'Splitting Axe', 'Колун', 'rich'], ['billhook', 'Billhook', 'Сікач', 'careful']]],
  tool_sickle: ['g', 'tool', ['Sickle', 'Серп'], [['grasshook', 'Grass Hook', 'Мала коса', 'quick'], ['pruners', 'Pruning Shears', 'Секатор', 'careful'], ['herbknife', 'Herb Knife', 'Ніж травника', 'fine']]],
  tool_skinknife: ['g', 'tool', ['Skinning Knife', 'Ніж для свіжування'], [['guthook', 'Gut Hook', 'Білувальний гак', 'quick'], ['flenser', 'Flensing Knife', 'Білувальний ніж', 'rich'], ['ulu', 'Ulu', 'Улу', 'fine']]],
  tool_fishrod: ['g', 'carved', ['Fishing Rod', 'Вудка'], [['whiprod', 'Whip Rod', 'Махова вудка', 'quick'], ['handnet', 'Hand Net', 'Підсака', 'rich'], ['flyrod', 'Fly Rod', 'Нахлистова вудка', 'fine']]],
  tool_hammer: ['c', 'tool', ['Smithing Hammer', 'Ковальський молот'], [['handhammer', 'Hand Hammer', 'Ручник', 'quick'], ['tongs', "Smith's Tongs", 'Ковальські кліщі', 'careful'], ['planisher', 'Planishing Hammer', 'Рихтувальний молоток', 'fine']]],
  tool_saw: ['c', 'tool', ["Carpenter's Saw", 'Теслярська пилка'], [['twomansaw', 'Two-Man Saw', 'Дворучна пилка', 'quick'], ['handplane', 'Hand Plane', 'Рубанок', 'thrift'], ['fretsaw', 'Fretsaw', 'Лобзик', 'fine']]],
  tool_needle: ['c', 'tool', ["Tailor's Needle", 'Кравецька голка'], [['shears', "Tailor's Shears", 'Кравецькі ножиці', 'quick'], ['thimble', 'Thimble', 'Наперсток', 'careful'], ['spindle', 'Spindle', 'Веретено', 'thrift']]],
  tool_knife: ['c', 'tool', ["Tanner's Knife", 'Чинбарський ніж'], [['hidescraper', 'Hide Scraper', 'Скобель', 'quick'], ['roundknife', 'Round Knife', 'Півкруглий ніж', 'thrift'], ['awl', 'Awl', 'Шило', 'fine']]],
  tool_chisel: ['c', 'tool', ['Gem Chisel', 'Різець ювеліра'], [['grindwheel', 'Grinding Wheel', 'Шліфувальне коло', 'quick'], ['tweezers', 'Tweezers', 'Пінцет', 'careful'], ['loupe', 'Loupe', 'Лупа', 'fine']]],
  tool_mortar: ['c', 'tool', ['Mortar and Pestle', 'Ступка з товкачиком'], [['handmill', 'Hand Mill', 'Ручні жорна', 'quick'], ['scales', 'Scales', 'Терези', 'thrift'], ['alembic', 'Alembic', 'Перегінний куб', 'fine']]],
  tool_cookpot: ['c', 'tool', ["Chef's Pot", 'Казан кухаря'], [['skillet', 'Skillet', 'Пательня', 'quick'], ['chefknife', "Chef's Knife", 'Кухарський ніж', 'thrift'], ['tastespoon', 'Tasting Spoon', 'Куштувальна ложка', 'fine']]],
  tool_rod: ['c', 'tool', ["Enchanter's Rod", 'Жезл зачарувальника'], [['runeburin', 'Rune Burin', 'Рунний різець', 'quick'], ['tuningfork', 'Tuning Fork', 'Камертон', 'careful'], ['dowsing', 'Dowsing Fork', 'Лоза шукача', 'fine']]],
};
/** v0.38.5: belts and backpacks: [id, English, Ukrainian, k, k2, lines]. k: what is left of the uses of a fight or of the bag slots, k2: of what a belt carries of each remedy or of the space for resources. */
export const BAGS = {
  belt: ['hide', ['Belt', 'Пояс'], [['flaskbelt', 'Flask Belt', 'Пояс із флягами', 1.3, 0.65], ['sash', 'Sash', 'Крайка', 0.8, 0.8, { dodge: 0.012 }], ['moneybelt', 'Money Belt', 'Черес', 0.8, 0.8, { gold_pct: 0.06 }],
    ['knifebelt', 'Knife Belt', 'Пояс із ножами', 0.8, 0.8, { first_strike: 0.06 }], ['toolbelt', 'Tool Belt', 'Пояс майстра', 0.8, 0.8, { wa_speed: 0.06 }]]],
  pack: ['hide', ['Backpack', 'Наплічник'], [['doublebag', 'Double Bag', 'Бесаги', 1.2, 0.7], ['packbasket', 'Pack Basket', 'Кошіль', 0.7, 1.35], ['scoutpack', "Scout's Pack", 'Наплічник розвідника', 0.8, 0.8, { dodge: 0.012 }],
    ['healerbag', "Healer's Bag", 'Торба знахаря', 0.8, 0.8, { heal_pow: 0.03 }], ['peddlerbox', "Peddler's Box", 'Короб коробейника', 0.8, 0.8, { gold_pct: 0.06 }]]],
};
/** v0.38.5: camp gear: k is what is left of what a piece of its kind does (healing, shelter, cooking, keeping beasts away); c_* works at the whole camp. */
export const CAMP = {
  camp_bedroll: ['hide', ['Bedroll', 'Спальник'], [['hammock', 'Hammock', 'Гамак', 0.8, { c_dark: 0.12 }], ['sheepskins', 'Sheepskins', 'Овчини', 1.25, { c_dark: -0.08 }]]],
  camp_tent: ['hide', ['Tent', 'Намет'], [['yurt', 'Yurt', 'Юрта', 0.8, { c_rest: 0.1 }], ['leanto', 'Lean-To', 'Курінь', 0.75, { c_ward: 0.3 }]]],
  camp_spit: ['tool', ['Roasting Spit', 'Рожен'], [['grill', 'Grill', 'Решітка для смаження', 0.8, { c_fire: 0.15 }], ['smoker', 'Smoker', 'Коптильня', 0.8, { c_ward: 0.2 }]]],
  camp_cauldron: ['tool', ['Camp Cauldron', 'Табірний казан'], [['samovar', 'Samovar', 'Самовар', 0.8, { c_rest: 0.08 }], ['tripod', 'Tripod Kettle', 'Казанок на тринозі', 1.2, { c_fire: -0.12 }]]],
  camp_oven: ['tool', ['Camp Oven', 'Табірна піч'], [['breadoven', 'Bread Oven', 'Хлібна піч', 1.2, { c_fire: -0.12 }], ['brazier', 'Brazier', 'Жаровня', 0.8, { c_dark: 0.1 }]]],
  camp_wards: ['carved', ['Ward Stakes', 'Обережні кілки'], [['scarecrow', 'Scarecrow', 'Опудало', 1.2, { c_rest: -0.06 }], ['bellline', 'Bell Line', 'Мотузка з дзвіночками', 0.8, { c_rest: 0.08 }]]],
};
/** v0.38.5: arrows: what the other heads take from the arrow's attack (k), they give in one moment of a fight. */
export const ARROW_K = 0.85;
export const ARROWS = {
  arrows: ['arrow', ['Arrows', 'Стріли'], [['flightarrows', 'Flight Arrows', 'Польотні стріли', { 'far:dmg': 0.04 }], ['whistlers', 'Whistling Arrows', 'Свистячі стріли', { 'early:dmg': 0.07 }], ['blunts', 'Blunt Arrows', 'Тупі стріли', { 'broke:dmg': 0.08 }],
    ['forkheads', 'Forked Arrows', 'Вилчасті стріли', { 'lo:dmg': 0.07 }], ['hookheads', 'Hooked Arrows', 'Гачкуваті стріли', { 'dot:dmg': 0.05 }]]],
};
/** Which skill the first, second, ... shape of a family asks for. */
export const NEED = [5, 15, 25, 40, 55];

// The word a name begins with, by material and tier, and the same in Ukrainian as an ending that never bends ("Шабля з бронзи").
const NEW = { 8: 11, 10: 12, 12: 13, 14: 14, 15: 15, 16: 16, 17: 17, 18: 18 };
const fill = (old, make) => Array.from({ length: 18 }, (_, i) => old[i + 1] ?? make(TIERS.find((t) => t.no === NEW[i + 1])));
export const WORDS = {
  metal: fill({ 1: ['Bronze', 'з бронзи'], 2: ['Iron', 'із заліза'], 3: ['Steel', 'зі сталі'], 4: ['Fenforged', 'з болотного заліза'], 5: ['Ashsteel', 'з попелястої сталі'], 6: ['Stormsteel', 'із грозової сталі'], 7: ['Thornsteel', 'з тернової сталі'],
    9: ['Duskiron', 'із сутінкового заліза'], 11: ['Skyforged', 'з небесної сталі'], 13: ['Heartstone', 'із серцекаменю'] }, (t) => [t.metal, t.uk.ofMetal]),
  wood: fill({ 1: ['Willow', 'з верби'], 2: ['Yew', 'з тиса'], 3: ['Ironwood', 'із залізного дерева'], 4: ['Bogoak', 'з мореного дуба'], 5: ['Emberwood', 'із жародерева'], 6: ['Stormwood', 'із грозового дерева'], 7: ['Thornwood', 'з тернового дерева'],
    9: ['Ghostbark', 'з примарної кори'], 11: ['Skyroot', 'з небесного кореня'], 13: ['Heartwood', 'із серцевини'] }, (t) => [t.wood, t.uk.ofWood]),
  hide: fill({ 1: ['Rawhide', 'із сириці'], 2: ['Tanned', 'з дубленої шкіри'], 3: ["Ranger's", 'слідопита'], 4: ['Fenskin', 'з болотяної шкіри'], 5: ['Shadowhide', 'з тіньової шкіри'], 6: ['Stormleather', 'із грозової шкіри'], 7: ['Thornleather', 'з тернової шкіри'],
    9: ['Wyrmleather', 'зі шкіри змія'], 11: ['Titanleather', 'зі шкіри титана'], 13: ['Heartleather', 'зі шкіри звіра-серця'] }, (t) => [t.beast, `зі шкіри ${t.uk.beastG}`]),
  // v0.38.1: armor. The words are those of the plain pieces (Iron Breastplate, Studded Hauberk, Homespun Robe); leather armor shares the words of "hide".
  plate: fill({ 1: ['Iron', 'із заліза'], 2: ['Steel', 'зі сталі'], 3: ['Bastion', 'вартового'], 4: ["Knight's", 'лицаря'], 5: ['Ashplate', 'з попелястої сталі'], 6: ['Stormplate', 'із грозової сталі'], 7: ['Throneplate', 'тронної варти'],
    9: ['Duskplate', 'із сутінкового заліза'], 11: ['Skyplate', 'з небесної сталі'], 13: ['Heartplate', 'із серцекаменю'] }, (t) => [t.plate, t.uk.ofMetal]),
  scale: fill({ 1: ['Studded', 'із заклепками'], 2: ['Ringmail', 'з кілець'], 3: ['Scale', 'зі сталевої луски'], 4: ["Brigand's", 'розбійника'], 5: ['Ashscale', 'з попелястої луски'], 6: ['Wyrmscale', 'з луски змія'], 7: ['Thornscale', 'з тернової луски'],
    9: ['Duskscale', 'із сутінкового заліза'], 11: ['Skyscale', 'з небесної сталі'], 13: ['Heartscale', 'із серцекаменю'] }, (t) => [t.scale, t.uk.ofMetal]),
  cloth: fill({ 1: ['Homespun', 'з домотканого полотна'], 2: ['Linen', 'з льону'], 3: ['Woolwoven', 'з вовни'], 4: ['Silkthread', 'із шовку'], 5: ['Moonweave', 'з місячного полотна'], 6: ['Starlit', 'із зоряного полотна'], 7: ['Thronewoven', 'із тронної тканини'],
    9: ['Duskwoven', 'із сутінкової тканини'], 11: ['Skywoven', 'з небесної тканини'], 13: ['Heartwoven', 'із серцевої тканини'] }, (t) => [t.robe, t.uk.robe]),
  // v0.38.3: jewelry. Idols are carved from planks, everything else is named after its stone.
  gem: fill({ 1: ['Quartz', 'з кварцом'], 2: ['Amber', 'з бурштином'], 3: ['Jade', 'з нефритом'], 4: ['Garnet', 'з гранатом'], 5: ['Sapphire', 'із сапфіром'], 6: ['Moonstone', 'з місячним каменем'], 7: ['Briar Diamond', 'з терновим діамантом'],
    9: ['Abyssal Opal', 'з безоднім опалом'], 11: ['Stormheart Ruby', 'з рубіном грозового серця'], 13: ['Heartstone', 'із серцекаменем'] }, (t) => [t.gem, t.uk.withGem]),
  carved: fill({ 1: ['Birch', 'з берези'], 2: ['Oak', 'з дуба'], 3: ['Ash', 'з ясена'], 4: ['Yew', 'з тиса'], 5: ['Ironwood', 'із залізного дерева'], 6: ['Emberpine', 'з жарососни'], 7: ['Elderthorn', 'зі старотерну'],
    9: ['Ghostbark', 'з примарної кори'], 11: ['Skyroot', 'з небесного кореня'], 13: ['Heartwood', 'із серцевини'] }, (t) => [t.wood, t.uk.ofWood]),
  // v0.38.5: tools and the metal gear of a camp are named after their metal; arrows after what their heads are made of (one word for every pattern, arrow_no()).
  tool: fill({ 1: ['Copper', 'з міді'], 2: ['Iron', 'із заліза'], 3: ['Silver', 'зі срібла'], 4: ['Blackiron', 'із чорного заліза'], 5: ['Starsilver', 'із зоресрібла'], 6: ['Emberite', 'з жариту'], 7: ['Thornheart', 'з терносерця'],
    9: ['Duskiron', 'із сутінкового заліза'], 11: ['Skyforge', 'з небесної сталі'], 13: ['Heartstone', 'із серцекаменю'] }, (t) => [t.metal, t.uk.ofMetal]),
  arrow: [['Rough', 'грубої роботи'], ['Iron', 'із заліза'], ['Pitch', 'зі смолою'], ['Steel', 'зі сталі'], ['Rime', 'з інеєм'], ['Hardened', 'з гартованої сталі'], ['Stormcrag', 'з грозової скелі'], ['Thornheart', 'з терносерця']],
};
WORDS.arrow.push(...[8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18].map((t) => WORDS.tool[t - 1]));

/** Every shape as a row: id, family, name, Ukrainian, material of the name, number in the family, skill, k, speed, mods. */
export function rows() {
  const out = [];
  for (const [family, [hands, mat, , list]] of Object.entries(WEAPONS)) {
    list.forEach(([id, name, uk, theme], i) => {
      const t = THEMES[theme], x = hands === 2 ? TWO : 1, r4 = (v) => Math.round(v * x * 10000) / 10000;
      if (!t) throw new Error(`${id}: no theme ${theme}`);
      out.push({ id, family, name, uk, mat, no: i + 1, need: NEED[i], k: t.k, speed: Math.round((t.speed ?? 0) * x * 200) / 200, mods: Object.fromEntries(Object.entries(t.mods ?? {}).map(([k, v]) => [k, r4(v)])) });
    });
  }
  for (const [family, [mat, , list]] of Object.entries(ARMOR)) {
    const [type, slot] = family.split('_'), w = PIECE[slot], cut = CUT[type][slot];
    list.forEach(([id, name, uk, theme], i) => {
      const { speed = 0, ...mods } = ARMOR_THEMES[theme] ?? {};
      if (!ARMOR_THEMES[theme]) throw new Error(`${id}: no theme ${theme}`);
      out.push({ id, family, name, uk, mat, no: i + 1, need: NEED[i], k: theme === 'thick' ? 1 + Math.round(cut * 1.25 * 20) / 20 : Math.round((1 - cut) * 100) / 100, speed: Math.round(speed * w * 200) / 200, mods: Object.fromEntries(Object.entries(mods).map(([k, v]) => [k, Math.round(v * w * 10000) / 10000])) });
    });
  }
  for (const [family, [mat, , list]] of Object.entries(JEWELRY)) {
    list.forEach(([id, name, uk, theme], i) => {
      if (!JEWEL_THEMES[theme]) throw new Error(`${id}: no theme ${theme}`);
      const { speed = 0, ...mods } = JEWEL_THEMES[theme], w = JEWEL_WEIGHT[family];
      /** Numbers people can read: half percents, tenths for the small ones. */
      const round = (v) => { const step = Math.abs(v) < 0.005 ? 2000 : Math.abs(v) < 0.02 ? 1000 : 200; return Math.round(v * w * step) / step; };
      out.push({ id, family, name, uk, mat, no: i + 1, need: NEED[i], k: JEWEL_K, speed: Math.round(speed * w * 200) / 200, mods: Object.fromEntries(Object.entries(mods).map(([k, v]) => [k, round(v)])) });
    });
  }
  const add = (family, mat, list, make) => list.forEach(([id, name, uk, ...x], i) => out.push({ id, family, name, uk, mat, no: i + 1, need: NEED[i], k: 1, speed: 0, mods: {}, ...make(...x) }));
  for (const [family, [side, mat, , list]] of Object.entries(TOOLS)) add(family, mat, list, (theme) => { if (!TOOL_THEMES[side][theme]) throw new Error(`${family}: no theme ${theme}`); return { mods: TOOL_THEMES[side][theme] }; });
  for (const [family, [mat, , list]] of Object.entries(BAGS)) add(family, mat, list, (k, k2, mods = {}) => ({ k, k2, mods }));
  for (const [family, [mat, , list]] of Object.entries(CAMP)) add(family, mat, list, (k, mods) => ({ k, mods }));
  for (const [family, [mat, , list]] of Object.entries(ARROWS)) add(family, mat, list, (mods) => ({ k: ARROW_K, mods }));
  const ids = new Set();
  for (const r of out) { if (ids.has(r.id)) throw new Error(`twice: ${r.id}`); ids.add(r.id); }
  return out;
}
