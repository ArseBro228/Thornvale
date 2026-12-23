// v0.38.0: the shapes of gear. A pattern (Iron Sword) can be made in several shapes (Iron Sabre, Iron Falchion): another name, another look, a plus and a minus.
// gen.mjs turns this into the rows of the table shapes and into src/lib/shapesdata.ts. The drawings are in src/lib/forgeart.ts.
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
};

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
  const ids = new Set();
  for (const r of out) { if (ids.has(r.id)) throw new Error(`twice: ${r.id}`); ids.add(r.id); }
  return out;
}
