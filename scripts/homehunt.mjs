#!/usr/bin/env node
// v0.34.2: writes supabase/migrations/0250_home_hunting.sql: a hunting place for levels 6 to 10 in the land of every
// capital, with its monsters, their own loot, and the Ukrainian for all of it.
//
//   node scripts/homehunt.mjs
import { writeFileSync } from 'node:fs';

// [English, Ukrainian] everywhere a player reads it.
const PLACES = [
  { side: 'sunreach', city: 'aurelis', id: 'hh_aurelis', name: ["The Herdsmen's Wells", 'Колодязі пастухів'],
    desc: ['Stone wells in sight of the walls of Aurelis. The herds come for the water, and so does everything that eats herds.', "Кам'яні колодязі, з яких видно мури Авреліса. Стада приходять по воду, а за ними й усе, що їсть стада."],
    mobs: [
      ['well_jackal', 'Well Jackal', 'Шакал-водопій', 'physical', { fire: 0.15, frost: -0.2 }, 'canine', 'It waits until you kneel down to drink.', 'Він чекає, поки ти станеш на коліна, щоб напитися.', ['Well Jackal Hood', 'Каптур із шакала-водопоя', 'head', 'light', { agi: 2, vit: 1 }]],
      ['well_scorpion', 'Well Scorpion', 'Колодязний скорпіон', 'poison', { fire: 0.2, frost: -0.2 }, null, 'It came for the shade under the bucket and stayed for the herdsmen.', 'Прийшов по тінь під відром, а лишився заради пастухів.', ['Well Scorpion Sting', 'Жало колодязного скорпіона', 'weapon', 'pierce1', { dex: 2, agi: 1 }]],
      ['water_thief', 'Water Thief', 'Водокрад', 'physical', { physical: 0.1, lightning: -0.2 }, 'outlaw', 'He sells the water of the wells back to those who dug them.', 'Продає воду з колодязів тим, хто їх викопав.', ["Water Thief's Boots", 'Чоботи водокрада', 'feet', 'light', { agi: 2, dex: 1 }]],
      ['old_bucket_mummy', 'Dried Mummy', 'Висохла мумія', 'shadow', { shadow: 0.25, fire: -0.25 }, null, 'The oldest well was a grave first.', 'Найстаріший колодязь спершу був могилою.', ['Dried Mummy Wraps', 'Бинти висохлої мумії', 'hands', 'robe', { intellect: 2, spirit: 1 }]] ],
    keep: [["Herdsman's Shade Robe", 'Затінкова мантія пастухів', 'chest', 'robe', { intellect: 2, spirit: 2 }], ["Herdsmen's Waterskin", 'Бурдюк пастухів', 'artifact', '', { vit: 2, agi: 2 }]] },
  { side: 'valdremar', city: 'crownwatch', id: 'hh_crownwatch', name: ["The King's Orchard", 'Королівський сад'],
    desc: ['Rows of old apple trees under the walls of Crownwatch. Nobody has picked them since the thorns came over the fence.', 'Ряди старих яблунь під мурами Коронної Варти. Ніхто не збирав яблук, відколи терня перелізло через паркан.'],
    mobs: [
      ['orchard_boar', 'Orchard Boar', 'Садовий кабан', 'physical', { physical: 0.15, lightning: -0.2 }, null, 'Fat on royal apples, and it does not share.', 'Розжирів на королівських яблуках і ділитися не збирається.', ['Orchard Boar Vest', 'Жилет із садового кабана', 'chest', 'medium', { str: 1, vit: 2 }]],
      ['windfall_crow', 'Windfall Crow', 'Ворона-паданка', 'physical', { lightning: -0.2, shadow: 0.15 }, 'flock', 'It has learned that heads are softer than apples.', "Вона затямила, що голови м'якші за яблука.", ['Windfall Crow Charm', 'Оберіг ворони-паданки', 'necklace', '', { spirit: 2, agi: 1 }]],
      ['orchard_brigand', 'Orchard Brigand', 'Садовий розбійник', 'physical', { physical: 0.1, poison: -0.2 }, 'outlaw', 'He hides in the high branches and drops on the pickers.', 'Ховається у верховітті й стрибає на збирачів.', ["Orchard Brigand's Cudgel", 'Кийок садового розбійника', 'weapon', 'blunt1', { str: 2, vit: 1 }]],
      ['grafted_treant', 'Grafted Treant', 'Щеплений древень', 'physical', { physical: 0.2, fire: -0.3 }, null, "The royal gardener's last experiment. It ate the gardener.", 'Останній дослід королівського садівника. Садівника воно зʼїло.', ['Grafted Treant Bark Shield', 'Щит із кори щепленого древня', 'shield', '', { vit: 2, resolve: 1 }]] ],
    keep: [["Apple Picker's Gloves", 'Рукавиці збирача', 'hands', 'light', { agi: 2, dex: 1 }], ['Golden Apple of Crownwatch', 'Золоте яблуко', 'artifact', '', { vit: 2, spirit: 2 }]] },
  { side: 'kaldmark', city: 'skarnhold', id: 'hh_skarnhold', name: ['The Winter Folds', 'Зимові кошари'],
    desc: ['Stone sheepfolds in the snow above Skarnhold. The sheep are gone. What took them is not.', "Кам'яні кошари в снігу над Скарнгольдом. Овець уже немає. Те, що їх забрало, лишилося."],
    mobs: [
      ['fold_wolf', 'Lean Fold Wolf', 'Худий кошарний вовк', 'physical', { frost: 0.2, fire: -0.2 }, 'canine', 'The sheep ran out in autumn. It has been a long winter.', 'Вівці скінчилися восени. Зима видалася довга.', ['Lean Wolf Mantle', 'Накидка з худого вовка', 'shoulders', 'medium', { str: 1, dex: 1, vit: 1 }]],
      ['frozen_shepherd', 'Frozen Dead Shepherd', 'Мертвий замерзлий пастух', 'frost', { frost: 0.3, fire: -0.25 }, 'undead', 'He still counts the sheep, and he is one short: you.', 'Він досі лічить овець, і однієї бракує: тебе.', ["Frozen Shepherd's Crook", 'Ґирлиґа замерзлого пастуха', 'weapon', 'staff', { intellect: 2, spirit: 1 }]],
      ['snow_lynx', 'Snow Lynx', 'Снігова рись', 'physical', { frost: 0.2, fire: -0.2 }, null, 'You hear the snow fall from the wall. That was the lynx.', 'Чуєш, як із муру осипався сніг? То була рись.', ['Snow Lynx Boots', 'Чоботи зі снігової рисі', 'feet', 'light', { agi: 2, dex: 1 }]],
      ['fold_troll', 'Fold Troll', 'Кошарний троль', 'physical', { physical: 0.15, fire: -0.3 }, null, 'It sleeps in the shepherd’s hut, in several pieces of it.'.replace('’', "'"), 'Спить у пастушій хатині, точніше, у кількох її уламках.', ['Fold Troll Club', 'Дубина кошарного троля', 'weapon', 'blunt2', { str: 3, vit: 1 }]] ],
    keep: [['Winter Fold Leggings', 'Вовняні штани', 'legs', 'robe', { intellect: 2, spirit: 1 }], ['Winter Fold Sheep Bell', 'Овечий дзвіночок', 'necklace', '', { resolve: 2, vit: 2 }]] },
  { side: 'duskmere', city: 'saltgrave', id: 'hh_saltgrave', name: ['The Old Slipways', 'Старі стапелі'],
    desc: ["Rotten ramps where Saltgrave's ships were built before the Thornfall. The hulls that never left are full of tenants.", 'Гнилі помости, де до Тернопаду будували кораблі Солоної Могили. У корпусах, які так і не відпливли, повно мешканців.'],
    mobs: [
      ['slipway_rat', 'Slipway Rat', 'Стапельний щур', 'physical', { poison: 0.15, fire: -0.2 }, 'vermin', 'It has eaten through three hulls and is not full.', 'Прогриз три корпуси й досі голодний.', ['Slipway Rat Gloves', 'Рукавиці зі стапельного щура', 'hands', 'light', { agi: 1, dex: 2 }]],
      ['keel_crab', 'Keel Crab', 'Кільовий краб', 'physical', { physical: 0.15, lightning: -0.25 }, null, 'Its shell is the bottom of a rowing boat.', 'Замість панцира в нього днище човна.', ['Keel Crab Shield', 'Щит кільового краба', 'shield', '', { vit: 2, resolve: 1 }]],
      ['drowned_shipwright', 'Drowned Shipwright', 'Потонулий корабел', 'frost', { frost: 0.2, lightning: -0.25 }, 'undead', 'He is still working on her. She needs a new figurehead.', 'Він досі її будує. Їй бракує нової фігури на носі.', ["Drowned Shipwright's Adze", 'Тесло потонулого корабела', 'weapon', 'slash1', { str: 2, dex: 1 }]],
      ['bilge_lurker', 'Bilge Lurker', 'Трюмний зачаєнець', 'poison', { poison: 0.25, fire: -0.25 }, null, 'The dark at the bottom of the biggest hull has teeth.', 'Темрява на дні найбільшого корпусу має зуби.', ['Bilge Lurker Hood', 'Каптур трюмного зачаєнця', 'head', 'robe', { intellect: 2, spirit: 1 }]] ],
    keep: [['Tarred Slipway Coat', 'Просмолений плащ', 'chest', 'light', { agi: 2, vit: 1 }], ["Shipwright's Plumb", 'Висок корабела', 'artifact', '', { dex: 2, intellect: 2 }]] },
  { side: 'varnholt', city: 'emberdeep', id: 'hh_emberdeep', name: ['The Slag Terraces', 'Шлакові тераси'],
    desc: ['A hundred years of slag, tipped out at the gate of Emberdeep. It is still warm, and warm things moved in.', 'Сто років шлаку, висипаного під брамою Жарової Глибіні. Він досі теплий, і там оселилося те, що любить тепло.'],
    mobs: [
      ['slag_beetle', 'Slag Beetle', 'Шлаковий жук', 'physical', { fire: 0.25, frost: -0.25 }, 'vermin', 'It eats slag and leaves better iron than some smiths.', 'Їсть шлак і лишає по собі краще залізо, ніж дехто з ковалів.', ['Slag Beetle Helm', 'Шолом зі шлакового жука', 'head', 'heavy', { str: 1, vit: 2 }]],
      ['terrace_imp', 'Terrace Imp', 'Терасовий біс', 'fire', { fire: 0.3, frost: -0.3 }, null, 'It throws coals, laughs, and throws more coals.', 'Кидає жарини, регоче й кидає ще.', ['Terrace Imp Wand', 'Паличка терасового біса', 'weapon', 'wand', { intellect: 2, spirit: 1 }]],
      ['scrap_robber', 'Scrap Robber', 'Грабіжник брухту', 'physical', { fire: 0.1, poison: -0.2 }, 'outlaw', 'He came for the scrap. Your armor will do.', 'Прийшов по брухт. Твій обладунок теж згодиться.', ["Scrap Robber's Jerkin", 'Куртка грабіжника брухту', 'chest', 'medium', { str: 1, dex: 1, vit: 1 }]],
      ['slag_golem', 'Slag Golem', 'Шлаковий голем', 'fire', { physical: 0.2, frost: -0.3 }, null, 'Enough bad iron in one heap, and one day the heap stands up.', 'Досить поганого заліза в одній купі, і якось та купа встає.', ['Slag Golem Gauntlets', 'Рукавиці шлакового голема', 'hands', 'heavy', { str: 2, vit: 1 }]] ],
    keep: [["Slag Tipper's Boots", 'Чоботи шлаковоза', 'feet', 'heavy', { str: 1, vit: 2 }], ['Warm Stone Ring', 'Перстень із теплим каменем', 'ring', '', { str: 2, intellect: 2 }]] },
  { side: 'sylvarran', city: 'lirethal', id: 'hh_lirethal', name: ['The Root Gardens', 'Кореневі сади'],
    desc: ['Gardens that Lirethal grew below its roots and then forgot. They did not stop growing.', 'Сади, які Ліретал виростив під своїм корінням і забув. Рости вони не перестали.'],
    mobs: [
      ['garden_sprite', 'Garden Sprite', 'Садова спрайта', 'physical', { poison: 0.15, fire: -0.2 }, null, 'It was made to pull weeds. It has decided what a weed is.', 'Її створили полоти бурʼяни. Вона сама вирішила, хто тут бурʼян.', ['Garden Sprite Slippers', 'Черевички садової спрайти', 'feet', 'robe', { intellect: 1, spirit: 2 }]],
      ['puffcap_walker', 'Puffcap Walker', 'Порхавка-ходун', 'poison', { poison: 0.3, fire: -0.3 }, null, 'It bows politely, and the spores come out.', 'Вона чемно вклоняється, і тоді вилітають спори.', ['Puffcap Walker Cap', 'Шапка порхавки-ходуна', 'head', 'medium', { vit: 2, dex: 1 }]],
      ['moss_stag', 'Moss Stag', 'Моховий олень', 'physical', { physical: 0.1, fire: -0.25 }, null, 'It carries a whole meadow on its antlers and guards it.', 'Носить на рогах цілу галявину й стереже її.', ['Moss Stag Spear', 'Спис із рогу мохового оленя', 'weapon', 'pole1', { str: 1, dex: 2 }]],
      ['root_strangler', 'Root Strangler', 'Корінь-душитель', 'physical', { physical: 0.2, fire: -0.3 }, null, 'You walked past it twice before it moved.', 'Ти двічі проходиш повз, перш ніж воно ворухнеться.', ['Root Strangler Bracers', 'Наручі кореня-душителя', 'hands', 'medium', { str: 1, dex: 1, vit: 1 }]] ],
    keep: [["Root Gardener's Apron", 'Фартух садівниці', 'chest', 'medium', { vit: 2, str: 1 }], ['Seed Locket of Lirethal', 'Медальйон із насінням', 'necklace', '', { spirit: 2, vit: 2 }]] },
  { side: 'ashcross', city: 'ashcross', id: 'hh_ashcross', name: ["The Paupers' Field", 'Поле вбогих'],
    desc: ['Outside the walls of Ashcross lie those who could not pay for a grave inside. The crater fog keeps some of them awake.', 'За мурами Попелохрестя лежать ті, хто не мав чим заплатити за могилу всередині. Туман із кратера декому не дає спати.'],
    mobs: [
      ['field_crow', 'Paupers’ Crow'.replace('’', "'"), 'Ворона вбогих', 'physical', { shadow: 0.2, lightning: -0.2 }, 'flock', 'It knows which graves are shallow.', 'Вона знає, які могили неглибокі.', ["Paupers' Crow Mask", 'Маска ворони вбогих', 'head', 'light', { agi: 2, dex: 1 }]],
      ['nameless_dead', 'Nameless Dead', 'Безіменний мрець', 'shadow', { shadow: 0.25, fire: -0.25 }, 'undead', 'Nobody wrote its name down. It would like yours.', 'Його імені ніхто не записав. Він хотів би твоє.', ['Shroud of the Nameless', 'Саван безіменного', 'chest', 'robe', { intellect: 1, spirit: 2 }]],
      ['gallows_robber', 'Gallows Robber', 'Шибеничний грабіжник', 'physical', { physical: 0.1, poison: -0.2 }, 'outlaw', 'He takes the boots first, and he does not always wait until you are done with them.', 'Спершу забирає чоботи й не завжди чекає, поки вони тобі не потрібні.', ["Gallows Robber's Blade", 'Клинок шибеничного грабіжника', 'weapon', 'slash1', { dex: 1, str: 2 }]],
      ['fog_wraith', 'Fog Wraith', 'Туманний привид', 'shadow', { shadow: 0.3, fire: -0.25 }, null, 'The fog leans on you, and it is heavy, and it is cold.', 'Туман спирається на тебе. Він важкий, і він холодний.', ['Fog Wraith Lantern', 'Ліхтар туманного привида', 'artifact', '', { intellect: 2, spirit: 1 }]] ],
    keep: [["Gravedigger's Leggings", 'Штани гробаря', 'legs', 'medium', { vit: 2, str: 1 }], ['Copper for the Ferryman', 'Мідяк для перевізника', 'ring', '', { vit: 2, resolve: 2 }]] },
];
const LEVELS = [6, 7, 8, 10];

