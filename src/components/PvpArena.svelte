<script lang="ts">
  import ArtSlot from './ArtSlot.svelte';
  import Info from './Info.svelte';
  import SkillBar, { type Tile } from './SkillBar.svelte';
  import ClassLine from './ClassLine.svelte';
  import PhoneSheet from './PhoneSheet.svelte';
  import KitWords from './KitWords.svelte';
  import { classLine } from '../lib/classline';
  import { confirm } from '../lib/ask.svelte';
  import { store } from '../lib/store';
  import { adrift, holdFocus, topWindow } from '../lib/modal';
  import { screen } from '../lib/screen.svelte';
  import BattleStage from './BattleStage.svelte';
  import { petArt } from '../lib/art';
  import { heroUrl } from '../lib/stage';
  import { outfit, wornOf } from '../lib/gearslots';
  import { figureOf, loadFigures } from '../lib/figures.svelte';
  // v0.15.0: the ring. A live, turn-by-turn fight between heroes: both sides, the distance
  // between duellists, the turn clock, your actions, and the log as it is written.
  import { effSkill, game } from '../lib/game.svelte';
  import { className, DMG_INFO, type DmgType, type Skill } from '../lib/types';
  import { KIND_TEXT } from '../lib/social.svelte';
  import { mechChips } from '../lib/classmech';
  import { echoOf, fullLikeness, isEcho, isGreat, plainEcho } from '../lib/echoes';
  import { __t, i18n, plural, U } from '../lib/i18n/index.svelte';
  import { ringText } from '../lib/ringtext';
  import { hasBoiler, isVent, mixOf, mixReady } from '../lib/boiler';
  import Boiler from './Boiler.svelte';
  import { hasOaths, isSnap, isWord, needsWeight, oathNote, oathWould } from '../lib/oath';
  import OathCard from './OathCard.svelte';
  import OathCrack from './OathCrack.svelte';
  import { bodyDown, candles, ghostNote, hasGhost, isCross, isTear, outside, stepRefuse } from '../lib/ghosts';
  import { hasSouls, isAlone, isProvoke, isSide, soulLocked, soulNote, soulOf, soulOther, soulRefuse } from '../lib/soul';
  import SoulCard from './SoulCard.svelte';
  import { callRefuse, finds, hasTide, isShoal, isSpring, moon, moonTop, tideNote } from '../lib/tides';
  import GhostCard from './GhostCard.svelte';
  import TideCard from './TideCard.svelte';
  import { hasDesk, isRefrain, isStrike, kitRefuse, rewriteRefuse, rewrites, verseNote } from '../lib/verses';
  import VerseCard from './VerseCard.svelte';
  import SoulMark from './SoulMark.svelte';
  import { bannerDmg, bannerGuard, bannerTurns, commandNote, focusNow, hasCommand, planFits } from '../lib/command';
  import { hasHours, hourNote, owed } from '../lib/hours';
  import CommandCard from './CommandCard.svelte';
  import HourCard from './HourCard.svelte';
  import { hasHand, omenNote } from '../lib/omens';
  import OmenCard from './OmenCard.svelte';
  import PlanTick from './PlanTick.svelte';
  import {
    pvp, pvpAct, closeFight, turnLeft, turnElapsed, acceptLive, refuseLive, rematch, type LiveFight, type LiveFighter, type LiveKitItem,
  } from '../lib/pvp.svelte';
  import DualMeter from './DualMeter.svelte';
  import SkillIcon from './SkillIcon.svelte';
  import { clock, loadTurnClock } from '../lib/turnclock.svelte';
  import { forOne } from '../lib/targeting';
  import ComboTag from './ComboTag.svelte';
  import { closes, isBroken, openStates, stateLook } from '../lib/combos';
  import { answerChip, answerWhen } from '../lib/answers';
  import { STATE_TEXT } from '../lib/combotext';
  import { shortcut } from '../lib/shortcuts';

  const f = $derived(pvp.fight);
  const meI = $derived(f?.me?.i ?? null);
  const mine = $derived(f && meI !== null ? f.fighters[meI] : null);
  const mySide = $derived(mine?.side ?? 'a');
  const watching = $derived(!!f && !f.me);
  const active = $derived(f?.status === 'active');
  const actor = $derived(f && f.actor !== null ? f.fighters[f.actor] : null);
  const myTurn = $derived(!!active && !!mine && f!.actor === meI && !mine.out);
  /** v0.40.7: only the two who agreed to a stake have gold in the fight. */
  const honour = $derived(!!f?.stakers && f.stakers.length < f.fighters.length);
  const iStaked = $derived(!f?.stakers || (!!mine?.id && f.stakers.includes(mine.id)));
  const stakerNames = (x: LiveFight) => x.fighters.filter((h) => h.id && x.stakers?.includes(h.id)).map((h) => h.name).join(', ');
  const left = $derived(f ? f.fighters.filter((x) => x.side === mySide) : []);
  const right = $derived(f ? f.fighters.filter((x) => x.side !== mySide) : []);
  const foes = $derived(right.filter((x) => !x.out));
  const names = $derived(f ? f.fighters.map((x) => x.name) : []);

  let now = $state(Date.now());
  $effect(() => {
    const t = setInterval(() => (now = Date.now()), 250);
    return () => clearInterval(t);
  });
  const secs = $derived(f ? turnLeft(now) : 0);
  // v0.22.24: a turn lasts at least clock.min seconds; your first action waits for it.
  $effect(() => { void loadTurnClock(); });
  const settling = $derived(myTurn && !!mine && (mine.swings_total == null || mine.swings >= mine.swings_total)
    && turnElapsed(now) < clock.min * 1000 - 250);

  // The enemy you aim at (group fights). Falls back to the first one standing.
  let aim = $state<number | null>(null);
  const target = $derived(foes.find((x) => x.i === aim) ?? foes[0] ?? null);
  // v0.25.7: the ally your heals, shields, mana and blessings for one go to (yourself unless you pick someone).
  let help = $state<number | null>(null);
  const friends = $derived(left.filter((x) => !x.out && !x.company && x.i !== meI));
  const helpTarget = $derived(friends.find((x) => x.i === help) ?? null);

  // The frame of every other fight (Fight.svelte): the row of skills on the dock, what each one does under "Skills ▾" (the same memory as there), and on
  // phones the lists and the whole class card in a sheet over the fight. The buttons stay where they are while the other one moves.
  let itemsOpen = $state(false);
  let skillsOpen = $state(store.get('tv-skills-open') === '1');
  $effect(() => { store.set('tv-skills-open', skillsOpen ? '1' : '0'); });
  let sheet = $state<'skills' | 'items' | 'card' | null>(null);
  let root = $state<HTMLElement>();
  /** Your hero stands and is yours to lead. */
  const docked = $derived(!!active && !!mine && !mine.out && !(f?.siege && mine.ai));
  $effect(() => { if (sheet && (!docked || (!screen.phone && (sheet !== 'card' || !line)))) sheet = null; });
  /** Buttons that act wait for this: your turn, its first moment, the answer of the server. */
  const hold = $derived(pvp.acting || settling || !myTurn);
  const openSkills = () => { if (screen.phone) sheet = 'skills'; else { skillsOpen = !skillsOpen; itemsOpen = false; } };
  const openItems = () => { if (out || !kit.length) return; if (screen.phone) sheet = 'items'; else { itemsOpen = !itemsOpen; skillsOpen = false; } };
  /** A longer language takes shorter words on the buttons of a phone. */
  const brief = $derived(screen.phone && i18n.lang !== 'en');
  // The keyboard keeps its place: when your turn begins, the skill you used last has it if it is ready, or else Attack.
  let last = '';
  $effect(() => {
    if (hold || !(adrift() || document.activeElement === root) || topWindow() !== root) return;
    const tile = last ? root?.querySelector<HTMLElement>(`[data-k="${CSS.escape(last)}"]:not([aria-disabled='true'])`) : null;
    (tile ?? root?.querySelector<HTMLElement>('.actions .big'))?.focus({ preventScroll: true });
  });
  let logBox: HTMLOListElement | undefined = $state();
  $effect(() => {
    void f?.log.length;
    void f?.seq;
    if (logBox) logBox.scrollTop = logBox.scrollHeight;
  });
  // A new fight starts with fresh controls.
  let lastId = 0;
  $effect(() => {
    if (f && f.id !== lastId) {
      lastId = f.id;
      aim = null;
      help = null;
      last = '';
      itemsOpen = false;
      sheet = null;
    }
  });

  // v0.15.2: a turn is only 30 seconds, so make it hard to miss: the browser tab says so, and a
  // phone gives a short buzz when your turn begins.
  $effect(() => {
    if (!myTurn) return;
    const old = document.title;
    document.title = '⚔ Your turn! · Thornvale';
    if (document.hidden || matchMedia('(pointer: coarse)').matches) navigator.vibrate?.(120);
    return () => { document.title = old; };
  });

  const skillById = $derived(new Map(game.skills.map((s) => [s.id, s])));
  const allSkills = $derived(
    (f?.me?.skills ?? [])
      .map((s) => ({ ...s, sk: skillById.get(s.id) }))
      .filter((s): s is typeof s & { sk: Skill } => !!s.sk),
  );
  // v0.35.1: the valve and the mixtures of an Artificer have a place of their own (Boiler.svelte).
  // v0.35.6: the skills of an Augur are a deck, and what they can use now is their hand.
  const cards = $derived(hasHand(mine?.cm));
  const deck = $derived(allSkills.filter((s) => s.sk.scope !== 'kit' || (s.sk.fx && 'plain' in s.sk.fx)));
  const skills = $derived(cards ? (mine?.cm?.hd ?? []).map((id) => deck.find((s) => s.id === id)).filter((s): s is (typeof deck)[number] => !!s) : allSkills.filter((s) => s.sk.scope !== 'kit'));
  /** Somebody has laid an omen about what you do in this turn. */
  const seers = $derived(foes.filter((x) => !x.out && (x.cm?.aw ?? []).some((o) => o.to === mine?.i && o.l <= 1)));
  const bench = $derived(allSkills.filter((s) => s.sk.scope === 'kit'));
  function benchWhy(k: Skill): string {
    const s = bench.find((x) => x.id === k.id), no = s ? skillWhy(s) : __t('not now');
    if (no) return no;
    if ((isSide(k) || isProvoke(k)) && isAlone(mine?.cm)) return __t('it takes both of you');
    if (isRefrain(k) || isStrike(k)) { const why = kitRefuse(mine?.cm, k); return why === 'none' ? __t('first use a skill you wrote') : why === 'few' ? __t('needs 3 Corrections') : ''; }
    if (isSpring(k) && (mine?.cm?.st || moon(mine?.cm) < moonTop(mine?.cm))) return __t('the Moon is not full');
    if (isCross(k) && candles(mine?.cm) < 2) return __t('needs two burning candles');
    if (isTear(k) && !out && candles(mine?.cm) < 1) return __t('no candle burns');
    const heavy = needsWeight(mine?.cm, k);
    if (heavy) return __t('needs {0} Weight', [heavy]);
    if (isVent(k)) return (mine?.cm?.n ?? 0) < 3 ? __t('needs 3 Pressure') : '';
    return mixOf(k) && !mixReady(mine?.cm, mixOf(k)!) ? __t('not enough in the vials') : '';
  }
  const kit = $derived(f?.me?.kit ?? []);
  const kitCount = $derived(kit.reduce((n, k) => n + (k.left > 0 ? k.qty : 0), 0));
  // v0.35.2: the oath of an Oathsworn, and what would break it.
  const oath = $derived(hasOaths(mine?.cm));
  const breaks = (a: string, sk: Skill | null = null, heals = false) => oath && !!oathWould(mine?.cm, a === 'attack' && !inReach ? 'advance' : a, sk, heals);
  const souls = $derived(hasSouls(mine?.cm));   // v0.35.3: a Twinsoul
  const ghost = $derived(hasGhost(mine?.cm)), out = $derived(ghost && outside(mine?.cm));   // v0.35.7: a Deathless
  const tide = $derived(hasTide(mine?.cm));   // v0.35.8: a Tidecaller
  const desk = $derived(hasDesk(mine?.cm));   // v0.35.9: an Unwritten
  const written = $derived(desk ? skills.map((s) => effSkill(s.sk)) : []);
  const pageReady = (k: Skill) => { const s = skills.find((x) => x.id === k.id); return !!s && !skillWhy(s); };
  // v0.35.4: a Marshal, and the banner each side stands by.
  const cmd = $derived(hasCommand(mine?.cm));
  const ba = $derived(mine ? (f?.ba?.[mine.side] ?? null) : null);
  const baMine = $derived(!!ba && !!mine && ba.by === String(mine.i));
  const fits = (a: string, sk: Skill | null = null) => (cmd ? planFits(mine?.cm, a, inReach, sk, f?.round ?? 0) : null);
  // v0.35.5: an Hourkeeper, and a rival who owes you a turn: the one you look at, or whoever has owed the longest.
  const hours = $derived(hasHours(mine?.cm));
  const debtor = $derived.by(() => {
    const list = foes.filter((x) => !x.out && owed(x.cm) > 0);
    return list.find((x) => x.i === target?.i) ?? list.sort((a, b) => (a.cm!.db![0] - b.cm!.db![0]) || a.i - b.i)[0] ?? null;
  });
  const follow = $derived((mine?.pets ?? []).length > 1 ? __t('Everybody with you') : (mine?.pets?.[0]?.name ?? null));
  const hasForOne = $derived(skills.some((s) => forOne(s.sk)));
  /** A skill: support for one goes to the ally you picked, everything else to your target. */
  const useSkill = (s: (typeof skills)[number]) => {
    if (hold) return;
    itemsOpen = false;
    sheet = null;
    last = s.id;
    void pvpAct(`skill:${s.id}`, forOne(s.sk) && helpTarget ? helpTarget.i : target?.i ?? null);
  };
  const dist = $derived(f?.dist ?? 0);
  const inReach = $derived(!f?.duel || !mine || dist <= mine.reach);
  const fbLeft = $derived(f && f.me ? Math.max(0, f.me.fb - f.round) : 0);

  function skillWhy(s: (typeof skills)[number]): string {
    if (s.cd > 0) return `Ready in ${s.cd} turn${s.cd === 1 ? '' : 's'}`;
    if (!s.mana_ok) return `Needs ${s.sk.mana} mana`;
    if (!s.reach) return 'Out of reach: advance first';
    if (soulLocked(mine?.cm, s.sk, f?.round ?? 0)) return soulOf(s.sk) === 'n' ? 'only the Night can do it' : 'only the Day can do it';
    return '';
  }
  /** v0.40.3: the row of skills of a phone, as in Fight.svelte. */
  const bar = $derived<Tile[]>(skills.map((s) => {
    const sk = effSkill(s.sk), why = skillWhy(s);
    const cb = forOne(sk) || !target ? null : closes(target.cs, sk, f?.round ?? 0);
    const meets = !!target?.lmv?.mv && target.lmv.r >= (f?.round ?? 0) - 1 && !!echoOf(sk) && (echoOf(sk) === target.lmv.mv || fullLikeness(mine?.cm));
    return { skill: sk, wait: s.cd, why: why ? __t(why) : '', glow: meets ? '#d66aa8' : cb ? stateLook(cb).color : undefined, sign: breaks(`skill:${s.id}`, sk) ? '✗' : meets ? '💥' : cb ? '🔗' : undefined };
  }));
  function itemText(k: LiveKitItem): string {
    const bits: string[] = [];
    if (k.heal_pct > 0) bits.push(`heals ${Math.round(k.heal_pct * 100 * (f?.heal_scale ?? 0.5))}% HP`);
    if (k.mana_pct > 0) bits.push(`+${Math.round(k.mana_pct * 100)}% mana`);
    if (k.atk_pct > 0) bits.push(`+${Math.round(k.atk_pct * 100)}% attack, ${k.buff_turns} turns`);
    if (k.ward_pct > 0) bits.push(`+${Math.round(k.ward_pct * 100)}% resistances, ${k.buff_turns} turns`);
    if (k.crit_pct > 0) bits.push(`+${Math.round(k.crit_pct * 100)}% crit, ${k.buff_turns} turns`);
    if (k.bomb_mult > 0) bits.push(`${DMG_INFO[(k.bomb_type ?? 'fire') as DmgType]?.name ?? ''} blast`);
    return bits.join(' · ');
  }
  const act = (a: string) => {
    if (hold) return;
    itemsOpen = false;
    sheet = null;
    void pvpAct(a, target?.i ?? null);
  };
  /** What needs no turn: to give up, to hand the hero to the server and take them back. */
  const say = (a: 'yield' | 'control' | 'instinct') => { if (!pvp.acting) void pvpAct(a, target?.i ?? null); };
  async function giveUp() {
    if (!f) return;
    const gold = f.stake && iStaked ? f.stake.toLocaleString() : '';
    if (await confirm(gold ? `Give up this fight and your ${gold} gold?` : 'Give up this fight?', { yes: 'Yes, yield', danger: true }) && active) say('yield');
  }
  /** Phones, and windows too low for everything above the dock: the class card as one line on the dock. */
  let high = $state(1000);
  const line = $derived((screen.phone || high < (souls ? 1090 : 880)) && docked && mine?.cm && f ? classLine({
    cm: mine.cm, turn: f.round, level: mine.level, mana: mine.mana, hp: mine.hp, max: mine.max, healPow: game.me?.stats.heal_pow ?? 0, kit: bench.map((s) => effSkill(s.sk)), why: benchWhy, cd: (id) => bench.find((x) => x.id === id)?.cd ?? 0,
    known: game.me?.character.mixes ?? [], oaths: game.oaths, mine: cards ? skills.map((s) => effSkill(s.sk)) : written, ready: pageReady, cs: target?.cs, banner: ba, bannerMine: baMine, pets: follow, allies: friends.length, omen: null,
  }) : null);
  const byLine = (a: string) => { const s = a.startsWith('skill:') ? bench.find((x) => `skill:${x.id}` === a) : null; if (s) useSkill(s); else act(a); };

  function onKey(e: KeyboardEvent) {
    if (!f || !docked || !shortcut(e) || topWindow() !== root) return;
    const k = e.key.toLowerCase();
    if (k === 's' && !cards) { e.preventDefault(); openSkills(); return; }
    if (k === 'i') { e.preventDefault(); openItems(); return; }
    if (hold) return;
    if (k === 'a') act('attack');
    else if (k === 'c' && souls) { if (!soulRefuse(mine?.cm, f.round)) act('swap'); }
    else if (k === 'c' && ghost) { if (!stepRefuse(mine?.cm, f.round)) act('swap'); }
    else if (k === 'c' && desk) { const to = rewrites(target?.cs, f.round, written, pageReady)[0]?.st; if (to && !rewriteRefuse(mine?.cm, target?.cs, to, f.round)) act(`rewrite:${to}`); }
    else if (k === 'c' && tide) { if (!callRefuse(mine?.cm, f.round)) act('swap'); }
    else if (tide && 'xfgb'.includes(k)) { const id = finds(mine?.cm)['xfgb'.indexOf(k)]; if (id) act(`take:${id}`); }
    else if (k === 'v' && bench.length) { const s = bench.find((x) => isRefrain(x.sk) || isStrike(x.sk) || isShoal(x.sk) || isSpring(x.sk) || isTear(x.sk) || isCross(x.sk) || isVent(x.sk) || isWord(x.sk) || isSnap(x.sk) || isSide(x.sk) || isProvoke(x.sk)); if (s && !benchWhy(s.sk)) useSkill(s); }
    else if (k === 'd') { if (!out) act('guard'); }
    else if (k === 'w') act('skip');
    else if (k === 'r') { if (f.duel && dist < 8 && !fbLeft) act('retreat'); }
    else if (/^[0-9]$/.test(k)) {
      const s = skills[k === '0' ? 9 : Number(k) - 1];
      if (s && !skillWhy(s)) useSkill(s);
    } else return;
    e.preventDefault();
  }

  const outcome = $derived.by(() => {
    if (!f || f.status !== 'done') return null;
    if (f.winner === 'draw') return { title: 'A draw', cls: '' };
    if (f.siege) {
      const held = f.winner !== 'a';
      const t = held ? __t('{0} hold {1}', [f.siege.defender ?? __t('The defenders'), f.siege.land]) : `${f.siege.attacker} takes ${f.siege.land}`;
      if (watching) return { title: t, cls: '' };
      return { title: t, cls: (f.winner === mySide || (held && mySide === 'b')) ? 'win' : 'loss' };
    }
    if (watching) return { title: `${f.winner === 'a' ? f.side_a : f.side_b} won`, cls: '' };
    return f.winner === mySide ? { title: 'Victory!', cls: 'win' } : { title: 'Defeat', cls: 'loss' };
  });
  const siege = $derived(f?.siege ?? null);
  // v0.39.4: the scene of a duel (BattleStage).
  const place = $derived(siege ? 'scene-siege-battle' : f?.sea ? 'scene-harbour-departure' : 'scene-pvp-arena');
  const myFigure = $derived(game.me ? heroUrl({ race: game.me.character.race, look: game.me.character.portrait }, outfit(wornOf(game.me.inventory))) : null);
  const figure = (x: LiveFighter) => (x.i === meI ? myFigure : figureOf(x.name));
  $effect(() => { if (f?.duel) void loadFigures(f.fighters.filter((x) => x.i !== meI).map((x) => x.name)); });
  const sideName = (s: 'a' | 'b') => (siege ? (s === 'a' ? `${siege.attacker} (besiegers)` : `${siege.defender ?? 'Defenders'} (defenders)`) : s === 'a' ? f?.side_a : f?.side_b);
  const men = (x: LiveFighter) => Math.min(x.men ?? 1, Math.ceil(x.hp / Math.max(1, x.shp ?? 1)));
  const myRating = $derived(f?.rating && !watching ? (mySide === 'a' ? { d: f.rating.a, now: f.rating.a_now } : { d: f.rating.b, now: f.rating.b_now }) : null);

  function chips(x: LiveFighter): { t: string; c: string; tip: string }[] {
    const out: { t: string; c: string; tip: string }[] = [];
    if (x.out === 'ko') return [{ t: 'fallen', c: 'danger', tip: '' }];
    if (x.out === 'yield') return [{ t: 'yielded', c: 'danger', tip: '' }];
    for (const m of mechChips(x.cm, x.role, f?.round ?? 0)) out.push({ t: `${m.icon} ${m.text}`, c: 'state', tip: m.title });
    const an = x.i === meI ? f?.me?.an : null, ad = an ? game.answers.find((a) => a.id === an.id) : null;
    if (an && ad) { const ac = answerChip(ad, an, f?.round ?? 0); out.push({ t: ac.text, c: ac.ready ? 'good' : '', tip: `${answerWhen(ad)}: ${ad.what}` }); }
    // v0.35.4: whoever carries the banner of their side, and the hands turned to this one.
    const b = f?.ba?.[x.side], rd = f?.round ?? 0, fo = focusNow(x.fo, rd);
    if (b && b.by === String(x.i)) { const k = bannerTurns(b, rd); out.push({ t: k > 0 ? `⚑ ${__t('banner: +{0}% damage, −{1}% taken', [bannerDmg(b, k), bannerGuard(b, k)])}` : `⚑ ${__t('banner, from the next turn')}`, c: 'state', tip: 'Their whole side fights better by it, and better every turn. It falls when its bearer steps back, or when a heavy blow gets through' }); }
    if (fo) out.push({ t: `📣 ${__t('Focus')} +${fo.pct}% · ${fo.left}`, c: 'danger', tip: 'Every new hand that strikes makes all blows on them stronger, 5 hands at most' });
    if (x.guard) out.push({ t: '🛡 defending', c: 'good', tip: 'Takes half damage until their next turn' });
    if (x.stun > 0) out.push({ t: '💫 stunned', c: 'danger', tip: 'Loses the next turn' });
    else if (x.steady > 0) out.push({ t: '✊ steady', c: 'state', tip: `Has just shaken off a stun and cannot be stunned for ${x.steady} more turn${x.steady === 1 ? '' : 's'}` });
    if (isBroken(x.po, f?.round ?? 0)) out.push({ t: '💥 broken', c: 'danger', tip: 'Poise broken: takes 20% more damage until the end of the round' });
    else if (x.po?.m && (x.po.n ?? x.po.m) < x.po.m) out.push({ t: `◆ Poise ${x.po.n}/${x.po.m}`, c: 'state', tip: 'Every combo cracks it. At zero the hero is Broken' });
    // v0.35.0: open to more damage, and (for a Mimic) the last skill of a rival, which an Echo may meet.
    for (const o of x.cm?.o ?? []) { const t = game.oaths.find((q) => q.id === o); if (t) out.push({ t: `📜 ${t.name}`, c: 'state', tip: t.rule }); }
    if (x.fbn && x.fbn.u >= (f?.round ?? 0)) out.push({ t: `✋ ${__t('forbidden')} · ${x.fbn.u - (f?.round ?? 0) + 1}`, c: 'danger', tip: 'Every skill they use all the same hurts them' });
    if (x.mk && x.mk.u >= (f?.round ?? 0)) out.push({ t: `🎯 open +${Math.round(x.mk.p * 100)}% · ${x.mk.u - (f?.round ?? 0) + 1}`, c: 'danger', tip: 'Takes more damage' });
    if (mine?.class === 'mimic' && x.side !== mine.side && x.lmv?.mv && x.lmv.r >= (f?.round ?? 0) - 1) out.push({ t: `👥 ${__t('last: {0}', [game.monsterMoves[x.lmv.mv]?.name ?? x.lmv.mv])}`, c: 'combo', tip: 'The kind of move their last skill was. Your Echo of the same move clashes with it: 35% stronger, their skill rests 2 turns longer and their Poise cracks.' });
    for (const o of openStates(x.cs, f?.round ?? 0)) out.push({ t: `${stateLook(o.id).icon} ${STATE_TEXT[o.id].name} · ${o.left}`, c: 'combo', tip: STATE_TEXT[o.id].text });
    if (x.weak) out.push({ t: `⬇ ${Math.round(x.weak.p * 100)}% weaker · ${x.weak.t}`, c: 'danger', tip: 'Deals less damage' });
    for (const d of x.dots) out.push({ t: `☠ ${d.name} ${d.d}/turn · ${d.t}`, c: 'danger', tip: 'Damage at the start of each of their turns' });
    for (const b of x.buffs) out.push({ t: `⬆ ${b.name} · ${Math.max(1, b.t + 1)}`, c: 'state', tip: b.k === 'atk' ? 'More attack' : b.k === 'crit' ? 'More critical hits' : 'More resistance to everything' });
    for (const p of x.pets) out.push({ t: p.part ? `⚙ ${p.name} · ${__t('{0} parts', [p.part])}` : `🐾 ${p.name}${p.turns ? ` · ${p.turns}` : ''}`, c: '', tip: 'Strikes after its master\'s turn' });
    return out;
  }
