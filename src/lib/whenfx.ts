// v0.34.7: effects that need a moment. Their keys have two halves, "condition:effect" (night:dmg, combo:mana ...), and they
// stand beside the plain effects of a node, a full circle, a curse or an item. The server adds them up in when_map().
import { __t, trObj } from './i18n/index.svelte';

export type WhenEffect = `${string}:${string}`;
export const isWhen = (k: string): k is WhenEffect => k.includes(':');

const pct = (v: number) => `${Math.round(v * 1000) / 10}%`;

/** When your blows are stronger. */
function dealt(c: string): string {
  switch (c) {
    case 'hi': return __t('to foes above 70% health');
    case 'lo': return __t('to foes under 30% health');
    case 'night': return __t('at night');
    case 'day': return __t('by day');
    case 'solo': return __t('while you fight alone');
    case 'ally': return __t('for each ally beside you, up to 4');
    case 'hurt': return __t('while you are under 35% health');
    case 'full': return __t('while you are above 95% health');
    case 'undead': return __t('to undead and spirits');
    case 'broke': return __t('to foes whose Poise is broken');
    case 'state': return __t('to foes that carry a combo state');
    case 'early': return __t('in the first 2 turns of a fight');
    case 'late': return __t('from turn 8 of a fight on');
    case 'far': return __t('from 3 steps away or more');
    case 'near': return __t('to foes right in front of you');
    case 'weak': return __t('to weakened foes');
    case 'shield': return __t('while a shield covers you');
    case 'dot': return __t('to foes that bleed, burn or are poisoned');
    case 'plain': return __t('with everything that is not a combo');
    case 'fifth': return __t('with every fifth hit');
    case 'stun': return __t('to stunned foes');
    case 'pet': return __t('while a creature fights for you');
    case 'bless': return __t('while a boon of a skill is on you');
    case 'song': return __t('while your song plays');
    case 'ramp': return __t('for every turn the fight has lasted, up to 8');
    case 'swing': return __t('with plain attacks');
    case 'evade': return __t('with the next hit after you dodge or block');
    default: return '';
  }
}
/** When you are hit more or less hard. */
function taken(c: string): string {
  switch (c) {
    case 'hi': return __t('from foes above 70% health');
    case 'lo': return __t('from foes under 30% health');
    case 'broke': return __t('from foes whose Poise is broken');
    case 'state': return __t('from foes that carry a combo state');
    case 'far': return __t('from 3 steps away or more');
    case 'near': return __t('from foes right in front of you');
    case 'weak': return __t('from weakened foes');
    case 'dot': return __t('from foes that bleed, burn or are poisoned');
    case 'first': return __t('from the first blow that lands on you');
    case 'stun': return __t('from stunned foes');
    default: return dealt(c);
  }
}

