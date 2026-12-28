// The class card of a fight as one line in the dock of a phone (ClassLine.svelte): its sign, its meter, a few words on how it stands, and the
// one or two things that can be done now. Everything else stays in the card itself, one tap away. Only reads what the cards read.
import { __t, plural, trObj } from './i18n/index.svelte';
import type { ClassMech } from './classmech';
import type { FightAction, Skill } from './types';
import { hasBoiler, isVent, mixOf, mixReady, pressTop, pressZone } from './boiler';
import { WEIGHT_TOP, hasOaths, isSnap, isSworn, isWord, oathBlow, oathDamage, oathLeft, oathRefuse, type Oath } from './oath';
import { COINS_LIGHT, bodyDown, candleTop, candles, coinTop, hasGhost, isCross, isFerryman, isRevenant, isTear, outPct, outside, stepRefuse, tearPct, toll, turnsOut } from './ghosts';
import { freshPct, grudgeBlow, hasSouls, isAlone, isBoth, isProvoke, isRiven, isSide, otherSoul, soulRefuse, soulTop } from './soul';
import { callRefuse, finds, hasTide, highTide, isShoal, isSpring, lowTide, spring, swell, swellTop, takes, turnIn, wavePct, ebbPct, type Find } from './tides';
import { hasDesk, isBlank, isPage, isRefrain, isStrike, redTop, reds, refrainPct, rewriteRefuse, rewrites, strikePct as redBlow, wordTop, words } from './verses';
import { COMMAND_MAX, bannerDmg, bannerTurns, chargeBlow, hasCommand, isBanner, isCharge, isPlan, isPlant, isVoid, kitRefuse, orderRefuse, type Banner, type Order, type Step } from './command';
import { backCost, backGives, backRefuse, backTop, borrowRefuse, debtPrice, hasHours, isLend, isRepay, isStop, owed, payRefuse, sandTop, stopRefuse } from './hours';
import { hasHand, isRedeal, isToss, isWritten, omenRefuse, omenTop, sureTop, tossOdds } from './omens';
import { openStates, stateLook, type OpenStates } from './combos';
import { STATE_TEXT } from './combotext';

/** 'open' unfolds the whole card (what has to be picked there first). */
export type LineGo = FightAction | 'open';
export interface LineAct { id: string; label: string; /** the number that matters */ sub?: string; /** worth doing right now */ hot?: boolean; /** 0 at the outer edge, 1 beside it: each deed has its own side and keeps it */ side: 0 | 1; go: LineGo }
export interface Line { name: string; /** "2/5" */ count: string; /** how full, 0 to 1 */ full: number; sign: string; color: string; note: string; /** the words are a warning */ late: boolean; acts: LineAct[]; /** the keys of the card, for a narrow window with a keyboard */ keys: Record<string, LineGo> }

export interface LineAsk {
  cm: ClassMech; /** the turn (the round in the ring) */ turn: number; level: number; mana: number; hp: number; max: number; healPow: number;
  /** the skills in no slot */ kit: Skill[]; /** why one of them cannot be used now, '' when it can */ why: (s: Skill) => string; cd: (id: string) => number;
  /** mixtures found so far */ known: string[]; oaths: Oath[];
  /** the skills in their slots (the hand of an Augur), and whether one can be used this turn */ mine: Skill[]; ready: (s: Skill) => boolean; /** what lies on the foe */ cs: OpenStates | null | undefined;
  banner: Banner | null; bannerMine: boolean; /** who follows and can strike */ pets: string | null; allies: number;
  /** the blow the foe has announced for this turn */ omen: string | null;
}

/** What lies on the beach of a Beachwalker. */
export const FIND_NAME: Record<Find, () => string> = {
  anchor: () => __t('An Anchor'), barrel: () => __t('A Barrel of Rum'), bell: () => __t("The Ship's Bell"), net: () => __t('An Old Net'),
  chest: () => __t('A Locked Chest'), boot: () => __t('One Boot'), bottle: () => __t('A Message in a Bottle'), powder: () => __t('Wet Gunpowder'),
};
const STEP_NAME: Record<Step, { name: string }> = trObj({ a: { name: 'Attack' }, s: { name: 'Skill' }, g: { name: 'Defend' } });
const pc = (n: number) => `${Math.round(n)}%`;

