// v0.35.0: what every new class is made of. A class is one content file (mimic.mjs); this turns it into SQL rows and into
// the Ukrainian for them. Texts are written in pairs, [English, Ukrainian], so nothing ships untranslated.
//
// A skill is [English name, Ukrainian name, kind, damage type, English flavour, Ukrainian flavour, numbers].
// The plain summary behind the flavour is built from the numbers in both languages, so text and rules never disagree.
export const P = 'physical', M = 'magic', S = 'support';

export const slug = (s) => s.toLowerCase().replace(/'/g, '').replace(/[^a-z0-9]+/g, '_').replace(/^_|_$/g, '');
export const q = (s) => (s === null || s === undefined ? 'null' : `'${String(s).replace(/'/g, "''")}'`);
export const js = (o) => (o === null || o === undefined ? 'null' : q(JSON.stringify(o)));
export const arr = (l) => (l && l.length ? q(`{${l.join(',')}}`) : `'{}'`);
export const r3 = (v) => Math.round(v * 1000) / 1000;
const pc = (v) => `${Math.round(v * 1000) / 10}%`;
export const skillCost = (lvl) => (lvl <= 1 ? 0 : Math.round(15 * Math.pow(lvl, 1.6)));

const DT_UK = { physical: '', arcane: ' таємною магією', fire: ' вогнем', frost: ' холодом', lightning: ' блискавкою', poison: ' отрутою', shadow: ' темрявою' };
const few = (n, one, two, five) => (n % 10 === 1 && n % 100 !== 11 ? one : n % 10 >= 2 && n % 10 <= 4 && (n % 100 < 12 || n % 100 > 14) ? two : five);
const turnsEn = (n) => `${n} turn${n === 1 ? '' : 's'}`;
const forUk = (n) => `протягом ${n} ${n === 1 ? 'ходу' : 'ходів'}`;

const ORDER = { strike: ['Strike!', 'Бий!'], shields: ['Shields up!', 'Щити вгору!'], focus: ['Focus!', 'На ціль!'] };

const STATE = { burning: ['Burning', '«Горіння»'], chilled: ['Chilled', '«Обмороження»'], bleeding: ['Bleeding', '«Кровотеча»'], poisoned: ['Poisoned', '«Отрута»'], cursed: ['Cursed', '«Прокляття»'], offbalance: ['Off balance', '«Втрата рівноваги»'], marked: ['Marked', '«Мітка»'] };
/** v0.35.9: what an ink does to the skill it is used in. */
function inkText(i, res) {
  const e = [], u = [], say = (a, b) => { e.push(a); u.push(b); };
  if (i.dmg) say(`${pc(i.dmg)} more damage`, `на ${pc(i.dmg)} більше шкоди`);
  if (i.luck) say(`chance decides how much of the damage lands, from ${pc(i.luck[0])} to ${pc(i.luck[1])}`, `скільки шкоди влучить, вирішує випадок: від ${pc(i.luck[0])} до ${pc(i.luck[1])}`);
  if (i.held) say(`${pc(i.held)} more damage for each ${res[0]} of your sentence`, `на ${pc(i.held)} більше шкоди за кожне слово вашого речення`);
  if (i.hits) say(`the blow comes in ${i.hits[0]} parts and is ${pc(i.hits[1])} stronger in all`, `удар розпадається на ${i.hits[0]} і загалом на ${pc(i.hits[1])} сильніший`);
  if (i.exec) say(`${r3(i.exec[1])} times the damage on a foe under ${pc(i.exec[0])} HP`, `у ${String(r3(i.exec[1])).replace('.', ',')} раза більше шкоди ворогові, у якого менш ніж ${pc(i.exec[0])} ОЗ`);
  if (i.crit) say('it is always a critical hit', 'це завжди критичний удар');
  if (i.pierce) say('it ignores resistances', 'вміння ігнорує опори');
  if (i.dot) say(`${pc(i.dot[0])} of your attack more every turn for ${turnsEn(i.dot[1])}`, `ще ${pc(i.dot[0])} вашої атаки щоходу ${forUk(i.dot[1])}`);
  if (i.weak) say(`the foe hits ${pc(i.weak[0])} softer for ${turnsEn(i.weak[1])}`, `ворог б'є на ${pc(i.weak[0])} слабше ${forUk(i.weak[1])}`);
  if (i.mark) say(`the foe takes ${pc(i.mark[0])} more damage for ${turnsEn(i.mark[1])}`, `ворог зазнає на ${pc(i.mark[0])} більше шкоди ${forUk(i.mark[1])}`);
  if (i.stun) say('the foe misses its next attack', 'ворог пропускає наступну атаку');
  if (i.voids) say('the foe forgets the move it has announced', 'ворог забуває прийом, який оголосив');
  if (i.seal) say(`the foe cannot use special moves for ${turnsEn(i.seal)}`, `ворог не може вдаватися до особливих прийомів ${forUk(i.seal)}`);
  if (i.drain) say(`you drain ${pc(i.drain)} of the damage as HP`, `ви поглинаєте ${pc(i.drain)} шкоди як ОЗ`);
  if (i.heal) say(`you heal ${pc(i.heal)} of max HP`, `ви відновлюєте ${pc(i.heal)} макс. ОЗ`);
  if (i.shield) say(`you gain a shield of ${pc(i.shield)} of max HP`, `ви отримуєте щит у ${pc(i.shield)} макс. ОЗ`);
  if (i.mana) say(`you recover ${pc(i.mana)} of mana`, `ви відновлюєте ${pc(i.mana)} мани`);
  if (i.cleanse) say('you shed your bleeding, burning and poison', 'з вас спадають кровотеча, горіння й отрута');
  if (i.counter) say(`until your next turn you answer every blow for ${pc(i.counter)} of your attack`, `до вашого наступного ходу ви відповідаєте на кожен удар на ${pc(i.counter)} вашої атаки`);
  if (i.any) say('the skill reads whatever state is on the foe', 'вміння читає будь-який стан, що є на ворогові');
  if (i.opens) say(`it leaves ${STATE[i.opens][0]}, whatever the page says`, `вміння лишає стан ${STATE[i.opens][1]}, що б не казала сторінка`);
  if (i.thread) say('your sentence goes on even if there is nothing to read', 'ваше речення триває, навіть коли читати нічого');
  if (i.rhymes) say('it rhymes with everything', 'вміння римується з усім');
  if (i.word) say(`${i.word} ${res[0]} more in your sentence`, `у вашому реченні на ${i.word} слово більше`);
  if (i.stain) say(`${i.stain} Correction more on the foe`, `на ворогові на ${i.stain} правку більше`);
  if (i.cd) say(i.cd < 0 ? `ready ${turnsEn(-i.cd)} sooner` : `ready ${turnsEn(i.cd)} later`, `готове на ${Math.abs(i.cd)} ${few(Math.abs(i.cd), 'хід', 'ходи', 'ходів')} ${i.cd < 0 ? 'раніше' : 'пізніше'}`);
  if (i.cost) say(`${pc(i.cost)} more mana`, `на ${pc(i.cost)} більше мани`);
  if (i.hp) say(`it costs you ${pc(i.hp)} of your max HP`, `це коштує вам ${pc(i.hp)} макс. ОЗ`);
  return [`Ink: ${e.join('; ')}.`, `Чорнило: ${u.join('; ')}.`];
}

/** [English, Ukrainian] for one skill. `res` names what the class mechanic counts: [English, Ukrainian genitive]. */
export function describe(sk, res) {
  const [, , , dt, fe, fu, f] = sk, fx = f.fx ?? {}, e = [], u = [];
  const say = (a, b) => { e.push(a); u.push(b); };
  if (f.text) { say(f.text[0], f.text[1]); return [`${fe} ${e.join(' ')}`.trim(), `${fu} ${u.join(' ')}`.trim()]; }
  if (fx.ink) { say(...inkText(fx.ink, res)); return [`${fe} ${e.join(' ')}`.trim(), `${fu} ${u.join(' ')}`.trim()]; }
  if (fx.soul) say(fx.soul === 'd' ? 'Only the Day can do it.' : 'Only the Night can do it.', fx.soul === 'd' ? 'Це вміє лише День.' : 'Це вміє лише Ніч.');
  if (f.mult) {
    const of = dt === 'physical' ? '' : ` ${dt}`;
    if (f.hits > 1) say(`${f.hits} hits of ${pc(f.mult)}${of}.`, `${f.hits} ${few(f.hits, 'удар', 'удари', 'ударів')} по ${pc(f.mult)}${DT_UK[dt]}.`);
    else say(`${pc(f.mult)}${of} damage.`, `${pc(f.mult)} шкоди${DT_UK[dt]}.`);
    if (f.exec) say(`${pc(f.emult)} on a foe under ${pc(f.exec)} HP.`, `${pc(f.emult)} по ворогові, у якого менш ніж ${pc(f.exec)} ОЗ.`);
  }
  if (fx.later) say(`It lands once more ${fx.later[1]} turns later, for ${pc(fx.later[0])}.`, `За ${fx.later[1]} ${few(fx.later[1], 'хід', 'ходи', 'ходів')} влучає ще раз, на ${pc(fx.later[0])}.`);
  if (fx.again) say(`Then what you did last turn happens again, at ${pc(fx.again)}.`, `А потім повторюється те, що ви зробили минулого ходу, на ${pc(fx.again)}.`);
  if (fx.pierce) say('Ignores resistances.', 'Ігнорує опори.');
  if (fx.heavy) say(`+${pc(fx.heavy)} for each ${res[0]} you carry.`, `+${pc(fx.heavy)} за кожну одиницю ${res[1]}.`);
  if (fx.chorus) say(`+${pc(fx.chorus)} for each ${res[0]} of the one inside.`, `+${pc(fx.chorus)} за кожну одиницю ${res[1]} душі всередині.`);
  if (fx.held) say(`+${pc(fx.held)} for each ${res[0]} you hold.`, `+${pc(fx.held)} за кожну одиницю ${res[1]}.`);
  if (fx.pour) say(`All your ${res[0]} goes into the blow: +${pc(fx.pour)} for each.`, `У цей удар іде ${res[2] ?? 'весь ваш Пісок'}: +${pc(fx.pour)} за кожну одиницю.`);
  if (fx.dice) say(`The dice decide how much of it: from ${pc(fx.dice[0])} to ${pc(fx.dice[1])}.`, `Скільки саме, вирішують кості: від ${pc(fx.dice[0])} до ${pc(fx.dice[1])} цього.`);
  if (fx.await) say(`+${pc(fx.await)} for each omen that waits.`, `+${pc(fx.await)} за кожну прикмету, що чекає.`);
  if (fx.owe) say(`+${pc(fx.owe)} for each turn you owe.`, `+${pc(fx.owe)} за кожен хід, який ви винні.`);
  if (fx.flag) say(`+${pc(fx.flag)} for each turn your banner has stood.`, `+${pc(fx.flag)} за кожен хід, який простояв ваш стяг.`);
  if (fx.crew) say(`${fx.crew[0]} soldiers come with you and hit for ${pc(fx.crew[1])} of your attack each.`, `З вами йдуть ${fx.crew[0]} ${few(fx.crew[0], 'солдат', 'солдати', 'солдатів')}: кожен б'є на ${pc(fx.crew[1])} вашої атаки.`);
  if (fx.twin) say(`The other one strikes too, for ${pc(fx.twin)} of your attack.`, `Друга душа теж б'є, на ${pc(fx.twin)} вашої атаки.`);
  if (fx.breaks) say(`Breaks your own oath on purpose, with no pain and no Shame: +${pc(fx.breaks)} for each ${res[0]}, and all of it is spent.`, `Навмисно порушує вашу клятву, без болю й без Ганьби: +${pc(fx.breaks)} за кожну одиницю ${res[1]}, і вся вона витрачається.`);
  if (fx.hp_cost) say(`It costs you ${pc(fx.hp_cost)} of your max HP.`, `Це коштує вам ${pc(fx.hp_cost)} макс. ОЗ.`);
  if (fx.scrap) {
    const one = `+${pc(fx.scrap)}`;
    if (fx.all) say(`Blows up every machine of yours: ${one} for each part of each of them.`, `Підриває всі ваші машини: ${one} за кожну деталь кожної з них.`);
    else say(`Blows up your best machine: ${one} for each of its parts.`, `Підриває вашу найкращу машину: ${one} за кожну її деталь.`);
  }
  if (fx.detonate) say(`+${pc(fx.detonate)} if a creature you called is with you; it is used up.`, `+${pc(fx.detonate)}, якщо поруч є викликана вами істота; вона зникає.`);
  if (f.crit) say('Always a critical hit.', 'Завжди критичний удар.');
  if (f.stun) say('The foe misses its next attack.', 'Ворог пропускає наступну атаку.');
  if (f.weak) say(`The foe hits ${pc(f.weak[0])} softer for ${turnsEn(f.weak[1])}.`, `Ворог б'є на ${pc(f.weak[0])} слабше ${forUk(f.weak[1])}.`);
  if (fx.mark) say(`The foe takes ${pc(fx.mark[0])} more damage for ${turnsEn(fx.mark[1])}.`, `Ворог зазнає на ${pc(fx.mark[0])} більше шкоди ${forUk(fx.mark[1])}.`);
  if (fx.seal) say(`The foe cannot use special moves for ${turnsEn(fx.seal)}.`, `Ворог не може вдаватися до особливих прийомів ${forUk(fx.seal)}.`);
  if (f.summon) {
    const many = f.many;
    if (fx.machine) {
      say(`${f.summon[0]} ${many ? 'work' : 'works'} for you and ${many ? 'strike' : 'strikes'} every turn${dt === 'physical' ? '' : ` with ${dt}`}. Use it again to add a part.`,
        `${f.summon[1]} ${many ? 'працюють' : 'працює'} на вас і щоходу ${many ? "б'ють" : "б'є"}${DT_UK[dt]}. Застосуйте знову, щоб додати деталь.`);
      if (fx.fuse) say('It counts as 2 parts more when it is blown up.', 'Коли її підривають, вона рахується так, ніби має на 2 деталі більше.');
    } else
    say(`${f.summon[0]} ${many ? 'fight' : 'fights'} for you: ${pc(f.dot[0])} of your attack${dt === 'physical' ? '' : ` as ${dt}`} every turn for ${turnsEn(f.dot[1])}.`,
      `${f.summon[1]} ${many ? "б'ються" : "б'ється"} за вас: ${pc(f.dot[0])} вашої атаки${DT_UK[dt]} щоходу ${forUk(f.dot[1])}.`);
  } else if (f.dot) say(`Then ${pc(f.dot[0])} more every turn for ${turnsEn(f.dot[1])}.`, `Потім ще ${pc(f.dot[0])} щоходу ${forUk(f.dot[1])}.`);
  if (f.drain) say(`You drain ${pc(f.drain)} of the damage as HP.`, `Ви поглинаєте ${pc(f.drain)} шкоди як ОЗ.`);
  if (f.guard) say('You defend this turn.', 'Цього ходу ви захищаєтеся.');
  const we = f.party ? 'You and your party' : 'You', wu = f.party ? 'Ви й ваш загін' : 'Ви';
  if (f.heal) say(`${we} heal ${pc(f.heal)} of max HP.`, `${wu} відновлюєте ${pc(f.heal)} макс. ОЗ.`);
  if (fx.tend) say(`The one inside heals ${pc(fx.tend)} too.`, `Душа всередині теж відновлює ${pc(fx.tend)}.`);
  if (f.shield) say(`${we} gain a shield of ${pc(f.shield)} of max HP.`, `${wu} отримуєте щит у ${pc(f.shield)} макс. ОЗ.`);
  if (f.mana) say(`${we} recover ${pc(f.mana)} of mana.`, `${wu} відновлюєте ${pc(f.mana)} мани.`);
  if (f.buff) {
    const [k, add, t] = f.buff;
    say(`${we} ${k === 'atk' ? `hit ${pc(add)} harder` : k === 'crit' ? `get +${pc(add)} critical hit chance` : `get +${pc(add)} to every resistance`} for ${turnsEn(t)}.`,
      `${wu} ${k === 'atk' ? `б'єте на ${pc(add)} сильніше` : k === 'crit' ? `отримуєте +${pc(add)} до шансу критичного удару` : `отримуєте +${pc(add)} до кожного опору`} ${forUk(t)}.`);
  }
  if (fx.counter) say(`Until your next turn you answer every blow that lands on you for ${pc(fx.counter)} of your attack.`, `До вашого наступного ходу ви відповідаєте на кожен удар, що влучає у вас, на ${pc(fx.counter)} вашої атаки.`);
  if (fx.cleanse) say('It sheds your bleeding, burning and poison.', 'Знімає з вас кровотечу, горіння й отруту.');
  if (fx.rewind) say(`Your Echoes are ready ${turnsEn(fx.rewind)} sooner.`, `Ваші Відлуння готові на ${fx.rewind} ${few(fx.rewind, 'хід', 'ходи', 'ходів')} раніше.`);
  if (fx.work) say('Every machine of yours strikes at once.', 'Кожна ваша машина негайно б\'є ще раз.');
  if (fx.fit) say('Every machine of yours gets a part and is repaired.', 'Кожна ваша машина отримує деталь і повний ремонт.');
  if (fx.wind) say(`Your other skills are ready ${turnsEn(fx.wind)} sooner.`, `Ваші інші вміння готові на ${fx.wind} ${few(fx.wind, 'хід', 'ходи', 'ходів')} раніше.`);
  if (fx.brew) say(`${fx.brew} ${fx.brew === 1 ? 'vial fills' : 'vials fill'} up, the emptiest first.`, `${few(fx.brew, 'Наповнюється', 'Наповнюються', 'Наповнюється')} ${fx.brew} ${few(fx.brew, 'склянка', 'склянки', 'склянок')}, спершу найпорожніші.`);
  if (fx.forbid) say(`For ${turnsEn(fx.forbid[1])} every special move of the foe costs it ${pc(fx.forbid[0])} of your attack.`, `${forUk(fx.forbid[1])[0].toUpperCase() + forUk(fx.forbid[1]).slice(1)} кожен особливий прийом ворога коштує йому ${pc(fx.forbid[0])} вашої атаки.`);
  if (fx.weigh) say(`+${fx.weigh} ${res[0]} while an oath is on you.`, `+${fx.weigh} ${res[1]}, якщо діє клятва.`);
  if (fx.swears) say(`You swear the next oath of your list at once, with ${fx.swears} ${res[0]} on it. If an oath is on you already, it gains the ${res[0]}.`, `Ви одразу складаєте наступну клятву зі свого списку, і на ній уже ${fx.swears} ${res[1]}. Якщо клятва вже діє, ${res[1] === 'Ваги' ? 'Вагу' : res[1]} отримує вона.`);
  if (fx.root) say(`Your banner counts as ${turnsEn(fx.root)} older. If none stands, you plant one.`, `Ваш стяг ніби простояв на ${fx.root} ${few(fx.root, 'хід', 'ходи', 'ходів')} довше. Якщо його немає, ви його ставите.`);
  if (fx.bid) say(`It is also an order: ${ORDER[fx.bid][0]}, for no Command.`, `А ще це наказ «${ORDER[fx.bid][1]}», і Авторитету він не коштує.`);
  if (fx.void) say('The foe forgets the move it has announced and does not strike this turn.', 'Ворог забуває прийом, який оголосив, і цього ходу не б\'є.');
  if (fx.fits) say('It fits any step of a plan.', 'Пасує до будь-якого кроку плану.');
  if (fx.recall) say(`Takes back ${turnsEn(fx.recall)}, for no Sand.`, `Відмотує ${fx.recall} ${few(fx.recall, 'хід', 'ходи', 'ходів')}, і Піску на це не йде.`);
  if (fx.credit) say('It also borrows a turn: you act once more, and owe one turn more.', 'А ще позичає хід: ви дієте ще раз і винні на один хід більше.');
  if (fx.settle) say(`Then ${fx.settle === 1 ? 'one turn that you owe is' : `${fx.settle} turns that you owe are`} paid off.`, `Потім ${fx.settle === 1 ? 'один винний хід' : `${fx.settle} винні ходи`} сплачено.`);
  if (fx.omen) say(`As an omen it hits ${pc(fx.omen)} harder.`, `Як прикмета б'є на ${pc(fx.omen)} сильніше.`);
  if (fx.draw) say(`You draw ${fx.draw === 1 ? 'one more card' : `${fx.draw} more cards`} at once.`, `Ви одразу берете ще ${fx.draw === 1 ? 'одну карту' : `${fx.draw} ${few(fx.draw, 'карту', 'карти', 'карт')}`}.`);
  if (fx.plain) say('You have this card only while your deck is thin.', 'Ця карта у вас лише доти, доки колода тонка.');
  if (fx.out) say(`+${pc(fx.out)} while you are out of your body.`, `+${pc(fx.out)}, поки ви поза своїм тілом.`);
  if (fx.toll) say(`+${pc(fx.toll)} for each ${res[0]} on the foe.`, `+${pc(fx.toll)} за кожну Монету на ворогові.`);
  if (fx.gone) say(`Up to +${pc(fx.gone)}, the more health your body has lost.`, `До +${pc(fx.gone)}: що більше здоров'я втратило ваше тіло, то сильніше.`);
  if (fx.snuff) say(`If you have more than one candle, one goes out for it: +${pc(fx.snuff)}.`, `Якщо у вас більше ніж одна свічка, одна з них гасне: +${pc(fx.snuff)}.`);
  if (fx.wick) say(fx.wick === 1 ? 'Lights one of your candles again.' : `Lights ${fx.wick} of your candles again.`, fx.wick === 1 ? 'Знову запалює одну вашу свічку.' : `Знову запалює ваші свічки: ${fx.wick}.`);
  if (fx.coin) say(`Leaves ${fx.coin === 1 ? 'a Coin' : `${fx.coin} Coins`} on the foe.`, `Лишає на ворогові ${fx.coin === 1 ? 'Монету' : `${fx.coin} ${few(fx.coin, 'Монету', 'Монети', 'Монет')}`}.`);
  if (fx.breath) say(`+${fx.breath} Breath.`, `+${fx.breath} Подиху.`);
  if (fx.low) say(`+${pc(fx.low)} at low tide.`, `+${pc(fx.low)}, поки відплив.`);
  if (fx.high) say(`+${pc(fx.high)} at high tide.`, `+${pc(fx.high)}, поки приплив.`);
  if (fx.swell) say(`+${fx.swell} ${res[0]}.`, `+${fx.swell} ${res[1]}.`);
  if (fx.lune) say(`+${fx.lune} Moon.`, `+${fx.lune} до Місяця.`);
  if (fx.find) say('The sea leaves something more on the beach, whatever the tide is.', 'Море лишає на березі ще щось, хоч би яка була вода.');
  if (fx.ebbs) say('Then the tide turns.', 'Потім вода повертає: приплив стає відпливом або навпаки.');
  if (fx.slip) say('Then you step out of your body, if a candle burns.', 'Потім ви виходите з тіла, якщо горить хоч одна свічка.');
  if (fx.sure) say(`+${fx.sure} ${res[0]}.`, `+${fx.sure} ${res[1]}.`);
  if (fx.sand) say(`+${fx.sand} ${res[0]}.`, `+${fx.sand} ${res[1]}.`);
  if (fx.cmd) say(`+${fx.cmd} ${res[0]}.`, `+${fx.cmd} ${res[1]}.`);
  if (fx.wake) say(`+${fx.wake} ${res[0]} for the one inside.`, `+${fx.wake} ${res[1]} душі всередині.`);
  if (fx.change) say('Then you change places.', 'Потім ви міняєтеся місцями.');
  if (fx.absolve) say('Ends your Shame, and every oath you broke in this fight can be sworn again.', 'Знімає з вас Ганьбу, і кожну порушену в цьому бою клятву можна скласти знову.');
  if (fx.steam) say(`+${fx.steam} ${res[0]}.`, `+${fx.steam} ${res[1]}.`);
  if (fx.cool) say(`-${fx.cool} ${res[0]}.`, `-${fx.cool} ${res[1]}.`);
  if (fx.burst) say('The boiler bursts at once, whatever the dial says.', 'Котел вибухає негайно, що б не показував циферблат.');
  if (fx.feed) say(`+${fx.feed} ${res[0]}.`, `+${fx.feed} ${res[1]}.`);
  if (fx.hold) say('It ends your turn.', 'Це завершує ваш хід.');
  return [`${fe} ${e.join(' ')}`.trim(), `${fu} ${u.join(' ')}`.trim()];
}

const COLS = ['id', 'class', 'name', 'description', 'min_level', 'cooldown', 'sort', 'scope', 'subclass', 'kind', 'mana', 'unlock_gold', 'tome', 'mult', 'hits', 'crit', 'stun', 'heal_pct', 'mana_pct',
  'weak_pct', 'weak_turns', 'exec_below', 'exec_mult', 'dot_pct', 'dot_turns', 'guard', 'drain_pct', 'shield_pct', 'skill_points', 'dmg_type', 'summon', 'party', 'buff_k', 'buff_add', 'buff_turns', 'role', 'fx'];
export const SKILL_COLS = COLS.join(', ');
/** One row of `skills`. o: { id, cls, scope, sub, role, sort, lvl, mana, cd, gold, points, tome } */
export function skillRow(sk, o, res) {
  const [name, , kind, dt, , , f] = sk, b = f.buff ?? [null, 0, 0], w = f.weak ?? [0, 0], d = f.dot ?? [0, 0];
  const v = [q(o.id), q(o.cls), q(name), q(describe(sk, res)[0]), o.lvl, o.cd, o.sort, q(o.scope), q(o.sub ?? null), q(kind), o.mana, o.gold, !!o.tome, f.mult ?? 0, f.hits ?? 1, !!f.crit, !!f.stun,
    f.heal ?? 0, f.mana ?? 0, w[0], w[1], f.exec ?? 0, f.emult ?? 0, d[0], d[1], !!f.guard, f.drain ?? 0, f.shield ?? 0, o.points, q(dt), q(f.summon?.[0] ?? null), !!f.party, q(b[0]), b[1], b[2], q(o.role ?? null), js(f.fx ?? {})];
  return `(${v.join(', ')})`;
}
export const upsert = (table, cols, rows, key, keep = []) => {
  const c = cols.split(', ');
  return `insert into public.${table} (${cols}) values\n${rows.join(',\n')}\non conflict (${key}) do update set ${c.filter((x) => !key.split(', ').includes(x) && !keep.includes(x)).map((x) => `${x} = excluded.${x}`).join(', ')};`;
};

// ---- the tree of a subclass (the same shape as the sixteen of v0.34.9, scripts/branchtrees/build.mjs)
export const CROWN_AT = [[-1010, -40], [-590, -640], [0, -850], [590, -640], [1010, -40]];
const R = 150;
const bough = (i) => {
  const [x, y] = CROWN_AT[i];
  return [[Math.sign(x) * 34, 400], [x * 0.18, 180 + Math.abs(i - 2) * 60], [x * 0.8, y + 205 + 330 - (Math.abs(i - 2) === 2 ? 120 : 0)], [x, y + 154]];
};
const on = (p, t) => { const u = 1 - t; return [0, 1].map((k) => u * u * u * p[0][k] + 3 * u * u * t * p[1][k] + 3 * u * t * t * p[2][k] + t * t * t * p[3][k]); };
const scaled = (fx, k) => Object.fromEntries(Object.entries(fx).map(([e, v]) => [e, r3(v * k)]));
const plus = (...l) => l.reduce((o, fx) => { for (const [k, v] of Object.entries(fx)) o[k] = r3((o[k] ?? 0) + v); return o; }, {});
// what a crown gives for its two leading effects: [the named node of level 20, a small node, the named node of level 50, the keystone]
const V = {
  atk_pct: [0.10, 0.04, 0.06, 0.15], skill_pct: [0.15, 0.06, 0.08, 0.20], hp_pct: [0.20, 0.06, 0.08, 0.20], def_pct: [0.14, 0.05, 0.08, 0.15], res_all: [0.12, 0.048, 0.08, 0.12],
  lifesteal: [0.05, 0.02, 0.04, 0.09], pet: [0.30, 0.09, 0.12, 0.35], crit: [0.06, 0.024, 0.04, 0.08], crit_dmg: [0.35, 0.12, 0.14, 0.35], weaken: [0.12, 0.048, 0.08, 0.16],
  heal_power: [0.20, 0.08, 0.16, 0.30], thorns: [0.35, 0.13, 0.28, 0.5], pen: [0.10, 0.035, 0.06, 0.10], spen: [0.08, 0.03, 0.05, 0.09], dodge: [0.06, 0.024, 0.04, 0.08], double_strike: [0.12, 0.045, 0.08, 0.15],
};
const DEFAULT_LESSON = 'The first things you learned are still the truest.', DEFAULT_LEGACY = 'Your name is said in the halls where you trained.';

/** Every node of a subclass tree. T = { role, name, first: general mastery id at the trunk, lead: effect, fork, combo, curse, m10, m15, m25 }. */
export function buildTree(T, specs, mast, graft) {
  const out = [], b = (s) => `b_${T.role}_${s}`;
  let sort = 0;
  const put = (id, kind, name, fx, flavor, lvl, x, y, links, o = {}) => {
    out.push({ id, sort: sort++, tier: 1, class: 'branch', kind, name, fx, flavor: flavor ?? null, req_level: lvl, x: Math.round(x), y: Math.round(y), links, branch: T.name, req_role: T.role, ...o });
    return id;
  };
  const main = scaled(mast[T.first].effects, 0.5), small = { hp_pct: 0.04, [T.lead]: 0.03 };
  const masteryNode = (id, x, y, links, lvl) => put(b(id), T.dark === id ? 'curse' : 'notable', mast[id].name, scaled(mast[id].effects, 0.5), null, lvl, x, y, links, { mastery: id });
  put(b('root'), 'start', T.name, {}, T.blurb, 10, 0, 905, []);
  put(b('t1'), 'minor', T.name, small, null, 10, 0, 745, [b('root')]);
  put(b('t2'), 'notable', mast[T.first].name, main, null, 10, 0, 625, [b('t1')], { mastery: T.first });
  const [n1, f1, w1, n2, f2, w2] = T.fork;
  put(b('fork_a'), 'fork', n1[0], f1, w1[0], 12, -33, 475, [b('t2')], { fork: b('fork') });
  put(b('fork_b'), 'fork', n2[0], f2, w2[0], 12, 33, 475, [b('t2')], { fork: b('fork') });
  const top = put(b('fork'), 'minor', T.name, { res_all: 0.02, [T.lead]: 0.04 }, null, 10, 0, 335, [b('t2'), b('fork_a'), b('fork_b')]);
  masteryNode(T.m10, -350, 635, [b('t1')], 10);
  masteryNode(T.m15, 355, 530, [b('t2')], 15);
  masteryNode(T.m25, -355, 390, [b('t2')], 25);
  put(b('graft'), 'graft', graft[0], {}, graft[2], 45, 350, 370, [b('t2')], { rule: graft[1] });
  put(b('d1'), 'minor', 'Deep Root', small, null, 40, 0, 1090, [b('root')]);
  put(b('d2'), 'notable', 'Old Lessons', scaled(main, 0.8), DEFAULT_LESSON, 44, -270, 1190, [b('d1')]);
  put(b('d3'), 'minor', "Veteran's Way", small, null, 48, -450, 1262, [b('d2')]);
  put(b('d4'), 'notable', "Master's Legacy", main, DEFAULT_LEGACY, 55, -640, 1300, [b('d3')]);
  put(b('combo'), 'combo', T.combo[0][0], T.combo[1], T.combo[2][0], 40, 270, 1190, [b('d1')]);
  put(b('curse'), 'curse', T.curse[0][0], T.curse[1], T.curse[2][0], 50, 620, 1290, [b('combo')]);
  specs.forEach((s, i) => {
    const C = s.crown, [x, y] = CROWN_AT[i], bo = bough(i), [m, n] = s.lead, id = s.id, cap = `${id}_cap`;
    for (const e of [m, n]) if (!V[e]) throw new Error(`${id}: no crown values for ${e}`);
    const own = { branch: s.name[0], subclass_id: id, req_subclass: id };
    const say = (k, kind, name, fx, flavor, lvl, [px, py], links, o = {}) => put(k, kind, name, fx, flavor, lvl, px, py, links, { ...own, ...o });
    const pt = (j) => { const a = ((90 + j * 45) * Math.PI) / 180; return [x + Math.cos(a) * R, y + Math.sin(a) * R]; };
    const F = on(bo, 0.48), N = on(bo, 0.77), ring = { ring: cap }, [ma, mb] = s.masteries.map((z) => `m_${slug(z[0])}`);
    say(`${id}_fork_a`, 'fork', C.fork[0][0], C.fork[1], null, 20, [F[0] - 33, F[1]], [top], { fork: `${id}_fork` });
    say(`${id}_fork_b`, 'fork', C.fork[2][0], C.fork[3], null, 20, [F[0] + 33, F[1]], [top], { fork: `${id}_fork` });
    say(`${id}_n0`, 'minor', s.name[0], { hp_pct: 0.03, res_all: 0.01 }, null, 20, N, [top, `${id}_fork_a`, `${id}_fork_b`]);
    say(`${id}_k0`, 'notable', s.name[0], { [m]: V[m][0] }, null, 20, pt(0), [`${id}_n0`], ring);
    say(`${id}_n1`, 'minor', s.name[0], { [m]: r3(V[m][0] / 4) }, null, 22, pt(1), [`${id}_k0`], ring);
    say(`${id}_m1`, 'notable', mast[ma].name, scaled(mast[ma].effects, 0.5), null, 20, pt(2), [`${id}_n1`], { ...ring, mastery: ma });
    say(`${id}_x1`, 'minor', 'Seasoned', { [m]: V[m][1] }, null, 28, pt(3), [`${id}_m1`], ring);
    say(`${id}_grow`, 'grow', C.grow[0][0], C.grow[1], C.grow[5][0], 30, pt(4), [`${id}_x1`], { ...ring, grow: { deed: C.grow[2], goal: C.grow[3], steps: C.grow[4] } });
    say(`${id}_x2`, 'minor', 'Tempered', { [n]: V[n][1] }, null, 32, pt(5), [`${id}_grow`], ring);
    say(`${id}_m2`, 'notable', mast[mb].name, scaled(mast[mb].effects, 0.5), null, 25, pt(6), [`${id}_x2`], { ...ring, mastery: mb });
    say(`${id}_n2`, 'minor', s.name[0], { [n]: r3(V[n][3] / 4) }, null, 25, pt(7), [`${id}_m2`, `${id}_k0`], ring);
    say(cap, 'keystone', C.cap[0], { [n]: V[n][3] }, s.capLine ?? null, 35, [x, y], [`${id}_k0`, `${id}_grow`], { ring_fx: C.ring, ring_n: 8 });
    say(`${id}_x3`, 'notable', C.high[0][0], plus({ [m]: V[m][2] }, { [n]: V[n][2] }), C.high[1][0], 50, [x, y - 268], [`${id}_grow`]);
    say(`${id}_x4`, 'minor', 'Honed', { [m]: V[m][1] }, null, 55, [x - 66, y - 352], [`${id}_x3`]);
    say(`${id}_x5`, 'minor', 'Unyielding', { [n]: V[n][1] }, null, 60, [x + 66, y - 352], [`${id}_x3`]);
    say(`${id}_x6`, 'keystone', C.last[0][0], plus({ [n]: r3(V[n][3] * 0.75) }, C.last[1]), C.last[2][0], 65, [x, y - 442], [`${id}_x4`, `${id}_x5`]);
  });
  const ids = new Set(out.map((p) => p.id));
  if (ids.size !== out.length) throw new Error(`${T.role}: two nodes share an id`);
  for (const p of out) for (const l of p.links) if (!ids.has(l)) throw new Error(`${p.id} -> ${l}`);
  return out;
}
export const perkRow = (p) => `(${[q(p.id), q(p.subclass_id ?? null), p.tier, p.sort, q(p.name), q(p.flavor), q('multi'), 0, 1, q('branch'), q(p.branch), q(p.kind), p.x, p.y, arr(p.links), q(p.req_subclass ?? null), p.req_level,
  q(p.rule ?? null), q(p.req_role), js(p.fx), q(p.mastery ?? null), q(p.ring ?? null), js(p.ring_fx), p.ring_n ?? 'null', q(p.fork ?? null), js(p.grow)].join(', ')})`;
export const PERK_COLS = 'id, subclass_id, tier, sort, name, flavor, effect, per_rank, max_rank, class, branch, kind, x, y, links, req_subclass, req_level, rule, req_role, fx, mastery, ring, ring_fx, ring_n, fork, grow';