/** "+15% damage to foes above 70% health" for hi:dmg 0.15. */
const EL_WITH: Record<string, string> = trObj({ fire: 'with fire', frost: 'with frost', lightning: 'with lightning', poison: 'with poison', shadow: 'with shadow', arcane: 'with arcane power' });
const elWith = (e: string) => EL_WITH[e] ?? e;
export function describeWhen(key: string, v: number): string {
  const [c, e] = key.split(':');
  const n = pct(Math.abs(v));
  if (key === 'combo:dmg') return v < 0 ? __t('−{0} combo damage', [n]) : __t('+{0} combo damage', [n]);
  if (e === 'dmg') {
    if (c === 'any') return v < 0 ? __t('−{0} damage of every kind', [n]) : __t('+{0} damage of every kind', [n]);
    return v < 0 ? __t('−{0} damage {1}', [n, dealt(c)]) : __t('+{0} damage {1}', [n, dealt(c)]);
  }
  if (e === 'taken') {
    if (c === 'any') return v < 0 ? __t('you take {0} less damage', [n]) : __t('you take {0} more damage', [n]);
    return v < 0 ? __t('you take {0} less damage {1}', [n, taken(c)]) : __t('you take {0} more damage {1}', [n, taken(c)]);
  }
  if (c === 'strike') return __t('every blow also strikes {1} for {0} of its damage', [n, elWith(e)]);   // v0.44.6: hearts
  const w = Math.round(v), x = Math.round(v * 100) / 100;
  switch (key) {
    // v0.34.9: moments
    case 'crit:heal': return __t('your first critical hit of a turn heals you for {0} of your max HP', [n]);
    case 'crit:mana': return __t('your first critical hit of a turn gives back {0} of your mana', [n]);
    case 'crit:shield': return __t('your first critical hit of a turn shields you for {0} of your max HP', [n]);
    case 'evade:heal': return __t('once a turn, a dodge or a block heals you for {0} of your max HP', [n]);
    case 'evade:mana': return __t('once a turn, a dodge or a block gives back {0} of your mana', [n]);
    case 'evade:shield': return __t('once a turn, a dodge or a block shields you for {0} of your max HP', [n]);
    case 'kill:shield': return __t('every foe you kill shields you for {0} of your max HP', [n]);
    case 'kill:cds': return __t('every foe you kill makes your skills ready {0} turns sooner', [w]);
    case 'low:shield': return __t('once a fight, when you fall under 35% health, a shield of {0} of your max HP closes around you', [n]);
    case 'turn:shield': return __t('every turn begins with a shield of {0} of your max HP', [n]);
    // v0.34.9: what your skills do
    case 'dot:power': return __t('bleeding, burning and poison from your skills are {0} stronger', [n]);
    case 'dot:turns': return __t('bleeding, burning and poison from your skills last {0} turns longer', [w]);
    case 'dot:burst': return __t('bleeding, burning and poison from your skills land at once with the blow, at {0} of their full damage', [n]);
    case 'summon:turns': return __t('creatures you call stay {0} turns longer', [w]);
    case 'weak:turns': return __t('foes stay weakened {0} turns longer', [w]);
    case 'stun:weak': return __t('skills that stun also weaken the foe by {0} for 2 turns', [n]);
    case 'buff:turns': return __t('boons of your skills last {0} turns longer', [w]);
    case 'heal:shield': return __t('skills that heal also give a shield of {0} of that healing', [n]);
    case 'shield:heal': return __t('skills that shield also heal you for {0} of that shield', [n]);
    case 'drain:more': return __t('skills that drain health give back {0} more', [n]);
    case 'cost:less': return __t('skills cost {0} less mana', [n]);
    case 'exec:from': return __t('executions work on foes with {0} more health left', [n]);
    case 'exec:dmg': return __t('+{0} damage with executions', [n]);
    case 'multi:dmg': return __t('+{0} damage with skills that hit more than once', [n]);
    case 'single:dmg': return __t('+{0} damage with skills that hit once', [n]);
    case 'long:dmg': return __t('+{0} damage with skills that rest 7 turns or more', [n]);
    case 'short:dmg': return __t('+{0} damage with skills that rest 5 turns or less', [n]);
    case 'skill:free': return __t('each skill has a {0} chance to cost no mana', [n]);
    case 'skill:again': return __t('each skill has a {0} chance to be ready again at once', [n]);
    // v0.34.9: the fork in the trunk of each subclass tree
    case 'grit:cap': return __t('you can hold {0} more Grit', [w]);
    case 'grit:keep': return __t('when you unleash your Grit, {0} of it stays', [w]);
    case 'momentum:hold': return __t('a heavy blow takes only half of your Momentum');
    case 'momentum:per': return __t('each Momentum adds {0} more damage', [n]);
    case 'react:triad': return __t('a third element in a row makes the reaction {0} stronger', [n]);
    case 'react:same': return __t('+{0} damage when you cast the same element again', [n]);
    case 'hex:cap': return __t('a foe can carry {0} more Hex', [w]);
    case 'hex:keep': return __t('when an execution burns your Hex, {0} of it stays', [w]);
    case 'aim:hold': return __t('blows no longer take your Aim');
    case 'aim:cap': return __t('you can hold {0} more Aim', [w]);
    case 'opening:start': return __t('you start every fight with {0} Openings', [w]);
    case 'opening:per': return __t('hits through an Opening are {0} harder', [n]);
    case 'grace:spare': return __t('Grace turns {0} more of your spare healing into a shield', [n]);
    case 'grace:strike': return __t('Atonement strikes for {0}x more of your spell attack', [x]);
    case 'zeal:need': return __t('Zeal bursts {0} sooner', [w]);
    case 'zeal:burst': return __t('the Purge strikes for {0}x more of your spell power', [x]);
    case 'chi:cap': return __t('you can hold {0} more Chi', [w]);
    case 'chi:keep': return __t('when you pour out your Chi, {0} of it stays', [w]);
    case 'harmony:rise': return __t('each change between attack and support in a row makes harmony {0} stronger, up to 3 times', [n]);
    case 'harmony:sup': return __t('support in harmony is {0} stronger', [n]);
    case 'bone:cap': return __t('you can keep {0} more raised dead', [w]);
    case 'bone:soul': return __t('each soul makes the dead you raise {0} stronger', [n]);
    case 'blight:cap': return __t('blight can stack {0} times more', [w]);
    case 'blight:turns': return __t('blight lasts {0} turns longer', [w]);
    case 'shape:lock': return __t('you can shift again {0} turn sooner', [w]);
    case 'shape:heal': return __t('every shift heals you for {0} of your max HP', [n]);
    case 'shape:power': return __t('+{0} damage as a bear or a wolf', [n]);
    case 'tree:walk': return __t('as a tree your physical blows keep their full strength, and you can leave the shape at once');
    case 'tree:deep': return __t('as a tree you heal {0} more of your max HP each turn', [n]);
    case 'song:cap': return __t('your crescendo can rise {0} steps higher', [w]);
    case 'song:encore': return __t('a finale no longer ends your song, it only starts the crescendo again');
    case 'trick:charm': return __t('your songs charm the foe with a {0} higher chance', [n]);
    case 'trick:pulse': return __t('your songs are {0} stronger', [n]);
    // v0.35.0: the Mimic
    case 'echo:dmg': return __t('your Echoes are {0} stronger', [n]);
    case 'clash:heal': return __t('every clash heals you for {0} of your max HP', [n]);
    case 'clash:mana': return __t('every clash gives back {0} of your mana', [n]);
    case 'clash:shield': return __t('every clash shields you for {0} of your max HP', [n]);
    case 'hunger:cap': return __t('you can hold {0} more Hunger', [w]);
    case 'hunger:keep': return __t('when an Echo eats your Hunger, {0} of it stays', [w]);
    case 'likeness:need': return __t('full Likeness comes {0} sooner', [w]);
    case 'likeness:copy': return __t('a perfect copy is {0} stronger still', [n]);
    // v0.35.2: the Oathsworn
    case 'oath:pow': return __t('every Weight adds {0} more damage', [n]);
    case 'oath:start': return __t('your first oath starts with {0} Weight', [w]);
    case 'oath:two': return __t('you can be under two oaths at once: their seals add up, and what breaks one breaks both', []);
    case 'oath:calm': return __t('every Weight takes {0} more off the blows against you', [n]);
    case 'oath:mend': return __t('every turn you keep your oath heals {0} of your max HP', [n]);
    case 'oath:break': return __t('an oath you break hits {0} harder', [n]);
    case 'oath:keep': return __t('after you break an oath on purpose, {0} Weight stays for the next one', [w]);
    case 'oath:cover': return __t('an oath you break on purpose gives a shield of {0} of your max HP for each Weight', [n]);
    case 'oath:pain': return __t('an oath broken by accident hurts you {0} less', [n]);
    case 'forbid:pow': return __t('your forbidden moves cost the foe {0} more', [n]);
    // v0.35.3: the Twinsoul
    case 'soul:day': return __t('the Day hits {0} harder', [n]);
    case 'soul:night': return __t('the Night takes {0} less damage', [n]);
    case 'soul:rest': return __t('the one inside heals {0} of max HP more every turn', [n]);
    case 'soul:fresh': return __t('every Rest adds {0} more to the first blow of the one who comes out', [n]);
    case 'soul:gift': return __t('what a soul leaves behind when it goes in is {0} larger', [n]);
    case 'soul:grudge': return __t('a Grudge that comes out hits {0} harder', [n]);
    case 'soul:alone': return __t('the last soul standing deals {0} more damage', [n]);
    case 'soul:start': return __t('the one inside starts a fight with {0} Rest or Grudge', [w]);
    case 'soul:both': return __t('{0} of what your skills heal goes to the one inside as well', [n]);
    case 'soul:side': return __t('Side by Side: +{0} turn', [w]);
    case 'soul:twin': return __t('when both of you strike, the other one hits {0} harder', [n]);
    case 'soul:last': return __t('when one falls, the other stands up with {0} of max HP more', [n]);
    // v0.35.4: the Marshal
    case 'order:start': return __t('you start a fight with {0} more Command', [w]);
    case 'order:strike': return __t('what Strike! calls for hits {0} harder', [n]);
    case 'order:shield': return __t('Shields up! gives a shield of {0} of max HP more', [n]);
    case 'order:focus': return __t('every hand under Focus! adds {0} more', [n]);
    case 'order:free': return __t('{0} chance that an order costs no Command', [n]);
    case 'order:held': return __t('{0} more damage for each Command you hold', [n]);
    case 'banner:dmg': return __t('your banner adds {0} more damage for each turn it has stood', [n]);
    case 'banner:guard': return __t('your banner takes {0} more off the blows for each turn it has stood', [n]);
    case 'banner:charge': return __t('Charge! hits {0} harder', [n]);
    case 'plan:step': return __t('a step that comes true hits {0} harder still', [n]);
    case 'plan:end': return __t('the end of a plan is worth {0} more', [n]);
    case 'plan:command': return __t('a plan that comes true brings {0} more Command', [w]);
    case 'crew:dmg': return __t('soldiers who come with a skill hit {0} harder', [n]);
    // v0.35.5: the Hourkeeper
    case 'sand:start': return __t('you start a fight with {0} more Sand', [w]);
    case 'sand:cap': return __t('you can hold {0} more Sand', [w]);
    case 'sand:held': return __t('{0} more damage for each Sand you hold', [n]);
    case 'sand:gain': return __t('Sand comes {0} faster', [n]);
    case 'back:heal': return __t('a turn taken back returns {0} more of the health you lost', [n]);
    case 'back:shield': return __t('each turn you take back leaves a shield of {0} of your max HP', [n]);
    case 'back:dmg': return __t('{0} more of the damage you dealt in the turns you take back lands again', [n]);
    case 'back:turns': return __t('you remember {0} turn more', [w]);
    case 'back:party': return __t('each turn you take back heals your party for {0} of their max HP', [n]);
    case 'debt:dmg': return __t('each turn you owe adds {0} more damage', [n]);
    case 'debt:late': return __t('the foe waits {0} turn longer for a turn you owe', [w]);
    case 'debt:cheap': return __t('an owed turn costs {0} less Sand to pay off', [w]);
    case 'debt:heal': return __t('when a turn you owe is over, paid or taken, you heal {0} of your max HP', [n]);
    case 'debt:max': return __t('you can owe {0} turn more', [w]);
    case 'later:dmg': return __t('blows that land later hit {0} harder', [n]);
    // v0.35.6: the Augur
    case 'sure:start': return __t('you start a fight with {0} Certainty', [w]);
    case 'sure:cap': return __t('you can hold {0} more Certainty', [w]);
    case 'sure:dmg': return __t('each Certainty adds {0} more damage', [n]);
    case 'omen:dmg': return __t('an omen that comes true hits {0} harder', [n]);
    case 'omen:far': return __t('an omen for the turn after next is worth {0} more', [n]);
    case 'omen:count': return __t('{0} omen more can wait', [w]);
    case 'omen:heal': return __t('an omen that comes true heals you for {0} of your max HP', [n]);
    case 'omen:mana': return __t('an omen that comes true returns {0} of your max mana', [n]);
    case 'omen:shield': return __t('an omen that comes true raises a shield of {0} of your max HP', [n]);
    case 'omen:keep': return __t('a wrong omen costs you no Certainty');
    case 'omen:back': return __t('a wrong omen returns {0} of the mana of its card', [n]);
    case 'hand:size': return __t('you hold {0} card more', [w]);
    case 'hand:back': return __t('{0} chance that a card you play goes straight back into your hand', [n]);
    case 'deck:dmg': return __t('{0} more damage for each card in your deck after the fifth', [n]);
    case 'row:dmg': return __t('every row you close pays {0} more', [n]);
    case 'row:same': return __t('a row of one suit pays {0} more', [n]);
    case 'row:mix': return __t('a row of three suits pays {0} more', [n]);
    case 'row:pair': return __t('a row with a pair pays {0} more', [n]);
    case 'row:heal': return __t('a row you close heals you for {0} of your max HP', [n]);
    case 'row:shield': return __t('a row you close raises a shield of {0} of your max HP', [n]);
    case 'dice:dmg': return __t('skills with dice hit {0} harder', [n]);
    case 'dice:low': return __t('the lowest your dice can show is {0} higher', [n]);
    case 'toss:odds': return __t('you win the toss {0} more often', [n]);
    case 'toss:dmg': return __t('a won toss adds {0} more to your blows', [n]);
    // v0.35.9: the Unwritten
    case 'words:dmg': return __t('each Word of your sentence adds {0} more damage', [n]);
    case 'words:max': return __t('your sentence can be {0} Word longer', [w]);
    case 'words:start': return __t('you start a fight with {0} Word', [w]);
    case 'words:heal': return __t('a skill that finds what it reads heals {0} of your max HP', [n]);
    case 'read:dmg': return __t('skills you wrote hit {0} harder when they find what they read', [n]);
    case 'blank:dmg': return __t('skills you wrote hit {0} harder when there is nothing to read', [n]);
    case 'rewrite:soon': return __t('you can Rewrite {0} turn sooner', [w]);
    case 'great:dmg': return __t('each Word adds {0} more damage to a Great Work', [n]);
    case 'rhyme:dmg': return __t('a rhyme hits {0} harder still', [n]);
    case 'refrain:dmg': return __t('the Refrain is {0} stronger', [n]);
    case 'red:dmg': return __t('each Correction adds {0} more damage', [n]);
    case 'red:soft': return __t('each Correction makes the foe hit you {0} softer still', [n]);
    case 'red:max': return __t('{0} Correction more fits on the foe', [w]);
    case 'strike:dmg': return __t('Strike It Out hits for {0} of your attack more for each Correction', [n]);
    // v0.35.8: the Tidecaller
    case 'tide:low': return __t('at low tide your attacks and physical skills hit {0} harder still', [n]);
    case 'tide:high': return __t('at high tide your spells, healing and shields are {0} stronger still', [n]);
    case 'tide:calm': return __t('at high tide foes hit you {0} softer still', [n]);
    case 'tide:long': return __t('every tide lasts {0} turn longer', [w]);
    case 'tide:call': return __t('you can call the tide {0} turn sooner', [w]);
    case 'swell:cap': return __t('you can gather {0} Swell more', [w]);
    case 'swell:start': return __t('you start a fight with {0} Swell', [w]);
    case 'wave:dmg': return __t('every wave hits {0} harder', [n]);
    case 'ebb:heal': return __t('water that goes out heals {0} more of your max HP for each Swell', [n]);
    case 'beach:dmg': return __t('what you throw from the beach hits {0} harder', [n]);
    case 'beach:more': return __t('{0} thing more lies on the beach', [w]);
    case 'beach:heal': return __t('everything you take from the beach heals {0} of your max HP', [n]);
    case 'pocket:dmg': return __t('everything you have taken from the beach adds {0} more damage', [n]);
    case 'pocket:max': return __t('{0} thing more from the beach counts', [w]);
    case 'moon:dmg': return __t('each step of the Moon adds {0} more damage', [n]);
    case 'moon:start': return __t('you start a fight with {0} Moon', [w]);
    case 'moon:long': return __t('Spring Tide lasts {0} turn longer', [w]);
    // v0.35.7: the Deathless
    case 'ghost:max': return __t('you have {0} candle more', [w]);
    case 'ghost:dmg': return __t('out of your body you hit {0} harder still', [n]);
    case 'ghost:light': return __t('in your body a candle lights again {0} turn sooner', [w]);
    case 'ghost:rise': return __t('your body gets up with {0} more of its max HP', [n]);
    case 'ghost:heal': return __t('every turn that you end out of your body heals it for {0} of its max HP', [n]);
    case 'ghost:shield': return __t('every turn that you end out of your body raises a shield of {0} of your max HP', [n]);
    case 'ghost:mana': return __t('every turn that you end out of your body returns {0} of your max mana', [n]);
    case 'breath:start': return __t('you start a fight with {0} Breath', [w]);
    case 'breath:gain': return __t('you gain {0} more Breath', [n]);
    case 'scar:dmg': return __t('each scar adds {0} more damage', [n]);
    case 'scar:max': return __t('{0} scar more counts', [w]);
    case 'tear:dmg': return __t('Tear Loose hits {0} harder', [n]);
    case 'coin:start': return __t('your foe starts a fight with {0} of your Coins on it', [w]);
    case 'coin:cap': return __t('a foe can carry {0} Coin more', [w]);
    case 'coin:dmg': return __t('each Coin on the foe adds {0} more damage', [n]);
    case 'coin:toll': return __t('the Coins you collect hit {0} harder', [n]);
    case 'coin:heal': return __t('each Coin you collect heals {0} more of your max HP', [n]);
    // v0.35.1: the Artificer
    case 'press:cap': return __t('the boiler holds {0} more Pressure before it bursts', [w]);
    case 'press:keep': return __t('after you let the steam out, {0} Pressure stays', [w]);
    case 'press:burst': return __t('a bursting boiler hits the foe {0} harder', [n]);
    case 'press:safe': return __t('a bursting boiler hurts you {0} less', [n]);
    case 'mach:pow': return __t('your machines are {0} stronger', [n]);
    case 'mach:parts': return __t('a machine can have {0} more parts', [w]);
    case 'mach:count': return __t('{0} more machine can stand at once', [w]);
    case 'mach:scrap': return __t('blown up, your machines do {0} more damage', [n]);
    case 'vial:cap': return __t('you carry {0} more vial of every reagent', [w]);
    case 'vial:free': return __t('a mixture has a {0} chance to use no vials', [n]);
    case 'mix:pow': return __t('your mixtures are {0} stronger', [n]);
    case 'start:shield': return __t('you start every fight behind a shield of {0} of your max HP', [n]);
    case 'start:mana': return __t('you start every fight with {0} more of your mana', [n]);
    case 'start:mark': return __t('your foe starts every fight Off balance, ready for a combo');
    case 'combo:heal': return __t('every combo heals you for {0} of your max HP', [n]);
    case 'combo:mana': return __t('every combo gives back {0} of your mana', [n]);
    case 'combo:shield': return __t('every combo shields you for {0} of your max HP', [n]);
    case 'combo:crack': return v < 1 ? __t('every combo has a {0} chance to take 1 more Poise', [n]) : __t('every combo takes {0} more Poise from the foe', [Math.round(v)]);
    case 'combo:keep': return __t('the first combo of a fight leaves its state on the foe, so you can cash it in again');
    case 'state:turns': return __t('states you open last {0} turn longer', [Math.round(v)]);
    case 'broke:turns': return __t('foes with broken Poise stay broken {0} turn longer', [Math.round(v)]);
    case 'broke:heal': return __t('when you break a foe\'s Poise, you heal {0} of your max HP', [n]);
    case 'broke:mana': return __t('when you break a foe\'s Poise, you get back {0} of your mana', [n]);
    case 'broke:cds': return __t('when you break a foe\'s Poise, your skills are ready again {0} turns sooner', [Math.round(v)]);
    case 'save:once': return __t('once a fight, a killing blow leaves you standing with {0} of your max HP', [n]);
    case 'ans:shield': return __t('your answer also shields you for {0} of your max HP', [n]);
    case 'ans:pow': return v < 0 ? __t('your answer is {0} weaker', [n]) : __t('your answer is {0} stronger', [n]);
    case 'ans:rest': return __t('your answer is ready again {0} turn sooner', [Math.round(v)]);
    case 'ans:two': return __t('your answer can fire twice before it has to rest');
    case 'skill:hp': return __t('every skill also costs {0} of your max HP', [n]);
    case 'kill:heal': return __t('every foe you kill heals you for {0} of your max HP', [n]);
    case 'kill:mana': return __t('every foe you kill gives back {0} of your mana', [n]);
    default: return key;
  }
}