const q = (s) => (s == null ? 'null' : `'${String(s).replace(/'/g, "''")}'`);
const uk = [];
const say = (en, ua) => { uk.push([en, ua.replace(/ʼ/g, "'")]); return en; };
const zones = [], mobs = [], loot = [];
PLACES.forEach((p) => {
  zones.push(`(${[p.id, p.side, p.city, say(...p.name), say(...p.desc)].map(q).join(', ')})`);
  p.mobs.forEach(([id, name, ua, dmg, res, pack, fl, flUa, [iname, iua, slot, typ, seed]], i) => {
    mobs.push(`(${q(id)}, ${q(p.id)}, ${q(say(name, ua))}, ${LEVELS[i]}, ${q(dmg)}, ${q(JSON.stringify(res))}, ${q(pack)}, ${q(say(fl, flUa))})`);
    const only = say(`Only the ${name} of ${p.name[0]} drops this.`, `Здобич лише з одного ворога: ${ua} (${p.name[1]}).`);
    loot.push(`(${[`sig_${id}`, say(iname, iua), slot, typ, 'common'].map(q).join(', ')}, ${LEVELS[i]}, ${q(JSON.stringify(seed))}, ${q(only)}, null, ${q(id)}, 0.03)`);
  });
  p.keep.forEach(([name, ua, slot, typ, seed], i) => {
    const full = name;
    const fl = i ? say(`A keepsake of ${p.name[0]}. Any monster there may carry one, but seldom.`, `Памʼятка з місця «${p.name[1]}». Її може мати будь-який тамтешній ворог, але рідко.`)
      : say(`Made and worn only around ${p.name[0]}; any monster there may drop it.`, `Таке роблять і носять лише тут: ${p.name[1]}. Може випасти з будь-якого тамтешнього ворога.`);
    loot.push(`(${[`loc_${p.id}_${i + 1}`, say(full, ua), slot, typ, i ? 'rare' : 'uncommon'].map(q).join(', ')}, ${i ? 9 : 7}, ${q(JSON.stringify(seed))}, ${q(fl)}, ${q(p.id)}, null, ${i ? 0.0075 : 0.02})`);
  });
});