</script>

{#snippet cardNotes(sk: Skill)}
  {@const cb = forOne(sk) || !target ? null : closes(target.cs, sk, f?.round ?? 0)}
  {@const x = omenNote(mine?.cm, sk.fx)}
  {#if forOne(sk)}<span class="good small">→ {helpTarget ? helpTarget.name : 'you'}</span>{/if}
  {#if x}<span class="small cbl" style="--c:#4fc3c9">◉ {__t('+{0}% of attack', [x.n])}</span>{/if}
  {#if cb}<span class="small cbl" style="--c:{stateLook(cb).color}" title={STATE_TEXT[cb].text}>🔗 {stateLook(cb).icon} {STATE_TEXT[cb].name}</span>{:else}<ComboTag skill={sk} short />{/if}
{/snippet}

{#snippet clockRow(f: LiveFight)}
  {#if actor}
    <div class="clock" class:mine={myTurn} class:low={secs <= 8}>
      <span class="who">{myTurn ? 'Your turn' : `${actor.name}'s turn`}</span>
      <span class="track"><span class="fill" style:transform="scaleX({Math.max(0, Math.min(1, secs / f.turn_secs))})"></span></span>
      <span class="secs">{U(secs, 's')}</span>
      {#if docked && !myTurn}<Info label="How a fight works"><p>{siege ? `Each hero has ${f.turn_secs} seconds this round (20 s + 3 s for each hero playing, shared out). A hero who lets the clock run out is played by the server for that turn and keeps command. Garrison companies act at once.` : 'A hero who lets the clock run out fights on instinct; three missed turns in a row forfeit the fight.'}</p></Info>{/if}
    </div>
  {/if}
{/snippet}

{#snippet classCard(mine: LiveFighter)}
  {@const rd = f?.round ?? 0}
  {#if bench.length && hasBoiler(mine.cm)}<Boiler cm={mine.cm!} kit={bench.map((s) => effSkill(s.sk))} known={game.me?.character.mixes ?? []} why={benchWhy} busy={hold} ondo={(k) => { const s = bench.find((x) => x.id === k.id); if (s) useSkill(s); }} />{/if}
  {#if oath}<OathCard cm={mine.cm!} oaths={game.oaths} kit={bench.map((s) => effSkill(s.sk))} why={benchWhy} busy={hold} ondo={(k) => { const s = bench.find((x) => x.id === k.id); if (s) useSkill(s); }} onswear={(id) => act(`swear:${id}`)} />{/if}
  {#if souls}<SoulCard cm={mine.cm!} hp={mine.hp} max={mine.max} turn={rd} kit={bench.map((s) => effSkill(s.sk))} why={benchWhy} busy={hold} ondo={(k) => { const s = bench.find((x) => x.id === k.id); if (s) useSkill(s); }} onswap={() => act('swap')} />{/if}
  {#if ghost}<GhostCard cm={mine.cm!} hp={mine.hp} max={mine.max} turn={rd} kit={bench.map((s) => effSkill(s.sk))} why={benchWhy} busy={hold} ondo={(k) => { const s = bench.find((x) => x.id === k.id); if (s) useSkill(s); }} onswap={() => act('swap')} />{/if}
  {#if desk}<VerseCard cm={mine.cm!} turn={rd} cs={target?.cs} mine={written} kit={bench.map((s) => effSkill(s.sk))} why={benchWhy} ready={pageReady} busy={hold} seed={rd > 0 ? mine.name.length : 0} ondo={(k) => { const s = bench.find((x) => x.id === k.id); if (s) useSkill(s); }} onrewrite={(st) => act(`rewrite:${st}`)} />{/if}
  {#if tide}<TideCard cm={mine.cm!} turn={rd} kit={bench.map((s) => effSkill(s.sk))} why={benchWhy} busy={hold} ondo={(k) => { const s = bench.find((x) => x.id === k.id); if (s) useSkill(s); }} oncall={() => act('swap')} ontake={(id) => act(`take:${id}`)} />{/if}
  {#if cmd}<CommandCard cm={mine.cm!} turn={rd} level={mine.level} banner={ba} mine={baMine} pets={follow} allies={(f?.fighters ?? []).filter((x) => x.side === mine.side && x.i !== mine.i && !x.out && !x.company && x.id).map((x) => ({ id: x.id!, name: x.name }))} focus={target?.fo ?? null} ring kit={bench.map((s) => s.sk)} cd={(id) => bench.find((x) => x.id === id)?.cd ?? 0} busy={hold} onact={act} />{/if}
  {#if hours}<HourCard cm={mine.cm!} turn={rd} level={mine.level} hp={mine.hp} max={mine.max} healPow={game.me?.stats.heal_pow ?? 0} ring kit={bench.map((s) => s.sk)} cd={(id) => bench.find((x) => x.id === id)?.cd ?? 0} busy={hold} onact={act} />{/if}
  {#if cards}<OmenCard cm={mine.cm!} turn={rd} level={mine.level} mana={mine.mana} foe={target?.name ?? ''} ring hand={skills.map((s) => effSkill(s.sk))} all={deck.map((s) => effSkill(s.sk))} kit={bench.map((s) => s.sk)} cd={(id) => bench.find((x) => x.id === id)?.cd ?? 0} why={(k) => { const s = skills.find((x) => x.id === k.id); return s ? skillWhy(s) : ''; }} notes={cardNotes} busy={hold} onplay={(k) => { const s = skills.find((x) => x.id === k.id); if (s) useSkill(s); }} onact={act} />{/if}
{/snippet}

{#snippet itemList()}
  <div class="kit">
    {#each kit as k (k.id)}
      <button disabled={hold || k.left < 1} onclick={() => act(`use:${k.id}`)} title={k.left < 1 ? 'Your belt has no more uses of this kind in this fight' : ''}>
        <strong>{k.name}</strong> <span class="muted">×{k.qty}</span>{#if breaks(`use:${k.id}`, null, k.heal_pct > 0)}<OathCrack />{/if}<br /><span class="small muted">{itemText(k)}{k.left < 1 ? ' · belt used up' : ''}</span>
      </button>
    {/each}
  </div>
{/snippet}

{#snippet skillList(f: LiveFight)}
  <div class="skills">
    {#each skills as s, n (s.id)}
      {@const why = skillWhy(s)}
      {@const cb = forOne(s.sk) || !target ? null : closes(target.cs, effSkill(s.sk), f.round)}
      {@const nt = oath ? oathNote(mine?.cm, s.sk.fx) : null}
      {@const cn = cmd ? commandNote(mine?.cm, s.sk.fx, bannerTurns(ba, f.round)) : null}
      {@const hn = hours ? hourNote(mine?.cm, s.sk.fx) : null}
      {@const gn = ghost ? ghostNote(mine?.cm, s.sk.fx, mine?.hp ?? 0, mine?.max ?? 1) : null}
      {@const vn = desk ? verseNote(mine?.cm, effSkill(s.sk), !!cb) : null}
      {@const wn = tide ? tideNote(mine?.cm, effSkill(s.sk)) : null}
      {@const sn = souls ? soulNote(mine?.cm, s.sk.fx) : null}
      {@const meets = !!target?.lmv?.mv && target.lmv.r >= f.round - 1 && !!echoOf(s.sk) && (echoOf(s.sk) === target.lmv.mv || fullLikeness(mine?.cm))}
      <button class="skill" class:lit={(!!cb || meets) && !why} style={meets ? '--c:#d66aa8' : cb ? `--c:${stateLook(cb).color}` : ''} disabled={hold || !!why} onclick={() => useSkill(s)} title="{s.sk.description}{why ? `\n${why}` : ''}">
        <SkillIcon skill={s.sk} size={30} dim={!!why} />
        <span class="sn">
          <span class="t">{#if souls && soulOf(s.sk)}<SoulMark soul={soulOf(s.sk)!} size={15} />{' '}{/if}{isEcho(s.sk) && !isGreat(s.sk) ? `👥 ${plainEcho(s.sk.name)}` : s.sk.name}<PlanTick fits={fits(`skill:${s.id}`, s.sk)} />{#if forOne(s.sk)}<span class="good small">{' '}→ {helpTarget ? helpTarget.name : 'you'}</span>{:else if s.sk.mult && foes.length > 1 && target}<span class="muted small">{' '}→ {target.name}</span>{/if}</span>
          <span class="small muted">{why || `${s.sk.mana} mana`}{#if !why && n < 9}<span class="keyh">{` · key ${n + 1}`}</span>{/if} {#if !cb && !meets}<ComboTag skill={effSkill(s.sk)} short />{/if}</span>
          {#if breaks(`skill:${s.id}`, effSkill(s.sk))}<span class="small cbl" style="--c:#d0544a">✗ Breaks your oath</span>{/if}
          {#if nt && nt.k !== 'swears'}<span class="small cbl" style="--c:#d9c07a">⚖ {__t('+{0}% of attack', [nt.n])}</span>{/if}
          {#if gn}<span class="small cbl" style="--c:#b7c9a2">👻 {__t('+{0}% of attack', [gn.n])}{gn.k === 'snuff' ? ', ' + __t('and a candle goes out') : ''}</span>{/if}
          {#if vn}<span class="small cbl" style="--c:#e9dfc6">✒️ {vn.rhyme ? __t('it rhymes') + ', ' : ''}{__t('+{0}% damage', [vn.all])}{vn.great && vn.words ? ', ' + __t('and the sentence is gone') : ''}</span>{/if}
          {#if wn}<span class="small cbl" style="--c:#6ec3dd">🌊 {wn.fit ? (wn.dmg > 0 ? __t('fits the tide: +{0}% damage', [wn.dmg]) : __t('fits the tide')) : ''}{wn.fit && wn.n > 0 ? ' · ' : ''}{wn.n > 0 ? __t('+{0}% of attack', [wn.n]) : ''}{wn.all ? ', ' + __t('and all the Swell is gone') : ''}</span>{/if}
          {#if souls && !why && soulOther(mine?.cm, s.sk)}<span class="small cbl" style="--c:#c9b27c">{soulOf(s.sk) === 'n' ? '⇄ the Night comes out for it' : '⇄ the Day comes out for it'}</span>{/if}
          {#if sn && sn.k !== 'change'}<span class="small cbl" style="--c:#c9b27c">{__t('+{0}% of attack', [sn.n])}</span>{/if}
          {#if hn}<span class="small cbl" style="--c:#dcb77f">⧗ {hn.k === 'again' ? __t('and {0} damage again', [hn.n.toLocaleString()]) : __t('+{0}% of attack', [hn.n])}</span>{/if}
          {#if cn}<span class="small cbl" style="--c:#e08a92">⚑ {__t('+{0}% of attack', [cn.n])}</span>{/if}
          {#if meets}<span class="small cbl" title="Meets their last skill: 35% stronger, that skill rests 2 turns longer, and their Poise cracks twice.">💥 clash</span>{/if}
          {#if cb}<span class="small cbl" title={STATE_TEXT[cb].text}>🔗 {stateLook(cb).icon} {STATE_TEXT[cb].name}</span>{/if}
        </span>
      </button>
    {/each}
  </div>
{/snippet}

<svelte:window onkeydown={onKey} bind:innerHeight={high} />

<!-- Challenges reach you wherever you are in the game. -->
{#if !f || f.status !== 'active'}
  {#each pvp.challenges.filter((c) => !c.mine) as c (c.id)}
    <div class="callout" role="alert">
      <span class="grow">
        ⚔ <strong>{c.side_a}</strong> challenge{c.side_a.includes(',') ? '' : 's'} {c.side_b.includes(',') ? 'your party' : 'you'} to a live fight{#if c.stake && c.kind === '1v1'}, <strong>{c.stake.toLocaleString()} gold</strong> each{/if}.
        {#if c.stake && c.kind !== '1v1'}You and {c.challenger} stake <strong>{c.stake.toLocaleString()} gold</strong> each, the others fight for honour.{/if}
        <span class="muted small">{Math.max(0, Math.round((new Date(c.expires_at).getTime() - (now + game.clockSkewMs)) / 1000))}s to answer</span>
      </span>
      <button class="primary" disabled={pvp.acting || !!game.me?.battle || !!game.me?.character.action} title={game.me?.battle || game.me?.character.action ? 'Finish what you are doing first' : ''} onclick={() => acceptLive(c.id)}>Fight</button>
      <button disabled={pvp.acting} onclick={() => refuseLive(c.id, false)}>Refuse</button>
    </div>
  {/each}
{/if}

{#if f}
  <div class="ring-backdrop" role="presentation">
    <div class="panel ring" role="dialog" aria-label="Fight between heroes" aria-modal="true" tabindex="-1" data-stays={active && mine ? true : undefined} bind:this={root} {@attach holdFocus} onkeydown={(e) => e.key === 'Escape' && closeFight()}>
      {#if f.duel && left[0] && right[0]}
        {@const l = left[0]}{@const o = right[0]}
        <!-- v0.39.4: the two of them stand in the ring, in the gear they wear. -->
        <BattleStage scene={place} hero={{ key: `${l.i}`, name: l.name, url: figure(l), out: !!l.out }} heroHp={l.hp} foe={{ key: `${o.i}`, name: o.name, url: figure(o), out: !!o.out }} foeHp={o.hp} foeKey={`${f.id}`}
          pets={l.pets.map((p) => ({ icon: p.part ? '⚙' : '🐾', art: petArt(p), name: p.name, down: false }))} {dist} reach={l.reach} foeReach={o.reach} guarding={!!l.guard} stunned={o.stun > 0}
          caption={active ? __t('{0} apart · reach {1} and {2}', [plural(dist, 'step', 'steps'), l.reach, o.reach]) + (mine ? ' · ' + (inReach ? __t('you can strike') : __t('out of your reach')) : '') : ''} />
      {:else}<ArtSlot slot={place} />{/if}
      <div class="spread head">
        <h2>⚔ {siege ? `The battle for ${siege.land}` : f.sea ? __t('The fight on the deck') : KIND_TEXT[f.kind]}{#if !screen.phone}{' '}<span class="muted small">{siege ? `${siege.attacker} vs ${siege.defender ?? 'the defenders'}` : `${f.side_a} vs ${f.side_b}`}</span>{/if}</h2>
        <span class="muted small">
          {#if f.stake}<span class="gold">{honour ? __t('{0} gold each from {1}', [f.stake.toLocaleString(), stakerNames(f)]) : `${f.stake.toLocaleString()} gold each`}</span> ·{' '}{/if}Round {Math.min(f.round, f.max_rounds)}/{f.max_rounds}{watching ? ' · watching' : ''}
        </span>
      </div>

      {#if active && actor}{#if !docked}{@render clockRow(f)}{/if}
      {:else if outcome}
        <div class="outcome {outcome.cls}">
          <strong>{outcome.title}</strong>
          {#if f.stake && f.winner !== 'draw' && !watching}
            <span>{!iStaked ? `You fought for honour: your own gold was not at stake.` : f.winner === mySide ? `You take the pot.` : `The stake of ${f.stake.toLocaleString()} gold is gone.`}</span>
          {/if}
          {#if myRating}<span class:good={myRating.d > 0} class:bad={myRating.d < 0}>Duel rating {myRating.d >= 0 ? '+' : ''}{myRating.d} → {myRating.now}</span>{/if}
        </div>
      {/if}

      {#if siege && mine?.ai && active && !mine.out}
        <div class="instinct small">
          <span>{mine.away ? 'You were away, so your hero fights on instinct.' : 'Your hero fights on instinct.'}</span>
          <button class="primary" disabled={pvp.acting} onclick={() => say('control')}>Take command</button>
        </div>
      {/if}
      <div class="sides" class:many={Math.max(left.length, right.length) > 3}>
        {#each [left, right] as group, gi (gi)}
          <div class="side" class:enemy={gi === 1}>
            {#if siege}<div class="sidename small muted">{sideName(group[0]?.side ?? (gi === 0 ? mySide : mySide === 'a' ? 'b' : 'a'))}</div>{/if}
            {#each group as x (x.i)}
              {@const isActor = active && f.actor === x.i}
              {@const canHelp = gi === 0 && myTurn && hasForOne && !x.out && !x.company && x.i !== meI}
              {@const canAim = (gi === 1 && myTurn && !x.out && foes.length > 1) || canHelp}
              <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
              <div class="card" class:actor={isActor} class:out={!!x.out} class:aim={gi === 1 && target?.i === x.i && foes.length > 1 && active}
                class:helped={gi === 0 && helpTarget?.i === x.i && active}
                class:me={x.i === meI} role={canAim ? 'button' : undefined} tabindex={canAim ? 0 : undefined}
                onclick={() => { if (canHelp) help = help === x.i ? null : x.i; else if (canAim) aim = x.i; }}
                onkeydown={(e) => { if (e.key !== 'Enter') return; if (canHelp) help = help === x.i ? null : x.i; else if (canAim) aim = x.i; }}>
                <div class="spread small">
                  <span class="nm">{#if x.company}<span title="Garrison company, fights on its own">{x.icon ?? '🛡'}</span>{' '}{/if}<strong>{x.name}</strong> <span class="muted">{x.company ? `${men(x)}/${x.men} soldiers` : `${className(x.class)} ${x.level}`}</span>{#if x.ai && !x.company}<span class="muted" title="Played by the server until they take command">&nbsp;· on instinct</span>{/if}</span>
                  {#if isActor}
                    <span class="pips" title="Attacks left this turn">{#each { length: x.swings_total ?? 1 } as _, i}<span class="pip" class:spent={i >= x.swings}></span>{/each}</span>
                  {:else if f.status === 'done'}
                    <span class="muted">{x.dealt.toLocaleString()} dealt</span>
                  {/if}
                </div>
                {#key x.cm?.a}<DualMeter hp={bodyDown(x.cm) ? 0 : x.hp} maxHp={x.max} mana={x.mana} maxMana={x.mmax} shield={x.shield} ally={gi === 0 && x.i !== meI} labels={false} />{/key}
                {#if canHelp}<span class="aimhint small muted">{helpTarget?.i === x.i ? '💚 your heals and shields go here' : screen.phone ? 'tap to help with heals and shields' : 'click to help with heals and shields'}</span>
                {:else if canAim}<span class="aimhint small muted">{target?.i === x.i ? '◎ your target' : screen.phone ? 'tap to aim' : 'click to aim'}</span>{/if}
                <div class="chips">
                  {#each chips(x) as c, ci (ci)}<span class="chip {c.c}" title={c.tip}>{c.t}</span>{/each}
                </div>
              </div>
            {/each}
          </div>
        {/each}
      </div>


      <ol class="log" bind:this={logBox} aria-live="polite">
        {#each f.log as l, i (f.log_from + i)}
          {#if l.r > 0 && (i === 0 || f.log[i - 1].r !== l.r)}<li class="rnd">Round {l.r}</li>{/if}
          <li class={l.s === 'info' ? 'info' : l.s === mySide ? 'ours' : 'theirs'}>{ringText(l, names, mine?.name)}</li>
        {/each}
      </ol>

      {#if active && mine && !mine.out && !docked}
        <!-- A siege, and the hero fights on instinct: the box above takes them back. -->
        <div class="foot"><button class="link small" onclick={giveUp}>Leave the field</button></div>
      {:else if docked && mine}
        {#if !line}{@render classCard(mine)}{/if}
        <!-- As in every other fight: the clock, the skills and the buttons stay at the bottom, whatever stands above, and they stay where they are when the turn goes over. -->
        <div class="dock">
          {@render clockRow(f)}
          {#if seers.length && myTurn}<p class="small seen">☽ {__t('{0} has foretold what you do first in this turn: an attack, a skill or neither. Only {0} knows which.', [seers[0].name])}</p>{/if}
          {#if line}<ClassLine {line} open={sheet === 'card'} busy={hold} onopen={() => (sheet = 'card')} onact={byLine} />{/if}
          {#if bar.length && (screen.phone || (!skillsOpen && (!cards || line)))}<SkillBar tiles={bar} busy={hold} onuse={(k) => { const s = skills.find((x) => x.id === k.id); if (s) useSkill(s); }} />{/if}
          <div class="actions">
            <button class="primary big" aria-disabled={hold} onclick={() => act('attack')}
              title={f.me?.noatk ? 'Your hands are full: gather 12% mana instead. Ends your turn.' : inReach ? 'A basic attack (key A). You get one for each point of attack speed.' : 'Out of reach: step closer. Ends your turn.'}>
              {f.me?.noatk ? 'Channel' : inReach ? `Attack${foes.length > 1 && target && !screen.phone ? ` ${target.name}` : ''}` : 'Advance'}{#if breaks('attack')}<OathCrack />{/if}<PlanTick fits={fits('attack')} />
            </button>
            {#if debtor}{@const wait = Math.max(0, f.round - debtor.cm!.db![0])}<button class="owed" aria-disabled={hold} onclick={() => act('call')} title="They have borrowed a turn, and it is yours to take: you act once more this turn. Every round you wait makes that turn 12% stronger. After 3 rounds it comes to you by itself.">⌛ Take their turn{wait > 0 ? ` (+${12 * wait}%)` : ''}</button>{/if}
            <button class="guard" disabled={out} aria-disabled={hold} onclick={() => act('guard')} title="End your turn. Every blow against you is halved until your next turn (key D).">Defend{#if breaks('guard')}<OathCrack />{/if}<PlanTick fits={fits('guard')} /></button>
            {#if skills.length && !cards}<button class="drop" class:open={skillsOpen && !screen.phone} aria-expanded={screen.phone ? sheet === 'skills' : skillsOpen} onclick={openSkills} title="What each of your skills does (key S). Opening the list does not use your turn."><span>Skills</span><span class="caret" aria-hidden="true">{skillsOpen && !screen.phone ? '▴' : '▾'}</span></button>{/if}
            <button class="drop" class:open={itemsOpen} disabled={out || !kit.length} aria-expanded={screen.phone ? sheet === 'items' : itemsOpen} onclick={openItems} title="What you carry on your belt. Using one ends your turn, and it is really used up."><span>{brief ? __t('Items {0}', [kitCount]) : __t('Items ({0})', [kitCount])}</span><span class="caret" aria-hidden="true">{itemsOpen ? '▴' : '▾'}</span></button>
            {#if f.duel}
              <button disabled={dist >= 8 || fbLeft > 0} aria-disabled={hold} onclick={() => act('retreat')} title="Step back {f.me?.move ?? 1}; ends your turn. Once every 4 rounds.">{brief ? __t('Step back') : __t('Fall back')}{fbLeft > 0 ? ` (${fbLeft})` : ''}{#if breaks('retreat')}<OathCrack />{/if}</button>
            {/if}
            <button aria-disabled={hold} onclick={() => act('skip')} title="End your turn without acting">{brief ? __t('Pass turn') : __t('Skip turn')}{#if breaks('skip')}<OathCrack />{/if}</button>
            {#if siege}<button disabled={pvp.acting} onclick={() => say('instinct')} title="Fight on instinct: the server plays your hero until you take command again">{__t('Instinct')}</button>{/if}
            <button disabled={pvp.acting} onclick={giveUp} title={siege ? 'Leave the field' : 'Give up this fight'}>{siege ? __t('Leave') : __t('Yield')}</button>
          </div>
        </div>
        {#if itemsOpen && !out && !screen.phone}
          {@render itemList()}
        {/if}
        {#if skills.length && !cards && skillsOpen && !screen.phone}
          {@render skillList(f)}
        {/if}
      {:else if active}
        <div class="foot">
          <span class="small muted">{mine?.out ? 'You are out of this fight. Your side fights on.' : 'You are watching.'}</span>
          {#if watching}<button onclick={closeFight}>Leave</button>{/if}
        </div>
      {:else}
        <div class="foot">
          <span class="small muted">{siege ? 'The land panel keeps the report of this battle. Nobody is hurt for real: you leave the field with the health and mana you came with.' : f.sea ? __t('Whoever wins the deck of the other ship has beaten it. Nobody is hurt for real.') : 'Nobody is hurt for real: you leave the ring with the health and mana you came with.'}</span>
          {#if f.me && f.fighters.length === 2 && !f.sea}
            <button disabled={pvp.acting} onclick={() => f && rematch(f)} title="Challenge the same hero again, with the same stake.">Rematch</button>
          {/if}
          <button class="primary" onclick={closeFight}>Close</button>
        </div>
      {/if}
    </div>
  </div>
  {#if sheet && docked && mine}
    <PhoneSheet title={sheet === 'items' ? __t('Items') : sheet === 'skills' ? __t('Skills') : (line?.name ?? '')} z="67" onclose={() => (sheet = null)}>
      {#snippet head()}{@render clockRow(f)}{/snippet}
      {#if sheet === 'items'}{@render itemList()}{:else if sheet === 'skills'}{@render skillList(f)}{:else}{@render classCard(mine)}<KitWords kit={bench.map((s) => s.sk)} known={game.me?.character.mixes ?? []} />{/if}
    </PhoneSheet>
  {/if}
{/if}

<style>
  .callout { position: fixed; left: 50%; top: 0.6rem; transform: translateX(-50%); z-index: 70; width: min(560px, calc(100vw - 1rem));
    display: flex; flex-wrap: wrap; align-items: center; gap: 0.5rem; padding: 0.6rem 0.8rem; border-radius: 12px;
    background: #2a1d17; border: 1px solid #a5523f; box-shadow: 0 8px 28px rgba(0, 0, 0, 0.55); }
  .grow { flex: 1 1 14rem; }
  .ring-backdrop { position: fixed; inset: 0; z-index: 66; background: rgba(8, 7, 5, 0.78); display: grid; place-items: center; padding: 0.8rem; }
  .ring { width: min(820px, 100%); max-height: calc(100dvh - 1.6rem); overflow: auto; display: grid; grid-auto-rows: max-content; gap: 0.6rem; border-color: #5a4630; }
  /* v0.33.7: on a computer the picture stays small enough to leave room for the fight (it lay over the title and the clock). */
  @media (min-width: 700px) { .ring :global(.art.banner) { max-width: min(640px, 32vh); } }
  .head h2 { margin: 0; }
  .gold { color: var(--accent); }
  .clock { display: grid; grid-template-columns: auto 1fr auto; grid-auto-flow: column; grid-auto-columns: auto; align-items: center; gap: 0.6rem; padding: 0.35rem 0.6rem; border-radius: 8px; background: rgba(91, 155, 213, 0.12); }
  .clock.mine { background: rgba(201, 161, 74, 0.16); }
  .clock .who { font-weight: 600; }
  .clock.mine .who { color: var(--accent); }
  .clock .track { height: 6px; border-radius: 3px; background: rgba(255, 255, 255, 0.08); overflow: hidden; }
  .clock .fill { display: block; height: 100%; background: #5b9bd5; transform-origin: left; transition: transform 0.25s linear; will-change: transform; } /* see TurnClock */
  .clock.mine .fill { background: var(--accent); }
  .clock.low .fill { background: var(--bad); }
  .clock .secs { font-variant-numeric: tabular-nums; min-width: 2.2rem; text-align: right; }
  .clock.low .secs { color: var(--bad-text); }
  .outcome { display: flex; flex-wrap: wrap; gap: 0.3rem 0.8rem; align-items: baseline; padding: 0.5rem 0.7rem; border-radius: 8px; background: rgba(255, 255, 255, 0.05); }
  .outcome strong { font-size: 1.25rem; }
  .outcome.win { background: rgba(201, 161, 74, 0.16); } .outcome.win strong { color: var(--accent); }
  .outcome.loss { background: rgba(208, 100, 79, 0.12); } .outcome.loss strong { color: var(--bad-text); }
  .sides { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 0.6rem; }
  /* From four a side: small tiles, two beside each other; nothing scrolls inside the window. */
  .sides.many .side { grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 0.3rem; }
  .sides.many .sidename { grid-column: 1 / -1; }
  .many .card { padding: 0.3rem 0.4rem; gap: 0.2rem; align-content: start; }
  .many .chips { flex-wrap: nowrap; overflow: hidden; min-height: 0; }
  .many .chips .chip { flex: none; }
  .many .aimhint { display: none; }
  .ring :global(.stage) { --h: clamp(150px, 24vh, 240px); }
  .sidename { font-weight: 600; }
  .aimhint { justify-self: end; }
  .instinct { display: flex; align-items: center; gap: 0.6rem; flex-wrap: wrap; padding: 0.45rem 0.6rem; border-radius: 10px; background: rgba(201, 161, 74, 0.12); border: 1px solid rgba(201, 161, 74, 0.4); }
  .instinct span { flex: 1; }
  .side { display: grid; gap: 0.4rem; align-content: start; min-width: 0; }
  .card > .spread { min-width: 0; }
  .card { padding: 0.45rem 0.55rem; border-radius: 10px; border: 1px solid var(--line); background: var(--panel-2); display: grid; gap: 0.3rem; min-width: 0; }
  .side.enemy .card { border-color: #4a3029; }
  .card.me { border-color: #5d6b45; }
  .card.actor { box-shadow: 0 0 0 2px color-mix(in srgb, var(--accent) 70%, transparent); }
  .card.aim { border-color: var(--bad); }
  .card[role='button'] { cursor: pointer; }
  .card.out { opacity: 0.5; }
  .nm { min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .pips { white-space: nowrap; }
  .pip { display: inline-block; width: 9px; height: 9px; border-radius: 50%; background: var(--accent); margin-left: 3px; }
  .pip.spent { background: var(--line); }
  .chips { display: flex; flex-wrap: wrap; gap: 0.25rem; min-height: 1.2rem; }
  .chip { --c: var(--muted); border: 1px solid color-mix(in srgb, var(--c) 45%, transparent); color: var(--c); border-radius: 999px; padding: 0.02rem 0.45rem; font-size: max(0.72rem, var(--fs-min)); background: color-mix(in srgb, var(--c) 10%, transparent); }
  .chip.state { --c: var(--accent); } .chip.danger { --c: var(--bad); } .chip.good { --c: var(--good); } .chip.combo { --c: #f0c860; }
  .skill.lit { border-color: var(--c); box-shadow: inset 3px 0 0 var(--c); }
  .cbl { color: var(--c); font-weight: 600; }
  .log { list-style: none; margin: 0; padding: 0.4rem 0.6rem; height: clamp(110px, 24vh, 230px); overflow: auto; background: var(--bg); border-radius: 8px; font-size: 0.9rem; }
  .log li { padding: 0.1rem 0; }
  .log .rnd { color: var(--muted); font-size: max(0.72rem, var(--fs-min)); text-transform: uppercase; letter-spacing: 0.08em; margin-top: 0.3rem; }
  .log .theirs { color: #e0a090; } .log .info { color: var(--muted); font-style: italic; }
  /* v0.40.8: room beside the fight: the log stands there, and the skills are not below the edge of the window any more. */
  @media (min-width: 1100px) {
    .ring { position: relative; width: min(1160px, 94vw); padding-right: calc(1rem + 316px); }
    .ring > .log { position: absolute; top: 1rem; right: 1rem; bottom: 1rem; width: 300px; height: auto; box-sizing: border-box; }
  }
  /* The rules of the dock in Fight.svelte: Attack and Defend lead, the rest shares one row. */
  .actions { display: flex; flex-wrap: wrap; gap: 0.4rem; }
  .actions button { flex: 1 1 calc(20% - 0.4rem); min-width: 0; }
  .actions .big { flex: 1 1 55%; min-height: 52px; font-size: 1.1rem; }
  .actions .guard { flex: 1 1 30%; min-height: 52px; font-size: 1.05rem; }
  .seen { margin: 0; padding: 0.35rem 0.55rem; border-radius: 8px; border: 1px solid #4fc3c9; background: color-mix(in srgb, #4fc3c9 14%, var(--panel-2)); }
  .actions .owed { flex: 1 1 100%; border-color: #dcb77f; background: color-mix(in srgb, #dcb77f 18%, var(--panel-2)); }
  .actions .drop { display: flex; align-items: center; justify-content: space-between; gap: 0.3rem; background: transparent; border-style: dashed; }
  .actions .caret { font-size: 0.8em; color: var(--muted); }
  .actions .drop.open { border-style: solid; border-color: var(--accent); color: var(--accent); background: color-mix(in srgb, var(--accent) 10%, transparent); }
  .kit, .skills { display: grid; grid-template-columns: repeat(auto-fill, minmax(170px, 1fr)); gap: 0.4rem; }
  .kit button { text-align: left; }
  .skill { display: flex; align-items: center; gap: 0.5rem; text-align: left; padding: 0.35rem 0.5rem; min-height: 46px; }
  .sn { display: grid; min-width: 0; line-height: 1.2; }
  .sn .t { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .dock { display: grid; grid-template-columns: minmax(0, 1fr); gap: 0.5rem; }
  @media (min-width: 861px) { .ring > .dock { position: sticky; bottom: -1rem; z-index: 8; margin-inline: -1rem; padding: 0.6rem 1rem 0.75rem; background: var(--panel); border-top: 1px solid var(--line); } }
  @media (min-width: 1100px) {
    .ring > .dock { margin-right: 0; padding-right: 0; }
    .actions { flex-wrap: nowrap; }
    .actions button { flex: 1 1 0; min-height: 52px; padding-inline: 0.5rem; }
    .actions .big { flex: 2.2 1 0; }
    .actions .guard { flex: 1.4 1 0; }
    .actions:has(> .owed) { flex-wrap: wrap; }
    .actions .owed { flex: 1 1 100%; order: -1; }
  }
  @media (hover: none) { .keyh { display: none; } }
  .foot { display: flex; justify-content: flex-end; align-items: center; gap: 0.5rem; flex-wrap: wrap; }
  .foot .muted { margin-right: auto; }
  .danger { border-color: var(--bad); color: var(--bad-text); }
  @media (max-width: 860px) {
    .ring-backdrop { padding: 0; align-items: stretch; }
    /* v0.27.6: one column that scrolls as a whole. The old fixed grid rows squeezed the fighter list to a sliver
       when a hero had many skills, so on your turn you could not see who you were fighting.
       v0.40.3: laid out as every other fight on a phone (Fight.svelte): the log takes the room that is left, the dock is always in sight. */
    .ring { width: 100%; max-height: 100dvh; height: 100dvh; border-radius: 0; border: none; padding: calc(0.6rem + env(safe-area-inset-top)) calc(0.75rem + var(--notch-r)) calc(0.6rem + env(safe-area-inset-bottom)) calc(0.75rem + var(--notch-l)); display: flex; flex-direction: column; gap: 0.5rem; }
    .ring > :global(*) { flex-shrink: 0; }
    .head h2 { font-size: 1.1rem; }
    .sides { gap: 0.35rem; }
    .many .card { padding: 0.2rem 0.3rem; }
    /* What is on a hero takes one line and slides. */
    .chips { flex-wrap: nowrap; overflow-x: auto; scrollbar-width: none; min-height: 0; }
    .chips .chip { flex: none; white-space: nowrap; }
    .ring :global(.stage) { --h: clamp(96px, 17vh, 150px); }
    /* A party has no figures in the ring: the picture is a strip, the log gets the rest. */
    .ring :global(.art.banner) { aspect-ratio: auto; height: clamp(72px, 12vh, 120px); }
    .card { padding: 0.35rem 0.4rem; }
    /* v0.27.8: names and the damage dealt wrap inside the card instead of pushing the second column past the screen edge. */
    .card > .spread { flex-wrap: wrap; row-gap: 0; }
    .log { flex: 1 1 3rem; min-height: 3rem; height: auto; }
    .dock { order: 2; position: sticky; bottom: calc(-0.6rem - env(safe-area-inset-bottom)); z-index: 8; margin-inline: -0.75rem; padding: 0.35rem 0.75rem; background: var(--panel); }
    .foot { order: 3; }
    .kit, .skills { grid-template-columns: minmax(0, 1fr); }
    .sn .t { white-space: normal; overflow-wrap: break-word; }
    .actions button:not(.big, .guard, .owed) { position: relative; flex: 1 1 0; min-width: min-content; }
    .actions button:not(.big, .guard, .owed) > :global(.crack) { position: absolute; top: -4px; right: -3px; }
    .actions button { min-height: calc(2.75rem / var(--fs-scale)); padding: 0.4rem 0.2rem; font-size: calc(0.86rem / var(--fs-scale)); line-height: 1.15; overflow-wrap: break-word; hyphens: manual; }
    .actions .big { min-height: calc(3.2rem / var(--fs-scale)); font-size: 1.15rem; }
    .actions .guard { min-height: calc(3.2rem / var(--fs-scale)); font-size: 1rem; }
    .actions .drop { justify-content: center; }
    .actions .caret { display: none; }
    .skill { min-height: 44px; }
  }
  .card.helped { outline: 2px solid var(--good, #5c5); outline-offset: -2px; }
</style>
