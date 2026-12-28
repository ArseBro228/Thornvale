// v0.11.5: a skill's numbers, worded the same everywhere (Skills tab, fight menu, trainers).
// Mirrors battle_use_skill_core / battle_hit: damage = attack x mult x power per hit (+-15%),
// power = magic power (magic) or 1 + 0.5% per Intellect (other skills); a stun makes the monster
// miss its next attack (1 turn); cooldown N means N turns before it is ready again.
import { __t } from './i18n/index.svelte';
import { DMG_INFO, type DmgType, type MyState, type Skill } from './types';

export interface SkillFact {
  /** short label, e.g. "Damage" */
  k: string;
  /** the value, e.g. "180% of attack (≈ 240)" */
  v: string;
  /** for styling: dmg, stun, cd, mana, heal, debuff, buff */
  tone: string;
}

const pct = (x: number) => `${Math.round(x * 1000) / 10}%`;

/** Skills of a specialization carry its id and no class: whose they are, once the list of subclasses is here. */
const specClass: Record<string, string> = {};
export function knowSpecs(list: { id: string; class: string }[]): void {
  for (const x of list) specClass[x.id] = x.class;
}
const classOf = (s: Skill): string | null => s.class ?? specClass[s.subclass ?? ''] ?? null;

/** Roughly what one 100% hit of this skill does for the hero now (before armor and resistances). */
export function skillPower(s: Skill, me: MyState | null | undefined): number | null {
  if (!me?.stats) return null;
  const atk = me.stats.atk;
  // v0.13.6: magic skills strike with spell attack (magic_power is its ratio to attack, gear spell bonus
  // included); skill tree bonuses to skill and spell damage add up to at most +100%.
  const sk = Math.min(1, me.perk_effects?.skill_pct ?? 0), sp = Math.min(1, me.perk_effects?.spell_pct ?? 0);
  const amp = 1 + Math.min(1, s.kind === 'magic' ? sk + sp : sk);
  const pw = s.kind === 'magic' ? (me.magic_power ?? 1) : 1;
  return atk * pw * amp;
}

/** How much harder a Siegewright's machines hit than those of other Artificers: 1 + `mach_siege` of combat_tune (mach_x of 0353, 0351). */
export const SIEGE_MACHINES = 2.5;

