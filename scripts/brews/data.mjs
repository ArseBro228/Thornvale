// v0.38.7: brews. A remedy, potion, oil or flask of the alchemy bench can be made in several forms (a Healing Draught as a Healing Dram, a Healing Cordial ...), and one extra herb can go into
// it, or into a pot of food. gen.mjs turns this into the tables brew_forms and herbs, the column consumables.stem and src/lib/brewsdata.ts. The drawings are in src/lib/brewart.ts.

/**
 * Families, in the order of the bench: [id, what a plain one of it is, its forms].
 * A form: [id, English, Ukrainian, numbers, what it is like, the same in Ukrainian]. k: what is left of the brew's own numbers; heal, mana, atk, ward, crit come on top; turns: how much
 * longer its boosts last; out: bottles from one lot; cost: materials for one lot. Every form gives something and takes something. The order says which Alchemy it asks for.
 */
export const FAMILIES = {
  salve: [
    ['gauze', 'Gauze', 'Марля', { k: 0.6, out: 2 }, 'Thin strips, soaked and dried. There is always one more.', 'Тонкі смужки, просочені й висушені. Завжди знайдеться ще одна.'],
    ['compress', 'Compress', 'Компрес', { k: 0.85, ward: 0.1 }, 'Cold, wet and bound tight. What comes next hurts less.', 'Холодний, мокрий і туго затягнутий. Те, що буде далі, болить менше.'],
    ['liniment', 'Liniment', 'Розтирка', { k: 0.85, atk: 0.1 }, 'It burns, and then the arm is ten years younger.', 'Пече, а потім рука молодша на десять років.'],
    ['plaster', 'Plaster', 'Пластир', { k: 1.2, cost: 1.5 }, 'Laid on thick, by somebody who does not count pennies.', 'Накладено товсто, рукою, що не лічить мідяків.'],
  ],
  draught: [
    ['dram', 'Dram', 'Чарка', { k: 0.6, out: 2 }, 'One swallow. Then there is another.', 'Один ковток. А потім ще один.'],
    ['cordial', 'Cordial', 'Наливка', { k: 0.85, mana: 0.2 }, 'Sweet enough to wake the head as well.', 'Достатньо солодка, щоб розбудити й голову.'],
    ['bitters', 'Bitters', 'Гірка настоянка', { k: 0.85, crit: 0.08 }, 'You make a face, and then you see everything very clearly.', 'Спершу кривитеся, а потім бачите все дуже чітко.'],
    ['decoction', 'Decoction', 'Відвар', { k: 1.2, cost: 1.5 }, 'Boiled down until the spoon stands in it.', 'Уварений доти, доки в ньому не стоятиме ложка.'],
  ],
  vial: [
    ['drops', 'Drops', 'Краплі', { k: 0.6, out: 2 }, 'Counted out on the tongue, never on the hand.', 'Відлічують на язик і ніколи на долоню.'],
    ['infusion', 'Infusion', 'Узвар', { k: 0.85, ward: 0.1 }, 'Warm, and it stays warm under the skin.', 'Теплий, і під шкірою теж лишається теплим.'],
    ['philter', 'Philter', 'Трунок', { k: 0.85, heal: 0.15 }, 'Made for the head, but the body drinks too.', 'Зварений для голови, але тіло п\'є теж.'],
    ['extract', 'Extract', 'Екстракт', { k: 1.15, atk: 0.08, cost: 1.5 }, 'A whole meadow in a bottle as small as a thumb.', 'Ціла лука в пляшечці завбільшки з великий палець.'],
  ],
  oil: [
    ['powder', 'Powder', 'Порошок', { k: 0.6, out: 2 }, 'A pinch will do. Keep it dry.', 'Вистачить дрібки. Тримайте сухим.'],
    ['resin', 'Resin', 'Живиця', { k: 0.75, turns: 2 }, 'Slow to start and slow to leave.', 'Поволі починає і поволі минає.'],
    ['spark', 'Spark', 'Іскра', { k: 1.3, turns: -1 }, 'Everything at once, and then it is over.', 'Усе відразу, і на цьому кінець.'],
    ['balsam', 'Balsam', 'Бальзам', { k: 0.85, heal: 0.15 }, 'It closes the cuts you have, and sees about the next ones.', 'Затягує наявні порізи й дбає про наступні.'],
  ],
  flask: [
    ['squib', 'Squib', 'Петарда', { k: 0.6, out: 2 }, 'Small, loud and never alone.', 'Маленька, гучна й ніколи не сама.'],
    ['censer', 'Censer', 'Кадильниця', { k: 0.75, ward: 0.15 }, 'It smokes long after it has burst. Stand in the smoke.', 'Димить ще довго після вибуху. Стійте в диму.'],
    ['flare', 'Flare', 'Спалах', { k: 0.85, crit: 0.1 }, 'For a moment there are no shadows to hide in.', 'На мить не лишається тіней, щоб сховатися.'],
    ['cask', 'Cask', 'Барильце', { k: 1.2, cost: 1.5 }, 'Roll it, do not throw it. Then run.', 'Котіть, не кидайте. А тоді тікайте.'],
  ],
};
/** Alchemy for the first to the fourth form of a family. */
export const NEEDS = [5, 15, 25, 40];