// The steward's quests: the texts are built in SQL from the same names, so the Ukrainian is built here the same way.
const NEXT = { sunreach: ['kl_brightdune', 'Brightdune', 'Брайтдюн'], valdremar: ['kl_greyton', 'Greyton', 'Грейтон'], kaldmark: ['kl_greyfell', 'Greyfell', 'Сірий Схил'],
  duskmere: ['kl_salthithe', 'Salthithe', 'Соляна Пристань'], varnholt: ['kl_rustpit', 'Rustpit', 'Іржава Яма'], sylvarran: ['kl_rowanring', 'Rowanring', 'Роуенринг'] };
const NEXT_LEVEL = { sunreach: 10, valdremar: 7, kaldmark: 9, duskmere: 8, varnholt: 9, sylvarran: 8 };
const quests = [];
for (const p of PLACES) {
  const home = say(`"Something is killing people at ${p.name[0]}, within sight of our own walls. Clear it, and then the realm is yours to serve." A short path leads there from the city gate. The beasts nearest the wall are your match; the ones further in want a hero of level 8 or more.`,
    `«Хтось убиває людей просто під нашими мурами, місце зветься «${p.name[1]}». Очистьте його, і тоді служіть усьому королівству». Від міської брами туди веде коротка стежка. Звірі ближче до муру вам до снаги, а ті, що далі, чекають на героя 8 рівня чи вищого.`);
  quests.push(`(${q(`first_${p.side}_3`)}, 'A threat at home', ${q(home)}, 6, 'zone', ${q(p.id)}, 5, 150, 900, -91, ${q(`first_${p.side}_1`)})`);
  const n = NEXT[p.side];
  if (n) {
    const intro = say(`"You have outgrown the fields by the wall. ${n[1]} is ours on the map and nobody's at night. Take food, take bandages, take the long road, and show them whose land it is." Win fights anywhere in that land. The road is long: read, craft or talk on the way.`,
      `«Поля під мурами вам уже замалі. Край «{{${n[1]}}}» наш на мапі, а вночі нічий. Беріть їжу, беріть бинти, вирушайте в довгу дорогу й покажіть їм, чия це земля». Перемагайте в боях будь-де в тому краю. Дорога довга: читайте, майструйте або розмовляйте дорогою.`);
    quests.push(`(${q(`first_${p.side}_4`)}, 'The land next door', ${q(intro)}, ${NEXT_LEVEL[p.side]}, 'land', ${q(n[0])}, 5, 250, 1800, -90, ${q(`first_${p.side}_3`)})`);
  } else {
    const intro = say(`"The lands around the crater eat soft heroes. Learn on what is already dead." Put five Fog Wraiths to rest at ${p.name[0]}. After that, ask at the map: every road out of here is long, and the quiet lands lie at the far ends.`,
      `«Землі довкола кратера пожирають м'яких героїв. Учіться на тому, що вже мертве». Упокойте п'ятьох туманних привидів, місце зветься «${p.name[1]}». А тоді гляньте на мапу: кожна дорога звідси довга, і тихі краї лежать на далеких кінцях.`);
    quests.push(`(${q(`first_${p.side}_4`)}, 'Teeth for the road', ${q(intro)}, 8, 'kill', 'fog_wraith', 5, 250, 1800, -90, ${q(`first_${p.side}_3`)})`);
  }
}
say('The land next door', 'Сусідній край');