/** Is it a drawback? (More damage taken is bad, less is good; a health price is always bad.) */
export const whenBad = (key: string, v: number): boolean => key === 'skill:hp' || (key.endsWith(':taken') ? v > 0 : v < 0);

const GLYPH: Record<string, string> = { night: '☾', day: '☀', combo: '∞', plain: '✧', ans: '⛨', start: '➶', kill: '☠', broke: '✸', state: '◌', skill: '♥', ally: '✿', solo: '♙', fifth: '♪', first: '⛨', save: '✚',
  stun: '✸', pet: '♞', summon: '♞', bless: '✦', buff: '✦', song: '♪', trick: '♪', ramp: '⌛', long: '⌛', short: '➶', evade: '≈', crit: '✸', low: '⛨', turn: '⛨', shield: '⛨', dot: '☣', blight: '☣', weak: '▽',
  heal: '✚', drain: '♥', cost: '◆', exec: '☠', shape: '♞', tree: '✿', bone: '☠', hex: '☠', harmony: '☯', chi: '☯', echo: '◎', clash: '✸', hunger: '☠', likeness: '◐', press: '⚙', mach: '⚙', vial: '⚗', mix: '⚗', oath: '⚖', forbid: '✋', soul: '◐', order: '⚑', banner: '⚑', plan: '✎', crew: '⚔', sand: '⧗', back: '↶', debt: '⌛', later: '⧗', sure: '◉', omen: '☽', tide: '≋', swell: '≋', wave: '≋', ebb: '≋', beach: '⚓', pocket: '⚓', moon: '☾', hand: '❏', deck: '❏', row: '❖', dice: '⚄', toss: '◎', ghost: '♨', breath: '≋', scar: '✖', tear: '✦', coin: '◍' };
export const whenGlyph = (key: string): string => GLYPH[key.split(':')[0]] ?? (key.endsWith(':taken') ? '⛨' : '⚔');