/** The word a brew lends to its forms: [English, Ukrainian], {0} is the form. */
export const STEMS = {
  bandage: ['Meadow {0}', '{0} з таволги'], herbal_poultice: ['Herbal {0}', '{0} з трав'], thornmend_wrap: ['Thornmend {0}', '{0} «Терноціл»'], elder_salve: ['Elder {0}', '{0} з бузини'],
  duskbloom_salve: ['Duskbloom {0}', '{0} сутінкового цвіту'],
  healing_draught: ['Healing {0}', '{0} зцілення'], briarblood_tonic: ['Briarblood {0}', '{0} тернової крові'], greater_draught: ['Greater Healing {0}', '{0} великого зцілення'], kings_elixir: ["King's {0}", '{0} короля'],
  phoenix_draught: ['Phoenix {0}', '{0} фенікса'], heartvine_draught: ['Heartvine {0}', '{0} серцевої лози'],
  dewdrop_vial: ['Dewdrop {0}', '{0} роси'], moonwort_tincture: ['Moonwort {0}', '{0} гронянки'], blue_thistle: ['Blue Thistle {0}', '{0} синього будяка'], starwater_flask: ['Starwater {0}', '{0} зоряної води'],
  ember_of_lore: ['Lore {0}', '{0} знання'], wellspring_essence: ['Wellspring {0}', '{0} джерела'], primal_draught: ['Primal {0}', '{0} первісних сил'], skyreed_tonic: ['Skyreed {0}', '{0} небесної очеретини'],
  whetstone_oil: ['Whetstone {0}', '{0} для точила'], warding_charm: ['Warding {0}', '{0} захисту'], hawkeye_drops: ['Hawkeye {0}', '{0} «Яструбине око»'], ironbark_tonic: ['Ironbark {0}', '{0} залізної кори'],
  berserker_brew: ['Berserker {0}', '{0} берсерка'], elixir_of_might: ['Might {0}', '{0} сили'], titan_brew: ['Titan {0}', '{0} титана'], heartstone_ward: ['Heartstone {0}', '{0} серцекаменю'],
  firepot: ['Fire {0}', '{0} вогню'], frost_flask: ['Frost {0}', '{0} морозу'], venom_phial: ['Venom {0}', '{0} отрути'], stormglass: ['Storm {0}', '{0} грози'], shadowflask: ['Shadow {0}', '{0} тіні'],
  void_bomb: ['Void {0}', '{0} порожнечі'],
};

/**
 * What one extra herb gives, by its tier: heal, mana, atk, ward and crit come on top of the brew, turns make its boosts last longer. blast: the damage a thrown flask does with it.
 * virtue: what it brings to a dish. Every herb is something else; a herb of a higher tier gives more.
 */
export const HERBS = [
  ['herb_1', 'Meadowsweet', { heal: 0.04 }, 'vigor'],
  ['herb_2', 'Bloodmoss', { heal: 0.03, atk: 0.04 }, 'hearty'],
  ['herb_3', 'Fen Lily', { mana: 0.06, blast: 'poison' }, 'bright'],
  ['herb_4', 'Ashbloom', { atk: 0.08, blast: 'fire' }, 'fiery'],
  ['herb_5', 'Frostleaf', { ward: 0.08, blast: 'frost' }, 'stony'],
  ['herb_6', 'Stormroot', { crit: 0.05, blast: 'lightning' }, 'swift'],
  ['herb_7', 'Thornrose', { atk: 0.06, ward: 0.05, blast: 'physical' }, 'hearty'],
  ['herb_11', 'Rimeflower', { mana: 0.05, ward: 0.08, blast: 'frost' }, 'stony'],
  ['herb_8', 'Duskbloom', { crit: 0.07, blast: 'shadow' }, 'keen'],
  ['herb_12', 'Moonpetal', { mana: 0.12, blast: 'arcane' }, 'bright'],
  ['herb_9', 'Skyreed', { crit: 0.05, turns: 1, blast: 'lightning' }, 'swift'],
  ['herb_13', 'Sunspear', { heal: 0.05, atk: 0.1, blast: 'fire' }, 'fiery'],
  ['herb_10', 'Heartvine', { heal: 0.11 }, 'vigor'],
  ['herb_14', 'Kingscrown', { atk: 0.08, ward: 0.08 }, 'lucky'],
  ['herb_15', 'Vael Lotus', { heal: 0.07, mana: 0.09, blast: 'arcane' }, 'bright'],
  ['herb_16', 'Marrowcap', { ward: 0.15, blast: 'poison' }, 'stony'],
  ['herb_17', 'Nightlily', { crit: 0.08, turns: 1, blast: 'shadow' }, 'keen'],
  ['herb_18', 'Last Rose', { heal: 0.05, mana: 0.05, atk: 0.07, ward: 0.07 }, 'lucky'],
];

export const NUM = ['heal', 'mana', 'atk', 'ward', 'crit', 'turns'];
export const forms = () => Object.entries(FAMILIES).flatMap(([family, list]) => list.map(([id, name, uk, x, blurb, blurbUk], i) => ({ id, family, no: i + 1, name, uk, need: NEEDS[i], k: 1, heal: 0, mana: 0, atk: 0, ward: 0, crit: 0, turns: 0, out: 1, cost: 1, ...x, blurb, blurbUk })));
export const herbs = () => HERBS.map(([id, name, x, virtue], i) => ({ id, name, tier: i + 1, heal: 0, mana: 0, atk: 0, ward: 0, crit: 0, turns: 0, blast: null, ...x, virtue }));