/** The line of the class, or null for a class without a card. */
export function classLine(q: LineAsk): Line | null {
  const { cm } = q, n = cm.n ?? 0, acts: LineAct[] = [];
  const line = (name: string, sign: string, color: string, have: number, top: number, note: string, late = false, keys: Record<string, LineGo> = {}): Line =>
    ({ name, sign, color, count: `${have}/${top}`, full: Math.max(0, Math.min(1, have / Math.max(1, top))), note, late, acts, keys });
  const skill = (s: Skill, side: 0 | 1, sub = '', hot = false) => acts.push({ id: s.id, label: __t(s.name), sub, hot, side, go: `skill:${s.id}` });

  if (hasBoiler(cm)) {
    const top = pressTop(cm), vent = q.kit.find(isVent), soon = n + 2 >= top;
    if (vent && n >= 3 && !q.why(vent)) skill(vent, 0, pc(100 * Number(vent.mult ?? 0) * n), soon);
    const worth = (s: Skill) => (q.hp < q.max / 2 ? 10 * Number(s.heal_pct ?? 0) : 0) + Number(s.mult ?? 0);
    const mix = q.kit.filter((s) => { const m = mixOf(s); return !!m && (q.known.includes(m) || !!cm.mx?.includes(m)) && mixReady(cm, m) && !q.why(s); }).sort((a, b) => worth(b) - worth(a))[0];
    if (mix) skill(mix, 1);
    else if (q.kit.some((s) => mixOf(s) && mixReady(cm, mixOf(s)!) && !q.why(s))) acts.push({ id: 'mix', label: __t('Mix two'), side: 1, go: 'open' });
    return line(__t('Pressure'), '♨', '#d1935c', n, top, soon ? (pressZone(cm) === 'burst' ? __t('it bursts next turn') : __t('about to burst')) : n > 0 ? (cm.k === 'flask' ? __t('Mixtures +{0}%', [5 * n]) : __t('Machines +{0}%', [8 * n])) : '', soon);
  }

  if (hasOaths(cm)) {
    const on = (cm.o ?? []).map((id) => q.oaths.find((o) => o.id === id)).filter((o): o is Oath => !!o), shame = cm.sh ?? 0, left = oathLeft(cm);
    const act = q.kit.find((s) => isSnap(s) || isWord(s));
    if (act && isSworn(cm) && !q.why(act)) skill(act, 0, isSnap(act) ? pc(oathBlow(cm, Number(act.fx?.breaks ?? 0))) : '', true);
    if (!(shame > 0) && on.length < 1 + (cm.x?.['oath:two'] ?? 0))
      for (const k of cm.kn ?? []) {
        const o = q.oaths.find((x) => x.id === k.i), side = ([0, 1] as const).find((x) => !acts.some((a) => a.side === x));
        if (o && side !== undefined && !(side === 0 && on.length) && !oathRefuse(cm, k.i)) acts.push({ id: o.id, label: o.name, sub: '●'.repeat(o.seals), side, hot: !on.length, go: `swear:${o.id}` });
      }
    return line(__t('Weight'), '⚖', '#d9c07a', n, WEIGHT_TOP,
      shame > 0 ? __t('Shame · {0}', [shame]) : on.length ? on.map((o) => o.name).join(', ') + (left !== null && !(cm.sw ?? 0) ? ` · ${left}` : oathDamage(cm) > 0 ? ` · +${oathDamage(cm)}%` : '') : __t('no oath yet'),
      shame > 0 || (left !== null && left <= 2));
  }

  if (hasSouls(cm)) {
    const alone = isAlone(cm), both = isBoth(cm), riven = isRiven(cm), inn = otherSoul(cm.a), top = soulTop(cm);
    if (!alone && (!both || riven) && !soulRefuse(cm, q.turn)) acts.push({ id: 'swap', label: inn === 'n' ? __t('Let the Night out') : __t('Let the Day out'), sub: n > 0 ? (riven ? pc(grudgeBlow(cm)) : `+${freshPct(cm, n)}%`) : '', side: 0, hot: n >= 3, go: 'swap' });
    const act = q.kit.find((s) => isSide(s) || isProvoke(s));
    if (act && !alone && !q.why(act)) skill(act, 1, isProvoke(act) ? `+${Number(act.fx?.provoke ?? 0)}` : '');
    const l = line(both ? __t('Side by Side') : cm.a === 'd' ? __t('The Day') : __t('The Night'), cm.a === 'd' ? '☀' : '☾', cm.a === 'd' ? '#f2bd4d' : '#8fb0ec', n, top,
      alone ? __t('Alone') : both ? __t('{0} left', [plural(cm.sd ?? 0, 'turn', 'turns')]) : `${riven ? __t('Grudge') : __t('Rest')} ${n}/${top}`, riven && !both && n >= top);
    return { ...l, count: '' };
  }

  if (hasGhost(cm)) {
    const out = outside(cm), down = bodyDown(cm), fer = isFerryman(cm), left = turnsOut(cm);
    if (!down && !stepRefuse(cm, q.turn)) acts.push({ id: 'step', label: out ? __t('Step back in') : __t('Step out'), sub: !out ? `+${outPct(cm)}%` : fer && n > 0 ? pc(toll(cm).dmg) : '', side: 0, hot: out && fer && n >= COINS_LIGHT, go: 'swap' });
    const act = q.kit.find((s) => isTear(s) || isCross(s));
    if (act && !q.why(act)) skill(act, 1, isTear(act) ? pc(tearPct(cm, q.hp, q.max)) : '');
    return line(__t('Candles'), '👻', '#b7c9a2', candles(cm), candleTop(cm),
      out || down ? `${down ? __t('Your body is down') : __t('Out of your body')} · ${left}` : isRevenant(cm) ? `${__t('Breath')} ${n}` : fer ? `${__t('Coins')} ${n}/${coinTop(cm)}` : __t('In your body'), (out || down) && left <= 1);
  }

  if (hasDesk(cm)) {
    const on = openStates(q.cs, q.turn)[0], act = q.kit.find((s) => isRefrain(s) || isStrike(s));
    if (act && !q.why(act)) skill(act, 0, pc(isRefrain(act) ? refrainPct(cm) : redBlow(cm)), isRefrain(act) || reds(cm) >= redTop(cm));
    const to = rewrites(q.cs, q.turn, q.mine.filter((s) => isPage(s) && !isBlank(s)), q.ready).find((o) => !rewriteRefuse(cm, q.cs, o.st, q.turn));
    if (on && to) acts.push({ id: 'rewrite', label: `${stateLook(to.st).icon} ${STATE_TEXT[to.st].name}`, sub: __t('Rewrite'), side: 1, go: `rewrite:${to.st}` });
    return line(__t('Words'), '✒', '#e9dfc6', words(cm), wordTop(cm), on ? `${stateLook(on.id).icon} ${STATE_TEXT[on.id].name} · ${on.left}` : __t('The page is empty.'));
  }

  if (hasTide(cm)) {
    const st = spring(cm), low = lowTide(cm), sw = swell(cm), top = swellTop(cm), act = q.kit.find((s) => isShoal(s) || isSpring(s)), first = takes(cm) > 0 ? finds(cm)[0] : undefined;
    if (!callRefuse(cm, q.turn)) acts.push({ id: 'call', label: highTide(cm) && !st ? __t('Send it back') : __t('Call the tide'), sub: sw < 1 ? '' : low ? pc(wavePct(cm)) : `+${ebbPct(cm)}%`, side: 0, hot: sw >= top, go: 'swap' });
    if (first) acts.push({ id: 'find', label: FIND_NAME[first](), side: 1, hot: true, go: finds(cm).length > 1 ? 'open' : `take:${first}` });
    else if (act && !q.why(act)) skill(act, 1, '', isSpring(act));
    const l = line(st ? __t('Spring Tide') : low ? __t('Low tide') : __t('High tide'), '🌊', '#6ec3dd', sw, top, `${__t('Swell')} ${sw}/${top} · ${__t('{0} left', [plural(turnIn(cm), 'turn', 'turns')])}`);
    return { ...l, count: '' };
  }

  if (hasCommand(cm)) {
    const plant = q.kit.find(isPlant), charge = q.kit.find(isCharge), voids = q.kit.find(isVoid), stood = bannerTurns(q.banner, q.turn), pl = cm.pl ?? '', at = cm.ps ?? 0;
    const may = (s: Skill | undefined): s is Skill => !!s && !kitRefuse(cm, s, q.cd(s.id), q.banner, q.turn, q.bannerMine);
    const tg = q.pets ? 'pet' : 'me', can = (o: Order) => !orderRefuse(cm, o, o === 'strike' ? tg : 'me', q.turn, q.level, q.bannerMine, !!q.pets);
    const give: Record<Order, LineAct> = {
      strike: { id: 'strike', label: __t('Strike!'), sub: q.pets ?? '', side: 0, hot: true, go: `order:strike@${tg}` },
      shields: { id: 'shields', label: __t('Shields up!'), side: 0, hot: !!q.omen, go: 'order:shields' },
      focus: { id: 'focus', label: __t('Focus!'), side: 0, go: 'order:focus' },
    };
    const o = ((q.omen ? ['shields', 'strike'] : q.pets || q.allies ? ['strike', 'focus', 'shields'] : ['strike', 'shields', 'focus']) as Order[]).find(can);
    if (o) acts.push(give[o]);
    if (q.omen && may(voids)) skill(voids, 1, '', true);
    else if (q.bannerMine && may(charge) && stood >= 4) skill(charge, 1, pc(chargeBlow(cm, charge, stood)), true);
    else if (!q.banner && may(plant)) skill(plant, 1, '', true);
    else if (isPlan(cm) && !pl) acts.push({ id: 'plan', label: __t('Write a plan'), side: 1, hot: true, go: 'open' });
    const key = q.bannerMine ? charge : plant, v = voids ?? key;
    const keys: Record<string, LineGo> = { ...(can('strike') && { C: give.strike.go }), ...(can('shields') && { X: give.shields.go }), ...(can('focus') && { F: give.focus.go }), ...(may(v) && { V: `skill:${v.id}` as LineGo }) };
    return line(__t('Command'), '⚑', '#e08a92', n, COMMAND_MAX,
      isPlan(cm) && pl ? `${Math.min(3, at + (cm.la === q.turn ? 0 : 1))}/3 · ${STEP_NAME[(pl[at] ?? 'a') as Step].name}` : isBanner(cm) && q.banner ? (stood > 0 ? __t('+{0}% damage', [bannerDmg(q.banner, stood)]) : __t('The banner stands')) : cm.og === q.turn ? __t('order given') : '', false, keys);
  }

  if (hasHours(cm)) {
    const stop = q.kit.find(isStop), lend = q.kit.find(isLend), repay = q.kit.find(isRepay), top = sandTop(cm), owe = owed(cm), keys: Record<string, LineGo> = {};
    let best = 0, worth = 0.04, back = 0;
    for (let k = backTop(cm); k >= 1; k--) {
      const g = backGives(cm, k, q.hp, q.max, q.healPow);
      if (backRefuse(cm, k, q.level) || !g) continue;
      keys[['C', 'X', 'F', 'T', 'Y'][k - 1]] = `back:${k}`;
      const w = g.hp / Math.max(1, q.max) / backCost(k);
      if (w > worth) { worth = w; best = k; back = g.hp; }
    }
    if (best) acts.push({ id: 'back', label: __t('{0} back', [plural(best, 'turn', 'turns')]), sub: `+${Math.round(back).toLocaleString()}`, side: 0, hot: true, go: `back:${best}` });
    const halt = !!stop && !stopRefuse(cm, q.cd(stop.id)), loan = !!lend && !borrowRefuse(cm, q.turn), pay = !!repay && !payRefuse(cm);
    if (halt && (q.omen || !loan)) skill(stop!, 1, '', !!q.omen);
    else if (pay && cm.du) skill(repay!, 1, `−${debtPrice(cm)}`, true);
    else if (loan) skill(lend!, 1);
    if (halt || loan) keys.V = `skill:${(halt ? stop! : lend!).id}`;
    if (pay) keys.G = `skill:${repay!.id}`;
    return line(__t('Sand'), '⧗', '#dcb77f', n, top, owe > 0 ? (cm.du ? __t('it comes for its turn') : __t('Owed: {0}', [owe])) : n < top ? __t('+1 every turn.') : __t('spend some'), !!cm.du, keys);
  }

  if (hasHand(cm)) {
    const written = q.kit.find(isWritten), toss = q.kit.find(isToss), redeal = q.kit.find(isRedeal), wait = cm.aw?.length ?? 0, room = omenTop(cm, q.level), keys: Record<string, LineGo> = {};
    const on = (s: Skill | undefined): s is Skill => !!s && q.cd(s.id) <= 0, some = q.mine.some((s) => !omenRefuse(cm, s, q.turn, q.level, q.mana));
    if (some) { acts.push({ id: 'omen', label: __t('Foretell'), side: 1, hot: !wait, go: 'open' }); for (const k of 'CXFTY') keys[k] = 'open'; }
    if (on(written) && wait) skill(written, 0, '', true);
    else if (on(toss)) skill(toss, 0, pc(tossOdds(cm)), tossOdds(cm) >= 70);
    else if (on(redeal)) skill(redeal, 0);
    const v = on(written) && wait ? written : on(toss) ? toss : null;
    if (v) keys.V = `skill:${v.id}`;
    if (on(redeal)) keys.G = `skill:${redeal.id}`;
    return line(__t('Certainty'), '◉', '#4fc3c9', n, sureTop(cm), room > 0 ? __t('Omens: {0} of {1}', [wait, room]) : '', false, keys);
  }
  return null;
}