export function skillFacts(s: Skill, me?: MyState | null): SkillFact[] {
  const out: SkillFact[] = [];
  if (s.fx && 'ink' in s.fx) return out;   // v0.35.9: an ink says in its description what it changes
  const mult = Number(s.mult ?? 0);
  const hits = Math.max(1, Number(s.hits ?? 1));
  const p = skillPower(s, me);
  const dt = (s.dmg_type ?? 'physical') as DmgType;
  const dname = DMG_INFO[dt]?.name.toLowerCase() ?? dt;
  if (mult > 0) {
    const per = p != null ? Math.round(p * mult) : null;
    const est = per != null ? ` (≈ ${per.toLocaleString()}${hits > 1 ? ` each, ${(per * hits).toLocaleString()} in all` : ''})` : '';
    out.push({ k: 'Damage', v: hits > 1 ? `${hits} hits × ${pct(mult)} of attack, ${dname}${est}` : `${pct(mult)} of attack, ${dname}${est}`, tone: 'dmg' });
    if (Number(s.exec_below ?? 0) > 0 && Number(s.exec_mult ?? 0) > 0) {
      out.push({ k: 'Finisher', v: `${pct(Number(s.exec_mult))} per hit when the foe is under ${pct(Number(s.exec_below))} HP`, tone: 'dmg' });
    }
    if (s.crit) out.push({ k: 'Crit', v: 'always a critical hit', tone: 'dmg' });
  }
  if (Number(s.dot_turns ?? 0) > 0) {
    const tick = p != null && !s.summon ? ` (≈ ${Math.round(p * Number(s.dot_pct ?? 0)).toLocaleString()} a turn)` : '';
    if (s.summon && s.fx?.machine) out.push({ k: 'Machine', v: me?.character.role === 'siegewright' ? `${pct(SIEGE_MACHINES * Number(s.dot_pct ?? 0))} of attack each turn until it is broken` : `${pct(Number(s.dot_pct ?? 0))} of attack each turn, for ${s.dot_turns} turns`, tone: 'dot' });
    else if (s.summon) out.push({ k: 'Summon', v: `${s.summon} fight for you for ${s.dot_turns} turns (${pct(Number(s.dot_pct ?? 0))} of attack each turn)`, tone: 'buff' });
    else out.push({ k: 'Over time', v: `${pct(Number(s.dot_pct ?? 0))} of attack as ${dname} every turn for ${s.dot_turns} turns${tick}`, tone: 'dmg' });
  }
  // v0.22.20: only what a skill does is listed; "Stun: no" said nothing.
  if (s.stun) out.push({ k: 'Stun', v: 'yes, 1 turn: the foe misses its next attack', tone: 'stun' });
  if (Number(s.weak_turns ?? 0) > 0) out.push({ k: 'Weaken', v: `foe deals ${pct(Number(s.weak_pct ?? 0))} less damage for ${s.weak_turns} turns`, tone: 'debuff' });
  if (Number(s.heal_pct ?? 0) > 0) out.push({ k: 'Heal', v: `${pct(Number(s.heal_pct))} of max HP${me?.stats ? ` (≈ ${Math.round(me.stats.max_hp * Number(s.heal_pct)).toLocaleString()})` : ''}`, tone: 'heal' });
  if (Number(s.drain_pct ?? 0) > 0) out.push({ k: 'Drain', v: `heal ${pct(Number(s.drain_pct))} of the damage dealt`, tone: 'heal' });
  if (Number(s.mana_pct ?? 0) > 0) out.push({ k: 'Restores', v: `${pct(Number(s.mana_pct))} of max mana`, tone: 'heal' });
  if (Number(s.shield_pct ?? 0) > 0) out.push({ k: 'Shield', v: `absorbs ${pct(Number(s.shield_pct))} of max HP${me?.stats ? ` (≈ ${Math.round(me.stats.max_hp * Number(s.shield_pct)).toLocaleString()})` : ''}`, tone: 'heal' });
  if (s.guard) out.push({ k: 'Guard', v: 'you brace: the next blow hits softer', tone: 'buff' });
  if (s.buff_k && Number(s.buff_turns ?? 0) > 0) {
    const what = s.buff_k === 'atk' ? __t('attack') : s.buff_k === 'crit' ? __t('crit chance') : 'every resistance';
    out.push({ k: 'Buff', v: `+${pct(Number(s.buff_add ?? 0))} ${what} for ${s.buff_turns} turns`, tone: 'buff' });
  }
  // v0.34.8: what the Sigils bound from runes add, and a price in health (some skills have one of their own).
  const fx = s.fx ?? {}, n = (k: string) => Number(fx[k] ?? 0);
  if (n('hp_cost') > 0) out.push({ k: 'Price', v: `${pct(n('hp_cost'))} of your max HP`, tone: 'debuff' });
  if (n('wait') > 0) out.push({ k: 'Patience', v: `${pct(n('wait'))} stronger for every turn since you last used it, up to ${pct(n('wait') * 8)}`, tone: 'buff' });
  if (n('moon') > 0) out.push({ k: 'Moon', v: `${pct(n('moon'))} stronger at night, 5% weaker by day`, tone: 'buff' });
  if (n('crack') > 0) out.push({ k: 'Poise', v: `a combo with it takes ${n('crack')} more Poise`, tone: 'dmg' });
  if (n('bell') > 0) out.push({ k: 'Answer', v: 'ready again one turn sooner after this skill', tone: 'buff' });
  // v0.35.0: what a Mimic's skills do besides their numbers.
  if (n('borrow') > 0) out.push({ k: 'Copy', v: 'the special move of the foe, as your own Echo', tone: 'dmg' });
  if (n('pierce') > 0) out.push({ k: 'Pierce', v: 'ignores resistances', tone: 'dmg' });
  if (n('seal') > 0) out.push({ k: 'Seal', v: `no special moves for ${n('seal')} turn${n('seal') === 1 ? '' : 's'}`, tone: 'stun' });
  if (Array.isArray(fx.mark)) out.push({ k: 'Exposed', v: `the foe takes ${pct(Number(fx.mark[0]))} more damage for ${fx.mark[1]} turns`, tone: 'debuff' });
  if (n('counter') > 0) out.push({ k: 'Counter', v: `answers every blow that lands on you for ${pct(n('counter'))} of your attack, until your next turn`, tone: 'buff' });
  if (n('rewind') > 0) out.push({ k: 'Echoes', v: `ready ${n('rewind')} turn${n('rewind') === 1 ? '' : 's'} sooner`, tone: 'buff' });
  if (n('cleanse') > 0) out.push({ k: 'Cleanse', v: 'sheds your bleeding, burning and poison', tone: 'heal' });
  // v0.35.1: machines, steam and mixtures.
  if (n('machine') > 0) out.push({ k: 'Parts', v: 'use it again to add a part: 50% stronger, tougher and repaired', tone: 'dot' });
  if (n('fuse') > 0) out.push({ k: 'Powder', v: 'counts as two parts more when it is blown up', tone: 'dmg' });
  if (n('fit') > 0) out.push({ k: 'Parts', v: 'every machine gets one and is repaired', tone: 'buff' });
  if (n('work') > 0) out.push({ k: 'Work', v: 'all your machines strike once more, at once', tone: 'dmg' });
  if (n('scrap') > 0) out.push({ k: 'Blow up', v: n('all') > 0 ? `all your machines, +${pct(n('scrap'))} damage for every part` : `your best machine, +${pct(n('scrap'))} damage for every part`, tone: 'dmg' });
  if (n('burst') > 0) out.push({ k: 'Burst', v: 'the boiler bursts at once, as if at 6 Pressure or more', tone: 'dmg' });
  if (n('steam') > 0) out.push({ k: 'Steam', v: `+${n('steam')} Pressure more`, tone: 'buff' });
  if (n('cool') > 0) out.push({ k: 'Steam', v: `lets ${n('cool')} Pressure out`, tone: 'buff' });
  if (n('brew') > 0) out.push({ k: 'Vials', v: `fills ${n('brew')} of them, the emptiest first`, tone: 'buff' });
  if (n('wind') > 0) out.push({ k: 'Clockwork', v: `your other skills are ready ${n('wind')} turn${n('wind') === 1 ? '' : 's'} sooner`, tone: 'buff' });
  if (n('vent') > 0) out.push({ k: 'Steam', v: 'uses all your Pressure, 3 at least', tone: 'dmg' });
  // v0.35.2: oaths. `heavy` and `breaks` are shares of attack for each Weight.
  if (n('weigh') > 0) out.push({ k: 'Weight', v: `+${n('weigh')} on the oath you are under`, tone: 'buff' });
  if (n('swears') > 0) out.push({ k: 'Oath', v: `swears your next oath with ${n('swears')} Weight on it, or adds ${n('swears')} to the one you are under`, tone: 'buff' });
  if (n('heavy') > 0) out.push({ k: 'Weight', v: `+${pct(n('heavy'))} of attack for each`, tone: 'dmg' });
  if (n('breaks') > 0) out.push({ k: 'Breaks', v: mult === n('breaks') ? `your oath, on purpose: ${pct(n('breaks'))} of attack for each Weight, and a tenth more for every seal after the first` : `your oath, on purpose: +${pct(n('breaks'))} of attack for each Weight, and a tenth more for every seal after the first`, tone: 'dmg' });
  if (n('absolve') > 0) out.push({ k: 'Oath', v: 'sheds your Shame, and every broken oath can be sworn again', tone: 'buff' });
  if (Array.isArray(s.fx?.forbid)) out.push({ k: 'Forbids', v: `special moves for ${s.fx.forbid[1]} turns: each one the foe makes all the same costs it ${pct(Number(s.fx.forbid[0]))} of your attack`, tone: 'debuff' });
  if (n('sworn') > 0) out.push({ k: 'Oath', v: `cannot be broken for ${n('sworn')} turns, and its Weight counts double`, tone: 'buff' });
  // v0.35.3: the two souls. `chorus` is a share of attack for each Rest or Grudge of the one inside.
  if (n('chorus') > 0) out.push({ k: 'From inside', v: `+${pct(n('chorus'))} of attack for each Rest or Grudge of the other one, and none of it is spent`, tone: 'dmg' });
  if (n('twin') > 0) out.push({ k: 'Together', v: `the other one strikes too, ${pct(n('twin'))} of attack`, tone: 'dmg' });
  if (n('tend') > 0) out.push({ k: 'Inside', v: `heals the one inside for ${pct(n('tend'))} of max HP`, tone: 'heal' });
  if (n('wake') > 0) out.push({ k: 'Inside', v: `+${n('wake')} Rest or Grudge for the one inside`, tone: 'buff' });
  if (n('change') > 0) out.push({ k: 'After it', v: 'you change places, and it does not count as the change of this turn', tone: 'buff' });
  if (n('side') > 0) out.push({ k: 'Both', v: `are out for ${n('side')} turns: every skill is open and the damage is shared`, tone: 'buff' });
  if (n('provoke') > 0) out.push({ k: 'Grudge', v: `+${n('provoke')} at once`, tone: 'buff' });
  // v0.35.4: the Marshal
  if (n('cmd') > 0) out.push({ k: 'Command', v: `+${n('cmd')}`, tone: 'buff' });
  const sands = classOf(s) === 'hourkeeper';   // v0.35.5
  const cards = classOf(s) === 'augur';   // v0.35.6
  const pen = classOf(s) === 'unwritten';   // v0.35.9
  if (n('held') > 0 && pen) out.push({ k: 'Words', v: `each one adds ${pct(n('held'))} more damage`, tone: 'dmg' });
  else if (n('held') > 0) out.push({ k: cards ? 'Certainty' : sands ? 'Sand' : 'Command', v: `+${pct(n('held'))} of attack for each one you hold, and none is spent`, tone: 'dmg' });
  if (n('flag') > 0) out.push({ k: 'Banner', v: `+${pct(n('flag'))} of attack for each turn it has stood`, tone: 'dmg' });
  if (Array.isArray(s.fx?.crew)) out.push({ k: 'Soldiers', v: `${s.fx.crew[0]} more blows of ${pct(Number(s.fx.crew[1]))} of attack`, tone: 'dmg' });
  if (n('root') > 0) out.push({ k: 'Banner', v: `counts as older (turns: ${n('root')}); if none stands, you plant one`, tone: 'buff' });
  if (n('charge') > 0) out.push({ k: 'Damage', v: `${pct(n('charge'))} of attack for each turn the banner has stood`, tone: 'dmg' });
  if (typeof s.fx?.bid === 'string') out.push({ k: 'Order', v: `${{ strike: __t('Strike!'), shields: __t('Shields up!'), focus: __t('Focus!') }[s.fx.bid] ?? ''} for no Command`, tone: 'buff' });
  if (n('void') > 0) out.push({ k: 'Foe', v: 'drops the move it has announced and does not strike this turn', tone: 'stun' });
  if (n('fits') > 0) out.push({ k: 'Plan', v: 'fits any step', tone: 'buff' });
  // v0.35.5: the Hourkeeper
  if (n('sand') > 0) out.push({ k: 'Sand', v: `+${n('sand')}`, tone: 'buff' });
  if (n('pour') > 0) out.push({ k: cards ? 'Certainty' : 'Sand', v: `+${pct(n('pour'))} of attack for each one you hold, and all of it is spent`, tone: 'dmg' });
  if (n('again') > 0) out.push({ k: 'Again', v: `${pct(n('again'))} of the damage of your last turn lands once more`, tone: 'dmg' });
  if (Array.isArray(s.fx?.later)) out.push({ k: 'Later', v: `lands once more for ${pct(Number(s.fx.later[0]))} of attack (turns from now: ${s.fx.later[1]})`, tone: 'dmg' });
  if (n('owe') > 0) out.push({ k: 'Owed turns', v: `+${pct(n('owe'))} of attack for each turn you owe`, tone: 'dmg' });
  if (n('recall') > 0) out.push({ k: 'Turns back', v: `${n('recall')}, for no Sand`, tone: 'heal' });
  if (n('credit') > 0 || n('lend') > 0) out.push({ k: 'Owed turns', v: 'you act once more this turn and owe one turn more', tone: 'buff' });
  if (n('settle') > 0) out.push({ k: 'Owed turns', v: `paid off for no Sand: ${n('settle')}`, tone: 'heal' });
  if (n('repay') > 0) out.push({ k: 'Owed turns', v: 'one of them is paid off', tone: 'heal' });
  if (n('stop') > 0) { out.push({ k: 'Foe', v: 'drops the move it has announced and does not strike this turn', tone: 'stun' }); out.push({ k: 'You', v: `+${pct(n('stop'))} damage until the turn is over`, tone: 'buff' }); }
  // v0.35.6: the Augur
  if (Array.isArray(fx.dice)) out.push({ k: 'Dice', v: `anything from ${pct(Number(fx.dice[0]))} to ${pct(Number(fx.dice[1]))} of that damage`, tone: 'dmg' });
  if (n('sure') > 0) out.push({ k: 'Certainty', v: `+${n('sure')}`, tone: 'buff' });
  if (n('await') > 0) out.push({ k: 'Omens', v: `+${pct(n('await'))} of attack for each one that waits`, tone: 'dmg' });
  if (n('omen') > 0) out.push({ k: 'As an omen', v: `hits ${pct(n('omen'))} harder when it comes true`, tone: 'dmg' });
  if (n('draw') > 0) out.push({ k: 'Hand', v: `cards more, now and in your next hand: ${n('draw')}`, tone: 'buff' });
  // v0.35.9: the Unwritten
  if (typeof fx.great === 'string') out.push({ k: 'Great Work', v: 'takes the whole sentence: 12% more damage for each Word', tone: 'dmg' });
  if (Array.isArray(fx.luck)) out.push({ k: 'Luck', v: `anything from ${pct(Number(fx.luck[0]))} to ${pct(Number(fx.luck[1]))} of that damage`, tone: 'dmg' });
  if (n('word') > 0) out.push({ k: 'Words', v: `+${n('word')} in your sentence`, tone: 'buff' });
  if (n('thread') > 0) out.push({ k: 'Words', v: 'your sentence goes on even if there is nothing to read', tone: 'buff' });
  if (n('rhymes') > 0) out.push({ k: 'Rhyme', v: __t('always'), tone: 'buff' });
  if (n('stain') > 0) out.push({ k: 'Corrections', v: `+${n('stain')} on the foe`, tone: 'debuff' });
  if (n('voids') > 0) out.push({ k: 'Foe', v: 'drops the move it has announced and does not strike this turn', tone: 'stun' });
  if (n('refrain') > 0) { out.push({ k: 'Again', v: `the last skill you used that you wrote, at ${pct(0.6)}`, tone: 'dmg' }); out.push({ k: 'Rhyme', v: __t('always'), tone: 'buff' }); }
  if (n('strikes') > 0) { out.push({ k: 'Damage', v: `${pct(0.25)} of attack for each Correction, 3 at least`, tone: 'dmg' }); out.push({ k: 'Foe', v: 'drops the move it has announced and does not strike this turn', tone: 'stun' }); }
  // v0.35.8: the Tidecaller
  if (n('low') > 0) out.push({ k: 'Low tide', v: `+${pct(n('low'))} of attack`, tone: 'dmg' });
  if (n('high') > 0) out.push({ k: 'High tide', v: `+${pct(n('high'))} of attack`, tone: 'dmg' });
  if (n('swell') > 0) out.push({ k: 'Swell', v: `+${n('swell')}, whatever the tide is`, tone: 'buff' });
  if (n('lune') > 0) out.push({ k: 'The Moon', v: `+${n('lune')}`, tone: 'buff' });
  if (n('find') > 0) out.push({ k: 'The beach', v: 'one more thing lies there, and you may take it', tone: 'buff' });
  if (n('ebbs') > 0) out.push({ k: 'After it', v: 'the tide turns', tone: 'buff' });
  if (n('shoal') > 0) { out.push({ k: 'Low tide', v: 'at once, and it starts anew', tone: 'buff' }); out.push({ k: 'The beach', v: 'three things, and you may take two', tone: 'buff' }); }
  if (n('spring') > 0) { out.push({ k: 'Needs', v: 'a full Moon', tone: 'debuff' }); out.push({ k: 'Both tides at once', v: `${3} turns`, tone: 'buff' }); out.push({ k: 'Every turn', v: `a wave for ${pct(0.4)} of attack`, tone: 'dmg' }); }
  // v0.35.7: the Deathless
  if (n('out') > 0) out.push({ k: 'Outside', v: `+${pct(n('out'))} of attack while you are out of your body`, tone: 'dmg' });
  if (n('gone') > 0) out.push({ k: 'Your body', v: `up to +${pct(n('gone'))} of attack, the more health it has lost`, tone: 'dmg' });
  if (n('snuff') > 0) out.push({ k: 'Candles', v: `+${pct(n('snuff'))} of attack, and one of them goes out; never the last one`, tone: 'dmg' });
  if (n('wick') > 0) out.push({ k: 'Candles', v: `lit again: ${n('wick')}`, tone: 'buff' });
  if (n('breath') > 0) out.push({ k: 'Breath', v: `+${n('breath')}`, tone: 'buff' });
  if (n('coin') > 0) out.push({ k: 'Coins', v: `+${n('coin')} on the foe`, tone: 'buff' });
  if (n('toll') > 0) out.push({ k: 'Coins', v: `+${pct(n('toll'))} of attack for each one on the foe, and none is spent`, tone: 'dmg' });
  if (n('slip') > 0) out.push({ k: 'After it', v: 'you step out of your body, if a candle burns', tone: 'buff' });
  if (n('tear') > 0) out.push({ k: 'Damage', v: `${pct(0.4)} of attack, and up to ${pct(1.6)} more, the more health your body has lost`, tone: 'dmg' });
  if (n('cross') > 0) { out.push({ k: 'Foe', v: 'drops the move it has announced and does not strike this turn', tone: 'stun' }); out.push({ k: 'Coins', v: '+2 on the foe', tone: 'buff' }); out.push({ k: 'Candles', v: 'one goes out, and you need two', tone: 'debuff' }); }
  if (n('hold') > 0) out.push({ k: 'Slow', v: 'ends your turn', tone: 'debuff' });
  if (s.party) out.push({ k: 'Party', v: 'heals, shields, mana and buffs reach your whole party', tone: 'buff' });
  if (cards && s.scope !== 'kit') out.push({ k: 'Card', v: 'when you have played it, it stays away for 2 turns at least', tone: 'cd' });
  else if (!cards || s.cooldown > 1) out.push({ k: 'Cooldown', v: s.cooldown > 1 ? `${s.cooldown - 1} turn${s.cooldown - 1 === 1 ? '' : 's'} before it is ready again` : 'none, every turn', tone: 'cd' });
  out.push({ k: 'Mana', v: s.mana ? `${s.mana}` : __t('free'), tone: 'mana' });
  return out;
}

/** One line for tight spots (fight menu, trainer lists). */
export function skillFactsLine(s: Skill, me?: MyState | null): string {
  return skillFacts(s, me).filter((f) => f.tone !== 'mana' && f.tone !== 'cd').map((f) => `${f.k}: ${f.v}`).join(' · ');
}