const dupe = uk.map((r) => r[0]).filter((k, i, a) => a.indexOf(k) !== i);
if (dupe.length) { console.error('twice:', dupe); process.exit(1); }

writeFileSync(new URL('../supabase/migrations/0250_home_hunting.sql', import.meta.url), `-- v0.34.2: hunting grounds at the gates of the capitals. Generated by scripts/homehunt.mjs; do not edit by hand.
--
-- A hero leaves the isle at level 6 and lands in a capital. Until now there was nothing to fight in the capital's land,
-- the nearest other land was 30 to 50 minutes away, and its monsters were level 7 to 16 (around Ashcross 37 to 43): the
-- steward sent level 6 heroes of three kingdoms against level 10 to 16, and those of Ashcross to "reach level 8" with
-- nothing to reach it on. Now:
-- 1. Every capital's land has a hunting place a short walk from the gate, with monsters of level 6, 7, 8 and 10, a
--    signature piece for each and two keepsakes of the place (28 monsters, 42 items). They hunt alone, without packs.
-- 2. The steward's "A threat at home" is about that place, right after the first talk. The old target became the next
--    quest, "The land next door", at a level that can win there; Ashcross gets "Teeth for the road" in its own field.
--    The letter quest ("Board and mailbox") comes last, so a hero who knows nobody yet is not held up by it.
-- Whoever has done "A threat at home" keeps it. Whoever is on it keeps the wins and finishes at the new place.
-- Re-runnable.

create temp table tv_hh_place (id text primary key, side text, city text, name text, description text) on commit drop;
create temp table tv_hh_mon (id text primary key, zone text, name text, lvl int, dmg text, resist jsonb, pack text, flavor text) on commit drop;
create temp table tv_hh_loot (id text primary key, name text, slot text, typ text, rarity text, lvl int, seed jsonb, flavor text,
  zone_id text, monster_id text, chance numeric) on commit drop;
insert into tv_hh_place values
${zones.join(',\n')};
insert into tv_hh_mon values
${mobs.join(',\n')};
insert into tv_hh_loot values
${loot.join(',\n')};

-- ---------------------------------------------------------------- the places
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region)
select p.id, p.name, p.description, 6, 18, 4300 + row_number() over (order by p.side), false, c.region
  from tv_hh_place p join public.zones c on c.id = p.city and c.city
on conflict (id) do update set name = excluded.name, description = excluded.description;
insert into public.zone_paths (a, b, seconds)
select p.city, p.id, 45 from tv_hh_place p
 where exists (select 1 from public.zones z where z.id = p.id)
   and not exists (select 1 from public.zone_paths x where (x.a = p.city and x.b = p.id) or (x.b = p.city and x.a = p.id));

-- Where each place stands in its land on the map (laid out by scripts/placegen.ts; saved spots are never moved).
insert into public.place_spots (key, region, dx, dy)
select v.key, v.region, v.dx, v.dy
  from (values ('hh_ashcross', 'ashcross_land', -0.226, 1.157), ('hh_skarnhold', 'skarnhold_land', 1.276, 0.136),
               ('hh_aurelis', 'aurelis_land', 0.239, 0.975), ('hh_saltgrave', 'saltgrave_land', -1.34, -0.222),
               ('hh_crownwatch', 'crownwatch_land', -0.951, 0.615), ('hh_emberdeep', 'emberdeep_land', -0.735, -1.055),
               ('hh_lirethal', 'lirethal_land', 1.686, 0.529)) v(key, region, dx, dy)
 where exists (select 1 from public.zones z where z.id = v.key)
on conflict (key) do nothing;

-- ---------------------------------------------------------------- the monsters
do $$ begin
  if exists (select 1 from tv_hh_mon m join public.monsters o on o.id = m.id and o.zone_id <> m.zone) then raise exception 'a monster id is taken'; end if;
end $$;
insert into public.monsters (id, zone_id, name, level, hp, atk, kind, flavor, dmg_type, resist, reach, move, traits, moves, move_every, pack, pack_max, pack_chance)
select m.id, m.zone, m.name, m.lvl, n.hp, n.atk, 'normal', m.flavor, m.dmg, m.resist, case when m.id in ('terrace_imp', 'fog_wraith') then 4 else 1 end, 1,
       '{}', n.moves, n.every, m.pack, 0, 0
  from tv_hh_mon m
  join (values (6, 390, 32, '{}'::text[], 0), (7, 480, 40, '{}'::text[], 0), (8, 620, 48, '{flurry,pierce,windup}'::text[], 2),
               (10, 760, 58, '{bleed,pierce,windup,guard}'::text[], 2)) n(lvl, hp, atk, moves, every) on n.lvl = m.lvl
 where exists (select 1 from public.zones z where z.id = m.zone)
on conflict (id) do update set name = excluded.name, flavor = excluded.flavor;

-- ---------------------------------------------------------------- the loot (as in v0.20.4)
insert into public.zone_loot (zone_id, item_id, chance)
select p.id, zl.item_id, zl.chance
  from tv_hh_place p join public.zone_loot zl on zl.zone_id = 'eastmarch_place' and zl.item_id not like 'loc\\_%'
 where exists (select 1 from public.zones z where z.id = p.id)
on conflict (zone_id, item_id) do nothing;
do $$
declare r record; t public.item_templates; base public.item_templates;
begin
  for r in select * from tv_hh_loot u where not exists (select 1 from public.item_templates i where i.id = u.id) order by lvl, id loop
    base := null;
    if r.slot = 'weapon' or r.typ <> '' or r.slot = 'shield' then
      select it.* into base from public.item_templates it
       where it.slot = r.slot and it.rarity = 'trash'
         and coalesce(it.wtype, it.armor_type, '') = r.typ
         and exists (select 1 from public.shop_stock s where s.item_id = it.id)
       order by (it.min_level <= r.lvl) desc, abs(it.min_level - r.lvl), it.id limit 1;
    end if;
    t := jsonb_populate_record(coalesce(base, null::public.item_templates),
      jsonb_build_object('id', r.id, 'name', r.name, 'slot', r.slot, 'rarity', r.rarity, 'min_level', r.lvl,
        'flavor', r.flavor, 'str', 0, 'dex', 0, 'agi', 0, 'intellect', 0, 'spirit', 0, 'vit', 0, 'resolve', 0,
        'atk', coalesce(base.atk, 0), 'def', coalesce(base.def, 0), 'value', 1)
      || case when base.id is null then jsonb_build_object('speed', 0, 'capacity', 0, 'belt_uses', 0, 'belt_carry', 0,
             'mount_speed', 0, 'req_str', 0, 'req_agi', 0, 'req_int', 0, 'req_dex', 0, 'spell_power', 0, 'ammo', 0,
             'prof_level', 0, 'spikes', 0, 'res_capacity', 0, 'mods', '{}'::jsonb) else '{}'::jsonb end
      || (select coalesce(jsonb_object_agg(key, value::int), '{}'::jsonb) from jsonb_each_text(r.seed)));
    insert into public.item_templates select t.* on conflict (id) do nothing;
    perform public.named_item_fit(r.id);
    update public.item_templates set value = greatest(1, round(value * 0.7)) where id = r.id;
  end loop;
end $$;
insert into public.monster_loot (monster_id, item_id, chance)
select l.monster_id, l.id, l.chance from tv_hh_loot l join public.monsters m on m.id = l.monster_id
on conflict (monster_id, item_id) do nothing;
insert into public.zone_loot (zone_id, item_id, chance)
select l.zone_id, l.id, l.chance from tv_hh_loot l join public.zones z on z.id = l.zone_id
on conflict (zone_id, item_id) do nothing;

-- ---------------------------------------------------------------- the steward's quests
insert into public.quests (id, npc, title, intro, min_level, requires, kind, target, need, target_level, reward_gold, reward_xp, reward_qty, repeatable, sort)
select n.id, 'steward', n.title, n.intro, n.lvl, n.req, n.kind, n.target, n.need, 6, n.gold, n.xp, 0, false, n.sort
  from (values
${quests.join(',\n')}
  ) n(id, title, intro, lvl, kind, target, need, gold, xp, sort, req)
on conflict (id) do update set title = excluded.title, intro = excluded.intro, min_level = excluded.min_level, requires = excluded.requires,
  kind = excluded.kind, target = excluded.target, need = excluded.need, reward_gold = excluded.reward_gold, reward_xp = excluded.reward_xp, sort = excluded.sort;
update public.quests set requires = replace(id, '_2', '_3'), sort = -89 where id like 'first\\_%\\_2';

-- ---------------------------------------------------------------- Ukrainian (content is keyed by the English text)
with t(k, uk) as (values
${uk.map(([a, b]) => `(${q(a)}, ${q(b)})`).join(',\n')}
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
),
ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, coalesce((
      -- A land's name in the text is the one the translation of the map already uses.
      select replace(t.uk, '{{' || n.en || '}}', coalesce((select x.text from public.translations x where x.lang = l.code and x.section = 'content' and x.key = n.en), n.uk))
        from (values ${Object.values(NEXT).map(([, en, ua]) => `(${q(en)}, ${q(ua)})`).join(', ')}) n(en, uk) where position('{{' || n.en || '}}' in t.uk) > 0), t.uk), t.k, 'v0.34.2 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);
`);
console.log(`${PLACES.length} places, ${mobs.length} monsters, ${loot.length} items, ${quests.length} quests, ${uk.length} texts`);
