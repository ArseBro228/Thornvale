<script lang="ts">
  import type { Snippet } from 'svelte';
  import { store } from '../lib/store';
  import { adrift, topWindow } from '../lib/modal';
  import { screen } from '../lib/screen.svelte';
  import FightEnd from './FightEnd.svelte';
  import Info from './Info.svelte';
  import BattleStage, { type Flank } from './BattleStage.svelte';
  import { flankStrikes } from '../lib/packacts';
  import SkillBar, { type Tile } from './SkillBar.svelte';
  import { petArt } from '../lib/art';
  import { beast, heroUrl, sceneOf } from '../lib/stage';
  import { outfit, wornOf } from '../lib/gearslots';
  import { figureOf, loadFigures } from '../lib/figures.svelte';
  import { sky } from '../lib/clime.svelte';
  import { mechChips } from '../lib/classmech';
  import { foeMove, wouldClash } from '../lib/echoes';
  import { hasBoiler, isMachine, isVent, machParts, mixOf, mixReady, partTop, roomTop } from '../lib/boiler';
  import Boiler from './Boiler.svelte';
  import { hasOaths, isSnap, isSworn, isWord, needsWeight, oathNote, oathWould } from '../lib/oath';
  import OathCard from './OathCard.svelte';
  import OathCrack from './OathCrack.svelte';
  import ClassLine from './ClassLine.svelte';
  import PhoneSheet from './PhoneSheet.svelte';
  import KitWords from './KitWords.svelte';
  import { classLine } from '../lib/classline';
  import { bodyDown, bodyHp, candles, ghostNote, hasGhost, isCross, isTear, outside, stepRefuse } from '../lib/ghosts';
  import { hasSouls, isProvoke, isSide, isAlone, soulLocked, soulNote, soulOf, soulOther, soulRefuse } from '../lib/soul';
  import SoulCard from './SoulCard.svelte';
  import { callRefuse, finds, hasTide, isShoal, isSpring, moon, moonTop, tideNote } from '../lib/tides';
  import GhostCard from './GhostCard.svelte';
  import TideCard from './TideCard.svelte';
  import { hasDesk, isRefrain, isStrike, kitRefuse, rewriteRefuse, rewrites, verseNote } from '../lib/verses';
  import VerseCard from './VerseCard.svelte';
  import SoulMark from './SoulMark.svelte';
  import { bannerDmg, bannerGuard, bannerTurns, commandNote, focusNow, hasCommand, planFits } from '../lib/command';
  import { hasHours, hourNote } from '../lib/hours';
  import CommandCard from './CommandCard.svelte';
  import HourCard from './HourCard.svelte';
  import { hasHand, omenNote, type Guess } from '../lib/omens';
  import OmenCard from './OmenCard.svelte';
  import PlanTick from './PlanTick.svelte';
  import SkillFacts from './SkillFacts.svelte';
  import VariantTag from './VariantTag.svelte';
  import { times } from '../lib/variants.svelte';
  import { __t, i18n, trData, plural } from '../lib/i18n/index.svelte';
  import SkillIcon from './SkillIcon.svelte';
  import BrewIcon from './BrewIcon.svelte';
  import GiantCard from './GiantCard.svelte';
  import { equippedSkills, fightAction, game, heroHp, kitSkills, serverNow } from '../lib/game.svelte';
  import { CONSUMABLE_CATS, DMG_INFO, ammoCount, consumableText, resistList, turnLimit, PACK, type Battle, type DmgType, type FightAction, type HState, type KitItem, type MState, type Skill } from '../lib/types';
  import type { AmmoKind } from '../lib/ammo';
  import { questsFor } from '../lib/city.svelte';
  import BattleLog from './BattleLog.svelte';
  import Companions from './Companions.svelte';
  import PartyTiles from './PartyTiles.svelte';
  import DualMeter from './DualMeter.svelte';
  import Meter from './Meter.svelte';
  import TurnClock from './TurnClock.svelte';
  import { clock, loadTurnClock, turnPhase } from '../lib/turnclock.svelte';
  import { forOne, helpSuffix, type HelpAim } from '../lib/targeting';
  import ComboTag from './ComboTag.svelte';
  import { closes, isBroken, openStates, plan, poise, stateLook } from '../lib/combos';
  import { STATE_TEXT, planWords } from '../lib/combotext';
  import { comboBook, loadComboBook } from '../lib/combobook.svelte';
  import { answerChip, answerWhen } from '../lib/answers';
  import { nameStep } from '../lib/mates';
  import { harderBlows, moreTurns, partyShare, strikesNow } from '../lib/bigparty';
  import { shortcut } from '../lib/shortcuts';

  let { battle, onaway, tools }: { battle: Battle; /** Escape or Back, with nothing of the fight unfolded */ onaway?: () => void; /** what stands beside the turn on a PC: the call for help, the way to the map */ tools?: Snippet } = $props();

  const me = $derived(game.me!);
  const active = $derived(battle.status === 'active');
  const level = $derived(Number(battle.hero.level ?? me.character.level));
  /** v0.35.6: the skills of an Augur are a deck (with two plain cards while it is thin); what they can use now is their hand. */
  const deck = $derived([...equippedSkills(level), ...kitSkills(level).filter((s) => s.fx && 'plain' in s.fx)]);
  const cards = $derived(battle.status === 'active' && hasHand((battle.h_state as HState | null)?.cm));
  const skills = $derived(cards ? ((battle.h_state as HState | null)?.cm?.hd ?? []).map((id) => deck.find((s) => s.id === id)).filter((s): s is Skill => !!s) : equippedSkills(level));
  const cd = (id: string) => battle.skill_cds?.[id] ?? 0;
  const mana = $derived(battle.mana ?? 0);
  const hasMana = $derived((battle.max_mana ?? 0) > 0);
  const usable = (s: { id: string; mana?: number; fx?: Skill['fx'] }) => cd(s.id) === 0 && (!hasMana || (s.mana ?? 0) <= mana) && !soulLocked((battle.h_state as HState | null)?.cm, s, battle.turn);
  // v0.5.8 range: steps apart, your reach (weapon) and the monster's.
  const ranged = $derived(!battle.group_id && battle.distance !== undefined);
  const dist = $derived(battle.distance ?? 0);
  // v0.9.8: ammunition left in its slot for the kind nocked (used up when the fight ends).
  const arrowsLeft = $derived.by(() => {
    const g = battle.hero.gear as { grip?: string; arrows?: number | null; ammo_kind?: AmmoKind | null } | undefined;
    return g?.grip === 'bow' && typeof g.arrows === 'number' ? g.arrows : null;
  });
  const ammoLeft = (n: number) => ammoCount((battle.hero.gear as { ammo_kind?: AmmoKind | null } | undefined)?.ammo_kind ?? 'arrow', n);
  const myReach = $derived(Math.max(1, Number((battle.hero.gear as { reach?: number } | undefined)?.reach ?? 1)));
  const inReach = $derived(!ranged || dist <= myReach);
  const mReach = $derived(battle.m_reach ?? 1);
  const skillReach = (kind: string) => !ranged || kind === 'support' || (kind === 'magic' ? dist <= (newRange ? 6 : 5) : dist <= myReach);
  // v0.10.6: the skills list stays open between turns (and between fights) until you close it.
  let skillsOpen = $state(store.get('tv-skills-open') === '1');
  $effect(() => { store.set('tv-skills-open', skillsOpen ? '1' : '0'); });
  // v0.7.0: the Items panel (everything you carry, by category).
  let itemsOpen = $state(false);
  /** Phones: the list of skills, the items or the whole class card come up over the fight, so that nothing pushes the buttons away. Every choice in them closes them. */
  let sheet = $state<'skills' | 'items' | 'card' | null>(null);
  $effect(() => { if (sheet && (!screen.phone || !active || (myTurnDone && sheet === 'items'))) sheet = null; });
  const openSkills = () => { if (screen.phone) sheet = 'skills'; else { skillsOpen = !skillsOpen; itemsOpen = false; } };
  const openItems = () => { if (hold) return; if (screen.phone) sheet = 'items'; else { itemsOpen = !itemsOpen; skillsOpen = false; } };
  /** A longer language takes shorter words on the buttons of a phone. */
  const brief = $derived(screen.phone && i18n.lang !== 'en');
  const kit = $derived((battle.hero.kit as unknown as KitItem[] | undefined) ?? null);
  const usedPools = $derived((battle.hero.used as unknown as Record<string, number> | undefined) ?? {});
  const beltUses = $derived(Number(battle.hero.belt_uses ?? 1));
  const poolLeft = (pool: string) => Math.max(0, beltUses - (usedPools[pool] ?? 0));
  const kitCount = $derived((kit ?? []).reduce((a, k) => a + k.qty, 0));
  const buffs = $derived((battle.hero.buffs as unknown as { k: string; name: string; until: number }[] | undefined) ?? []);
  let guarded = $state(false);
  function act(a: FightAction) {
    // The buttons keep the focus while a turn is played (aria-disabled), so the wait is asked for here. Turning on another foe is free.
    if (a.startsWith('target:') ? game.busy : hold) return;
    // Using a skill keeps the list open for the next turn; the items list closes after use.
    itemsOpen = false;
    sheet = null;
    guarded = a === 'guard';
    void fightAction(a);
  }
  // Quests this fight counts toward (only while it is still going).
  const fightMonster = $derived(game.monsters.find((m) => m.id === battle.monster_id));
  const fightQuests = $derived(active && fightMonster ? questsFor(fightMonster) : []);
  // --- Party fight -----------------------------------------------------------
  const pf = $derived(game.party?.fight && battle.group_id && game.party.fight.id === battle.group_id ? game.party.fight : null);
  const party = $derived(!!battle.group_id);
  /** v0.15.1: "Fight another" only where it can work: not for ambushers (they find you) and only where the monster lives. */
  const canAgain = $derived.by(() => {
    const m = game.monsters.find((x) => x.id === battle.monster_id);
    return !!m && !othersFight && m.kind !== 'aggressive' && !battle.ambush && m.zone_id === me.character.location
      && !(battle.status === 'won' && m.kind === 'boss' && m.zone_id.startsWith('dg_'));   // a floor guardian that fell comes back later
  });
  const names = $derived(Object.fromEntries((pf?.heroes ?? []).map((h) => [h.character_id, h.name])));
  const myTurnDone = $derived(party && active && battle.swings_left <= 0);
  const waitingFor = $derived((pf?.heroes ?? []).filter((h) => h.status === 'active' && !h.done).map((h) => h.name));
  const standing = $derived((pf?.heroes ?? []).filter((h) => h.status === 'active').length);
  const share = $derived(partyShare(pf?.heroes.length ?? 1));
  /** v0.40.8: I fell or left, and the others are still at it. */
  const othersFight = $derived(!active && pf?.status === 'active');
  /** The foe, its health and the log as the party sees them: also for a hero who fell and looks on. */
  const follow = $derived(!!pf && battle.status !== 'won');
  const isLeader = $derived(!!game.party?.party && game.party.party.leader_id === me.character.id);
  let now = $state(serverNow());
  $effect(() => {
    if (!active) return;
    const t = setInterval(() => (now = serverNow()), 250);
    return () => clearInterval(t);
  });
  // --- v0.22.24: the turn clock -------------------------------------------------
  $effect(() => { void loadTurnClock(); });
  /** When this turn began (server time, ms). */
  const turnStart = $derived(pf ? new Date(pf.turn_ends_at).getTime() - clock.max * 1000 : battle.turn_at ? new Date(battle.turn_at).getTime() : null);
  const tph = $derived(turnStart !== null ? turnPhase(turnStart, now) : null);
  /** The turn has just begun: the first action waits for the shortest turn. */
  const settling = $derived(active && !!tph && !tph.ready && battle.swings_left === battle.swings_total);
  /** v0.40.3, everywhere since v0.40.8: your own bar stands on the buttons, which are always in sight; it used to slide behind them. */
  const docked = $derived(active);
  /** Buttons that act wait for this. */
  const hold = $derived(game.busy || myTurnDone || settling);
  // A solo turn left past its time: ask the server to play it on instinct (it checks the clock itself).
  let tickAt = 0;
  $effect(() => {
    if (!active || party || turnStart === null || game.busy) return;
    if (now < turnStart + clock.max * 1000 + 600 || Date.now() - tickAt < 2500) return;
    tickAt = Date.now();
    void fightAction('tick');
  });
  // A win that drew an ambusher at once: say how the last fight went before this one.
  /** v0.22.29: every monster killed in the fight, when more than one fell. */
  const slainList = $derived.by(() => {
    const sl = battle.m_state?.slain ?? {};
    const list = Object.entries(sl).map(([id, n]) => ({ name: game.monsters.find((m) => m.id === id)?.name ?? id, n: Number(n) }));
    return list.reduce((a, x) => a + x.n, 0) > 1 ? list : [];
  });
  const justWon = $derived(active && battle.ambush && game.lastBattle && game.lastBattle.id !== battle.id && game.lastBattle.status === 'won'
    && serverNow() - new Date(battle.started_at).getTime() < 120_000 ? game.lastBattle : null);
  const monHp = $derived(pf && follow ? pf.monster_hp : battle.monster_hp);
  const monMax = $derived(pf && follow ? pf.monster_max_hp : battle.monster_max_hp);
  const lines = $derived(pf && follow ? pf.log : battle.log);
  // v0.8.7: after the fight your bar shows the same live HP as the top bar (wounds keep closing).
  let tick = $state(serverNow());
  $effect(() => {
    if (active) return;
    const t = setInterval(() => (tick = serverNow()), 1000);
    return () => clearInterval(t);
  });
  const youHp = $derived(!active && !othersFight ? heroHp(tick) : { hp: battle.hero_hp, max: battle.hero_max_hp });

  // --- Damage types ------------------------------------------------------------
  const mType = $derived((battle.m_dmg_type ?? 'physical') as DmgType);
  const mRes = $derived(resistList(battle.m_res));
  const used = $derived(battle.swings_total - battle.swings_left);
  const turnNow = $derived(pf && follow ? pf.turn : battle.turn);
  // --- v0.13.5: traits, special attacks and the second bar ----------------------
  const ms = $derived(((pf && follow ? pf.m_state : battle.m_state) ?? {}) as MState);
  // v0.35.0: an Echo that met the move of this turn took it away, and a sealed foe makes none.
  const met = $derived(active && ms.cl === battle.turn);
  const sealed = $derived(active ? Math.max(0, (ms.seal ?? 0) - turnNow + 1) : 0);
  const heavyNext = $derived(!!battle.monster_heavy && battle.turn % battle.monster_heavy === 0 && !met && !sealed);
  // v0.22.20: the size and rarity belong to the monster you attacked, not to a pack helper that stepped up.
  const foeVariant = $derived(!party && !ms.main ? (battle.variant ?? null) : null);
  const hs = $derived((battle.h_state ?? {}) as HState);
  // v0.17.1: your subclass mechanic (Grit, Chi, Aim...), forms, songs and souls.
  const boiler = $derived(active && hasBoiler(hs.cm));   // v0.35.1: an Artificer has a dial instead of a chip
  const oath = $derived(active && hasOaths(hs.cm));     // v0.35.2: an Oathsworn has the sheet with the oath
  const souls = $derived(active && hasSouls(hs.cm));    // v0.35.3: a Twinsoul has the card with the two of them
  const cmd = $derived(active && hasCommand(hs.cm));    // v0.35.4: a Marshal has the card with the orders
  const hours = $derived(active && hasHours(hs.cm));    // v0.35.5: an Hourkeeper has the card with the glass and the strip of time
  const ghost = $derived(active && hasGhost(hs.cm));    // v0.35.7: a Deathless has the card with the candles and the body
  const out = $derived(ghost && outside(hs.cm));
  const desk = $derived(active && hasDesk(hs.cm));      // v0.35.9: an Unwritten has the card with the sentence
  const tide = $derived(active && hasTide(hs.cm));      // v0.35.8: a Tidecaller has the card with the shore
  const mech = $derived(boiler || oath || souls || cmd || hours || cards || ghost || tide || desk ? [] : mechChips(hs.cm, (battle.hero as { role?: string | null }).role ?? game.me?.character.role ?? null, battle.turn));
  // v0.13.9 range rework: what the weapon in hand does at range (absent on an older server).
  const rg = $derived((battle.hero.gear ?? {}) as { far?: number; near?: number; brace?: number; parting?: number });
  const newRange = $derived(rg.parting !== undefined);
  const band = $derived(!ranged || !newRange ? null
    : (rg.far ?? 0) > 0 && dist >= 4 ? { good: true, text: `Long shot +${Math.round((rg.far ?? 0) * 100)}%` }
    : (rg.near ?? 0) > 0 && dist <= 1 ? { good: false, text: `Point blank −${Math.round((rg.near ?? 0) * 100)}%` }
    : (rg.near ?? 0) < 0 && dist <= 1 ? { good: true, text: `Point blank +${Math.round(-(rg.near ?? 0) * 100)}%` } : null);
  // v0.34.6: the answer you have ready for the enemy's turn.
  const ans = $derived(hs.an ? game.answers.find((a) => a.id === hs.an!.id) ?? null : null);
  const ansChip = $derived(ans ? answerChip(ans, hs.an!, battle.turn) : null);
  const fbLeft = $derived(Math.max(0, (hs.fb ?? 0) - battle.turn));
  const advanceBy = $derived(Math.min(Math.max(0, dist - myReach), (battle.h_move ?? 1) + (newRange && !hs.charged ? 1 : 0)));
  const traits = $derived((ms.traits ?? []).map((id) => game.monsterTraits[id]).filter(Boolean));
  const moves = $derived((ms.moves ?? []).map((id) => game.monsterMoves[id]).filter(Boolean));
  const phases = $derived(ms.phases ?? 1);
  // v0.15.4: the monster leaves when the last turn is over; say so from the first turn.
  const pack = $derived(active ? (ms.pack ?? []) : []);
  const coming = $derived(pack.filter((p) => !p.in).sort((a, b) => (a.arrive ?? 99) - (b.arrive ?? 99)));
  const packLed = $derived((ms.traits ?? []).includes('pack_leader'));
  const turnMax = $derived(turnLimit(phases, ms.pack_n ?? 0, !pf && (ms.traits ?? []).includes('hoarder')) + moreTurns(pf?.heroes.length ?? 1));
  const turnsLeft = $derived(Math.max(0, turnMax - turnNow));
  const phase = $derived(ms.phase ?? 1);
  const every = $derived(ms.every ?? 0);
  const nextMove = $derived(active && ms.next && !ms.rising ? game.monsterMoves[ms.next] : undefined);
  // Which attack in the rotation comes next, and in how many turns (0 = this turn).
  const toNext = $derived(every > 0 && moves.length ? (every - (turnNow % every)) % every : -1);
  const nextIdx = $derived(every > 0 && moves.length ? (Math.ceil(Math.max(1, turnNow) / every) - 1) % moves.length : -1);
  const WARN: Record<string, string> = {
    heavy: 'A crushing blow is coming this turn. Defend to halve it.',
    counter: 'Counter stance: every blow you land from within its reach this turn is answered at 150%. Defend, wait or use your belt.',
    daze: 'A stunning blow is coming this turn. Defend, or lose your next attack.',
    silence: 'A sealing shriek is coming this turn. Defend to keep your skills.',
    mana_burn: 'It reaches for your mana this turn. Defend to hold on to it.',
    pierce: 'A piercing blow is coming this turn: armor and blocks will not stop it. Defend to halve it.',
    guard: 'It raises its guard: your hits do 40% this turn and it will not attack. Use buffs, heals, shields or lingering damage.',
    windup: 'It winds up a devastating blow and will not attack this turn. Next turn it unleashes it: stun it then, or Defend.',
    unleash: 'It unleashes its wound-up blow this turn (250%). Defend to halve it, or stun it to waste it.',
    rally: 'It rallies: deal 15% of its health this turn, or it heals 15% of its bar.',
  };
  // --- v0.34.5: skill combos ------------------------------------------------------------
  /** Combo states open on the foe in front, the one that is cashed in first in front. */
  const open = $derived(active ? openStates(ms.cs, turnNow) : []);
  const pois = $derived(poise(ms.po, ms.cur?.kind ?? battle.kind, pf ? pf.heroes.filter((h) => h.status === 'active').length : 1));
  const broken = $derived(active && isBroken(ms.po, turnNow));
  const reeling = $derived(active && ms.po?.k === turnNow);
  const venom = $derived(((pf && active ? pf.dot_turns : battle.dot_turns) ?? 0) > 0 && (pf && active ? pf.dot_type : battle.dot_type) === 'poison');
  $effect(() => { if (open.length) void loadComboBook(me.character.id); });
  /** What a skill would win now, or null. */
  function combo(sk: (typeof skills)[number]) {
    const st = active ? closes(ms.cs, sk, turnNow) : null;
    if (!st) return null;
    const by = ms.cs?.[st]?.by;
    const chained = ms.ch && ms.ch.t + 4 >= turnNow ? ms.ch.n + 1 : 1;
    const duet = !!pf && !!by && by !== me.character.id && !!names[by];
    const p = plan(st, sk.dmg_type, { hp: monHp / Math.max(1, monMax), alone: !(ms.pack ?? []).some((x) => x.in), venom, chain: chained, duet, mastery: comboBook.book?.mastery ?? 0 });
    if (sk.fx && 'reads' in sk.fx) delete p.leave;   // v0.35.9: it says itself what it leaves
    return { st, duet, with: duet ? names[by!] : null, p };
  }
  /** v0.35.0: the special move it is about to make, and the Echoes that would meet it. */
  const foeNext = $derived(active ? foeMove(battle, ms) : null);
  const clash = (sk: (typeof skills)[number]) => active && wouldClash(sk, foeNext, !!(pf ? pf.stunned : battle.stunned), hs.cm);
  /** What Borrowed Face would do now. */
  const copies = (sk: (typeof skills)[number]) => (sk.fx && 'borrow' in sk.fx ? (game.monsterMoves[foeNext ?? ms.lm ?? '']?.name ?? null) : null);
  // What the monster does this turn: a move, or a plain attack (v0.22.6 intents).
  const intent = $derived(!active || ms.rising ? '' : ms.gi && ms.gi.bt === turnNow ? __t('The great blow') : ms.gi && ms.gi.sw === turnNow ? __t('The sweep') : ms.gi && ms.gi.sn === turnNow ? __t('The long breath') : ms.gi && ms.gi.st === turnNow ? __t('The hungry eye') : ms.gi && ms.gi.cn === turnNow ? __t('The chain') : ms.gi && ms.gi.lg === turnNow ? __t('The breaking ground') : met ? 'Nothing: your Echo met its move' : reeling ? 'Broken' : battle.stunned ? 'Stunned' : nextMove ? nextMove.name : heavyNext ? 'Crushing blow' : 'Attack');
  const warning = $derived(nextMove?.warned ? (WARN[nextMove.id] ?? `${nextMove.name} is coming this turn.`) : heavyNext ? WARN.heavy : '');
  const dazed = $derived(active && (hs.daze ?? 0) > 0);
  const silenced = $derived(active && (hs.silence ?? 0) > 0);
  const hasKit = $derived(traits.length > 0 || moves.length > 0 || phases > 1);
  // --- v0.39.4: the scene (BattleStage) and the row of skills (SkillBar) --------------------------
  const zone = $derived(game.zones.find((x) => x.id === me.character.location));
  const scene = $derived(sceneOf(zone, game.regions.find((x) => x.id === zone?.region), game.dungeons.find((d) => d.id === zone?.dungeon)?.kind));
  const myFigure = $derived(heroUrl({ race: me.character.race, look: me.character.portrait }, outfit(wornOf(me.inventory))));
  const mates = $derived((pf?.heroes ?? []).filter((h) => h.character_id !== me.character.id));
  $effect(() => { if (active) void loadFigures(mates.slice(0, 3).map((h) => h.name)); });
  /** v0.40.8: whoever is not in front stands behind them, in the figures that are here already: nobody asks for sixteen more. */
  const behind = $derived.by(() => {
    const seen = [myFigure, ...mates.slice(0, 3).map((h) => figureOf(h.name))].filter((u): u is string => !!u);
    return mates.slice(3).map((h, i) => ({ key: h.character_id, name: h.name, url: figureOf(h.name) ?? seen[(i * 3 + 1) % seen.length] ?? null, out: gone(h) }));
  });
  const gone = (h: { status: string }) => h.status === 'lost' || h.status === 'fled';   // after a win nobody is 'active' any more
  const friends = $derived(mates.slice(0, 3).map((h) => ({ key: h.character_id, name: h.name, url: figureOf(h.name), out: gone(h) })));
  const foeBeast = $derived(beast(battle.monster_name, foeVariant?.size, (ms.cur?.kind ?? battle.kind) === 'boss' || !!ms.gi));
  /** v0.41.4: who of them struck in the round that has just ended: they leap at you in the picture. */
  const struck = $derived(flankStrikes(lines, pack.map((p) => p.name), turnNow - 1));
  const flank = $derived<Flank[]>(pack.flatMap((p, i) => (p.in ? [{ key: `${i}`, struck: struck[i], name: p.name, url: null, beast: beast(p.name), hp: p.hp, max: p.mx ?? p.hp, hint: __t('{0}: turn on it', [p.name]), onpick: hold ? undefined : () => act(`target:${i}`) }] : [])));
  const foeStunned = $derived(!!(pf && active ? pf.stunned : battle.stunned) || reeling);
  /** The banner asks for Defend: it is the gold button then. */
  const brace = $derived(!foeStunned && !out && (ms.gi?.bt === turnNow || ms.gi?.sw === turnNow || (nextMove?.warned ? ['heavy', 'counter', 'daze', 'silence', 'mana_burn', 'pierce', 'unleash'].includes(nextMove.id) : heavyNext)));
  /** What the attack button is called out of reach. */
  const stepWord = $derived(newRange && !hs.charged ? __t('Charge') : __t('Advance'));
  const caption = $derived(!active || !ranged ? '' : [dist === 0 ? __t('Face to face') : __t('{0} apart', [plural(dist, 'step', 'steps')]),
    inReach ? __t('you can strike') : __t('{0} closes {1}', [stepWord, newRange ? advanceBy : battle.h_move ?? 1]), dist > mReach ? __t('it cannot reach you') : __t('it can hit you')].join(' · '));
  const bar = $derived<Tile[]>(skills.map((sk) => {
    const wait = cd(sk.id), cb = combo(sk), hit = clash(sk);
    const why = cards ? cardWhy(sk) : silenced ? __t('skills are sealed') : dazed ? (hs.grip ? __t('the giant holds you') : __t('you are dazed')) : wait > 0 ? __t('ready in {0}', [wait]) : hasMana && (sk.mana ?? 0) > mana ? __t('not enough mana') : !skillReach(sk.kind) ? __t('out of reach')
      : souls && soulLocked(hs.cm, sk, battle.turn) ? __t('it takes the other soul') : '';
    return { skill: sk, wait, why, to: helpAim && forOne(sk) ? helpName(sk) ?? undefined : undefined, glow: hit ? '#d66aa8' : cb ? stateLook(cb.st).color : undefined, sign: breaks(`skill:${sk.id}`, sk) ? '✗' : hit ? '💥' : cb ? '🔗' : undefined };
  }));
  // --- v0.25.7: whom your heals, shields, mana and blessings for one go to ---------------
  /** Party members still standing, and your companions and summons (healing only). */
  const allies = $derived.by((): HelpAim[] => {
    const out: HelpAim[] = [];
    for (const h of pf?.heroes ?? []) if (h.character_id !== me.character.id && h.status === 'active') out.push({ k: 'a', id: h.character_id, name: h.name });
    (battle.pets ?? []).forEach((p, i) => { if (p.max_hp && (p.hp ?? 0) > 0) out.push({ k: 'p', i, name: p.name }); });
    return out;
  });
  const hasForOne = $derived(skills.some((x) => forOne(x)));
  const healsOne = $derived(skills.some((x) => forOne(x) && (x.heal_pct ?? 0) > 0));
  let helpAim = $state<HelpAim | null>(null);
  const sameAim = (a: HelpAim | null, b: HelpAim | null) => !!a && !!b && a.k === b.k && (a.k === 'a' ? a.id === (b as { id: string }).id : a.i === (b as { i: number }).i);
  // An ally who fell or left is no longer aimed at.
  $effect(() => { if (helpAim && !allies.some((x) => sameAim(x, helpAim))) helpAim = null; });
  const helpName = (sk: { heal_pct?: number }) => (helpAim && (helpAim.k === 'a' || (sk.heal_pct ?? 0) > 0) ? helpAim.name : null);
  const pct = (n: number | undefined) => Math.round(Number(n ?? 0) * 100);

  // --- v0.35.2: the Oathsworn ------------------------------------------------------------
  /** Would this deed break the oath you are under? An attack out of reach is a step forward, which breaks nothing. */
  const breaks = (a: string, sk: Skill | null = null, heals = false) => oath && !!oathWould(hs.cm, a === 'attack' && !inReach ? 'advance' : a, sk, heals);
  /** What a skill does with the Weight. */
  function weighs(s: Skill): string {
    const x = oath ? oathNote(hs.cm, s.fx) : null;
    if (!x) return '';
    if (x.k === 'breaks') return __t('⚖ breaks your oath on purpose: +{0}% of attack', [x.n]);
    if (x.k === 'heavy') return __t('⚖ your Weight adds {0}% of attack', [x.n]);
    return isSworn(hs.cm) ? __t('⚖ +{0} Weight', [x.n]) : __t('⚖ swears your next oath with {0} Weight on it', [x.n]);
  }

  // --- v0.35.3: the Twinsoul -------------------------------------------------------------
  /** What the other soul has to do with this skill. */
  function soulSays(s: Skill): string {
    if (!souls) return '';
    const x = soulNote(hs.cm, s.fx), out: string[] = [];
    if (soulOther(hs.cm, s)) out.push(soulOf(s) === 'n' ? __t('⇄ the Night comes out for it') : __t('⇄ the Day comes out for it'));
    if (x?.k === 'chorus') out.push(hs.cm?.k === 'riven' ? __t('+{0}% of attack from the Grudge', [x.n]) : __t('+{0}% of attack from the Rest', [x.n]));
    if (x?.k === 'twin') out.push(__t('the other one adds {0}% of attack', [x.n]));
    if (x?.k === 'change') out.push(__t('⇄ you change places after it'));
    return out.join(' · ');
  }

  // --- v0.35.4: the Marshal --------------------------------------------------------------
  /** The banner in the ground, and the hands that Focus! has turned to this foe: everybody in the fight sees them. */
  const ba = $derived(active ? (ms.ba ?? null) : null);
  const baMine = $derived(!!ba && ba.by === me.character.id);
  const stood = $derived(bannerTurns(ba, turnNow));
  const hands = $derived(active ? focusNow(ms.fo, turnNow) : null);
  const petName = $derived.by(() => {
    const p = (battle.pets ?? []).filter((x) => Number((x as { power?: number }).power ?? (x as { atk?: number }).atk ?? 0) > 0 && (x.hp ?? 1) > 0);
    return p.length > 1 ? __t('Everybody with you') : (p[0]?.name ?? null);
  });
  /** Does this action keep to the plan? null when it does not count. */
  const fits = (a: string, sk: Skill | null = null) => (cmd ? planFits(hs.cm, a, inReach, sk, battle.turn) : null);
  function commandSays(s: Skill): string {
    const x = cmd ? commandNote(hs.cm, s.fx, baMine || ba ? stood : 0) : null;
    return !x ? '' : x.k === 'held' ? __t('+{0}% of attack from the Command you hold', [x.n]) : __t('+{0}% of attack from the banner', [x.n]);
  }

  // --- v0.35.6: the Augur ----------------------------------------------------------------
  /** Why a card cannot be played now. */
  function cardWhy(s: Skill): string {
    if (dazed) return hs.grip ? __t('the giant holds you') : __t('you are dazed');
    if (silenced) return __t('skills are sealed');
    return hasMana && (s.mana ?? 0) > mana ? __t('not enough mana') : !skillReach(s.kind) ? __t('out of reach') : '';
  }
  /** What the foe means to do in this turn, as everybody can see it (foe_does() on the server). */
  const meant = $derived<Guess>(ms.rising || reeling || ms.fresh === battle.turn || (battle.stunned && battle.turn >= (ms.stun_ok ?? 0)) || (!pf && !ms.hold && dist > (battle.m_reach ?? 1)) ? 'n' : foeNext ? 's' : 'a');
  function omenSays(s: Skill): string {
    const x = cards ? omenNote(hs.cm, s.fx) : null;
    return !x ? '' : x.k === 'pour' ? __t('+{0}% of attack, and all the Certainty is gone', [x.n]) : x.k === 'held' ? __t('+{0}% of attack from your Certainty', [x.n]) : __t('+{0}% of attack from the omens that wait', [x.n]);
  }

  // --- v0.35.1: the Artificer ------------------------------------------------------------
  /** v0.35.5: what Sand, owed turns or the last turn of an Hourkeeper add to a skill right now. */
  function hourSays(s: Skill): string {
    const x = hours ? hourNote(hs.cm, s.fx) : null;
    return !x ? '' : x.k === 'again' ? __t('and {0} damage again', [x.n.toLocaleString()]) : x.k === 'owe' ? __t('+{0}% of attack from the turns you owe', [x.n]) : x.k === 'pour' ? __t('+{0}% of attack, and all the Sand is gone', [x.n]) : __t('+{0}% of attack from the Sand you hold', [x.n]);
  }

  /** v0.35.7: what the body, the candles and the Coins of a Deathless add to a skill right now. */
  function ghostSays(s: Skill): string {
    const x = ghost ? ghostNote(hs.cm, s.fx, youHp.hp, youHp.max) : null;
    return x ? __t('+{0}% of attack', [x.n]) + (x.k === 'snuff' ? ', ' + __t('and a candle goes out') : '') : '';
  }

  /** v0.35.8: does the skill fit the tide, and what does the water add to it? */
  function tideSays(s: Skill): string {
    const x = tide ? tideNote(hs.cm, s) : null;
    return !x ? '' : [x.fit ? (x.dmg > 0 ? __t('fits the tide: +{0}% damage', [x.dmg]) : __t('fits the tide')) : '', x.n > 0 ? __t('+{0}% of attack', [x.n]) + (x.all ? ', ' + __t('and all the Swell is gone') : '') : ''].filter(Boolean).join(' · ');
  }

  /** v0.35.9: how much harder a skill of an Unwritten hits now: the Words before it, and a rhyme. */
  function verseSays(s: Skill): string {
    const x = desk ? verseNote(hs.cm, s, !!closes(ms.cs, s, turnNow)) : null;
    return !x ? '' : [x.rhyme ? __t('it rhymes') : '', __t('+{0}% damage', [x.all]), x.great && x.words ? __t('and the sentence is gone') : ''].filter(Boolean).join(', ');
  }
  const pageReady = (s: Skill) => usable(s) && skillReach(s.kind);

  const kitList = $derived(boiler || oath || souls || cmd || hours || cards || ghost || tide || desk ? kitSkills(level) : []);
  function kitWhy(s: Skill): string {
    const heavy = needsWeight(hs.cm, s);
    if (isWord(s)) return cd(s.id) > 0 ? __t('ready in {0}', [cd(s.id)]) : heavy ? __t('needs {0} Weight', [heavy]) : '';   // it takes no turn, a daze does not stop it
    if (isSide(s) || isProvoke(s)) return cd(s.id) > 0 ? __t('ready in {0}', [cd(s.id)]) : isAlone(hs.cm) ? __t('it takes both of you') : '';
    if (isRefrain(s) || isStrike(s)) {
      const no = kitRefuse(hs.cm, s), last = isRefrain(s) ? skills.find((x) => x.id === hs.cm?.us) : null;
      return cd(s.id) > 0 ? __t('ready in {0}', [cd(s.id)]) : no === 'none' ? __t('first use a skill you wrote') : no === 'few' ? __t('needs 3 Corrections') : last && !skillReach(last.kind) ? __t('out of reach') : '';
    }
    if (isShoal(s) || isSpring(s)) return cd(s.id) > 0 ? __t('ready in {0}', [cd(s.id)]) : isSpring(s) && (hs.cm?.st || moon(hs.cm) < moonTop(hs.cm)) ? __t('the Moon is not full') : '';
    if (isTear(s) || isCross(s)) return cd(s.id) > 0 ? __t('ready in {0}', [cd(s.id)]) : isCross(s) && candles(hs.cm) < 2 ? __t('needs two burning candles') : !out && candles(hs.cm) < 1 ? __t('no candle burns') : '';
    if (dazed) return hs.grip ? __t('the giant holds you') : __t('you are dazed');
    if (silenced) return __t('skills are sealed');
    if (!skillReach(s.kind)) return __t('out of reach');
    const w = cd(s.id);
    if (w > 0) return __t('ready in {0}', [w]);
    if (heavy) return __t('needs {0} Weight', [heavy]);
    if (isVent(s)) return (hs.cm?.n ?? 0) < 3 ? __t('needs 3 Pressure') : '';
    return mixOf(s) && !mixReady(hs.cm, mixOf(s)!) ? __t('not enough in the vials') : '';
  }
  /** What a machine skill does to the machine that stands already. */
  function machNote(s: Skill): string {
    const p = battle.pets ?? [], n = machParts(p, s.id), top = partTop(hs.cm);
    if (isMachine(s)) return n >= top ? __t('⚙ all {0} parts are on: this repairs it', [top]) : n ? __t('⚙ adds part {0} of {1} and repairs it', [n + 1, top])
      : p.filter((x) => x.part).length >= roomTop(hs.cm) ? __t('⚙ no room: your oldest machine is taken apart') : '';
    if (s.fx?.scrap) { const m = p.filter((x) => x.part && (x.hp ?? 1) > 0); return m.length ? '' : __t('⚙ no machine stands: only the blow itself'); }
    return '';
  }

  // v0.40.3: the keyboard keeps its place: when the button you pressed is gone (a card played, a turn begun), Attack has it.
  let root = $state<HTMLElement>();
  const lost = () => adrift() && !!topWindow()?.contains(root ?? null);
  $effect(() => { void battle.turn; void hold; void skillsOpen; void itemsOpen; if (active && lost()) root?.querySelector<HTMLElement>('.actions .big')?.focus({ preventScroll: true }); });
  // The end: said once, and a moment later (nobody means the next fight with the last blow) the keyboard stands on what comes next.
  let said = $state('');
  $effect(() => {
    if (active) return;
    const a = setTimeout(() => { said = root?.querySelector<HTMLElement>('.fend')?.dataset.say ?? ''; }, 60);
    const b = setTimeout(() => { if (lost() || document.activeElement?.contains(root ?? null)) root?.querySelector<HTMLElement>('.again button:not(:disabled)')?.focus({ preventScroll: true }); }, 700);
    return () => { clearTimeout(a); clearTimeout(b); };
  });

  // --- Phones: the class card is one line in the dock -------------------------------------------
  const announced = $derived(nextMove?.warned ? nextMove.name : heavyNext ? __t('Crushing blow') : null);
  const near = $derived((pf?.heroes ?? []).filter((h) => h.character_id !== me.character.id && h.status === 'active').map((h) => ({ id: h.character_id, name: h.name })));
  const line = $derived(screen.phone && active && hs.cm ? classLine({
    cm: hs.cm, turn: desk ? turnNow : battle.turn, level, mana, hp: youHp.hp, max: youHp.max, healPow: me.stats.heal_pow ?? 0, kit: kitList, why: kitWhy, cd, known: me.character.mixes ?? [], oaths: game.oaths,
    mine: skills, ready: pageReady, cs: ms.cs, banner: ba, bannerMine: baMine, pets: petName, allies: near.length, omen: announced,
  }) : null);

  function onKey(e: KeyboardEvent) {
    // A key pressed in a window over the fight belongs to that window, also when it has just closed on it.
    const over = (e.target as Element | null)?.closest?.('[role="dialog"]');
    if ((over && !over.contains(root ?? null)) || !topWindow()?.contains(root ?? null)) return;
    if (e.key === 'Escape') {
      if (e.defaultPrevented) return;
      if (active && (skillsOpen || itemsOpen)) { skillsOpen = false; itemsOpen = false; } else onaway?.();
      return;
    }
    if (!active || game.busy || myTurnDone || settling || !shortcut(e)) return;
    const k = e.key.toLowerCase();
    if (/^[0-9]$/.test(k)) {
      const sk = skills[k === '0' ? 9 : Number(k) - 1];
      if (sk && (cards ? !cardWhy(sk) : usable(sk) && !silenced && !dazed)) { e.preventDefault(); act(`skill:${sk.id}${helpSuffix(sk, helpAim)}`); }
      return;
    }
    if (k === 'c' && souls) { if (!soulRefuse(hs.cm, battle.turn)) { e.preventDefault(); act('swap'); } return; }
    if (k === 'c' && ghost) { if (!stepRefuse(hs.cm, battle.turn)) { e.preventDefault(); act('swap'); } return; }
    if (k === 'c' && desk) { const to = rewrites(ms.cs, turnNow, skills, pageReady)[0]?.st; if (to && !rewriteRefuse(hs.cm, ms.cs, to, turnNow)) { e.preventDefault(); act(`rewrite:${to}`); } return; }
    if (k === 'c' && tide) { if (!callRefuse(hs.cm, battle.turn)) { e.preventDefault(); act('swap'); } return; }
    if (tide && 'xfgb'.includes(k)) { const id = finds(hs.cm)['xfgb'.indexOf(k)]; if (id) { e.preventDefault(); act(`take:${id}`); } return; }
    if (k === 'v' && (boiler || oath || souls || ghost || tide || desk)) { const s = kitList.find((x) => isRefrain(x) || isStrike(x) || isShoal(x) || isSpring(x) || isTear(x) || isCross(x) || isVent(x) || isWord(x) || isSnap(x) || isSide(x) || isProvoke(x)); if (s && !kitWhy(s)) { e.preventDefault(); act(`skill:${s.id}`); } return; }
    if (k === 's' && !cards) { e.preventDefault(); openSkills(); return; }
    if (k === 'i' && kit) { e.preventDefault(); openItems(); return; }
    const map: Record<string, FightAction> = { a: 'attack', r: 'retreat', d: 'guard', b: 'bandage', m: 'potion', w: 'skip' };
    const a = map[k];
    if (!a || (a === 'attack' && dazed) || (a === 'bandage' && battle.bandages < 1) || (a === 'potion' && (battle.potions ?? 0) < 1) || (out && ['guard', 'bandage', 'potion'].includes(a))) return;
    e.preventDefault();
    act(a);
  }
</script>

<svelte:window onkeydown={onKey} />

{#snippet ownBar()}
  {#key hs.cm?.a}<DualMeter hp={ghost ? bodyHp(hs.cm, youHp.hp) : youHp.hp} maxHp={youHp.max} {mana} maxMana={battle.max_mana ?? 0} size="lg" label={me.character.name} shield={battle.shield ?? 0} hits={false} />{/key}
{/snippet}

{#snippet cardNotes(sk: Skill)}
  {@const cb = combo(sk)}
  {@const to = forOne(sk) ? helpName(sk) : null}
  {#if to}<span class="good small">→ {to}</span>{/if}
  {#if omenSays(sk)}<span class="small cbl" style="--c:#4fc3c9">◉ {omenSays(sk)}</span>{/if}
  {#if cb}<span class="small cbl" style="--c:{stateLook(cb.st).color}">🔗 {STATE_TEXT[cb.st].name}: {planWords(cb.p)}{#if cb.with}{' '}<span class="muted">· a duet with {cb.with}</span>{/if}</span>
  {:else}<ComboTag skill={sk} />{/if}
{/snippet}

{#snippet classCard()}
  {#if boiler && hs.cm}<Boiler cm={hs.cm} kit={kitList} known={me.character.mixes ?? []} why={kitWhy} busy={hold} live={!myTurnDone} ondo={(s) => act(`skill:${s.id}${helpSuffix(s, helpAim)}`)} />{/if}
  {#if oath && hs.cm}<OathCard cm={hs.cm} oaths={game.oaths} kit={kitList} why={kitWhy} busy={hold} live={!myTurnDone} ondo={(s) => act(`skill:${s.id}`)} onswear={(id) => act(`swear:${id}`)} />{/if}
  {#if souls && hs.cm}<SoulCard cm={hs.cm} hp={youHp.hp} max={youHp.max} turn={battle.turn} kit={kitList} why={kitWhy} busy={hold} live={!myTurnDone} ondo={(s) => act(`skill:${s.id}`)} onswap={() => act('swap')} />{/if}
  {#if ghost && hs.cm}<GhostCard cm={hs.cm} hp={youHp.hp} max={youHp.max} turn={battle.turn} kit={kitList} why={kitWhy} busy={hold} live={!myTurnDone} ondo={(s) => act(`skill:${s.id}`)} onswap={() => act('swap')} />{/if}
  {#if desk && hs.cm}<VerseCard cm={hs.cm} turn={turnNow} cs={ms.cs} mine={skills} kit={kitList} why={kitWhy} ready={pageReady} busy={hold} live={!myTurnDone} seed={battle.id} ondo={(s) => act(`skill:${s.id}`)} onrewrite={(st) => act(`rewrite:${st}`)} />{/if}
  {#if tide && hs.cm}<TideCard cm={hs.cm} turn={battle.turn} kit={kitList} why={kitWhy} busy={hold} live={!myTurnDone} ondo={(s) => act(`skill:${s.id}`)} oncall={() => act('swap')} ontake={(id) => act(`take:${id}`)} />{/if}
  {#if cmd && hs.cm}<CommandCard cm={hs.cm} turn={battle.turn} {level} banner={ba} mine={baMine} pets={petName} allies={near} focus={ms.fo ?? null} omen={announced} kit={kitList} {cd} busy={hold} live={!myTurnDone} onact={(a) => act(a)} />{/if}
  {#if hours && hs.cm}<HourCard cm={hs.cm} turn={battle.turn} {level} hp={youHp.hp} max={youHp.max} healPow={me.stats.heal_pow ?? 0} omen={announced} kit={kitList} {cd} busy={hold} live={!myTurnDone} onact={(a) => act(a)} />{/if}
  {#if cards && hs.cm}<OmenCard cm={hs.cm} turn={battle.turn} {level} {mana} foe={battle.monster_name} {meant} hand={skills} all={deck} kit={kitList} {cd} why={cardWhy} notes={cardNotes} busy={hold} live={!myTurnDone} onplay={(s) => act(`skill:${s.id}${helpSuffix(s, helpAim)}`)} onact={(a) => act(a)} />{/if}
{/snippet}

{#snippet itemList()}
  {#if kit}
  <div class="kit">
    <div class="small muted">Your belt allows {beltUses} per fight from each pool: healing {poolLeft('heal')} left, mana {poolLeft('mana')} left, other {poolLeft('other')} left. Using an item ends your turn.</div>
    {#if kit.length === 0}<p class="small muted">You carry no consumables. The Apothecary of any city sells them.</p>{/if}
    {#each CONSUMABLE_CATS as cat (cat.id)}
      {@const list = kit.filter((k) => k.category === cat.id)}
      {#if list.length}
        <div class="kitcat small muted">{__t(cat.name)}</div>
        {#each list as k (k.id)}
          {@const noMana = k.category === 'mana' && !hasMana}
          {@const quick = k.id === battle.hero.belt_id ? 'B' : k.id === battle.hero.potion_id ? 'M' : ''}
          <button class="skill" disabled={hold || poolLeft(cat.pool) < 1 || noMana} onclick={() => act(`use:${k.id}`)}>
            <BrewIcon {k} size={34} />
            <span class="skt">
              <span class="spread"><strong>{trData(k.name, 'Consumable')} <span class="muted">×{k.qty}</span>{#if quick}{' '}<span class="tag">{quick}</span>{/if}{#if breaks(`use:${k.id}`, null, Number(k.heal_pct ?? 0) > 0)}<OathCrack />{/if}</strong>
                <span class="small muted">{poolLeft(cat.pool) < 1 ? 'used up this fight' : noMana ? 'you have no mana' : ''}</span></span>
              <span class="small muted">{consumableText(k)}</span>
            </span>
          </button>
        {/each}
      {/if}
    {/each}
  </div>
  {/if}
{/snippet}

{#snippet skillList()}
  <div class="skills">
    {#each skills as sk, i (sk.id)}
      {@const wait = cd(sk.id)}
      {@const short = hasMana && (sk.mana ?? 0) > mana}
      {@const dt = (sk.dmg_type ?? 'physical') as DmgType}
      {@const r = battle.m_res?.[dt] ?? 0}
      {@const far = !skillReach(sk.kind)}
      {@const to = forOne(sk) ? helpName(sk) : null}
      {@const cb = combo(sk)}
      {@const hit = clash(sk)}
      {@const copy = copies(sk)}
      {@const shut = souls && soulLocked(hs.cm, sk, battle.turn)}
      <button class="skill" class:lit={(!!cb || hit) && !(wait > 0 || short || far || shut)} style={hit ? '--c:#d66aa8' : cb ? `--c:${stateLook(cb.st).color}` : ''} disabled={hold || silenced || dazed || wait > 0 || short || far || shut} onclick={() => act(`skill:${sk.id}${helpSuffix(sk, helpAim)}`)}>
        <SkillIcon skill={sk} size={38} dim={wait > 0 || short || far || shut} />
        <span class="skt">
        <span class="spread"><strong>{i < 10 ? `${(i + 1) % 10}. ` : ''}{#if souls && soulOf(sk)}<SoulMark soul={soulOf(sk)!} size={17} />{' '}{/if}{__t(sk.name)}<PlanTick fits={fits(`skill:${sk.id}`, sk)} />{#if to}{' '}<span class="good small">→ {to}</span>{/if}{#if sk.kind !== 'support'}{' '}<span class="dt" style="color:{DMG_INFO[dt].color}">{DMG_INFO[dt].icon}</span>{/if}{#if sk.kind !== 'support' && r < 0}{' '}<span class="good small">weak spot</span>{:else if sk.kind !== 'support' && r >= 0.3}{' '}<span class="bad small">resisted</span>{/if}</strong><span class="small muted">{sk.mana ? __t('{0} mana · ', [sk.mana]) : ''}{far ? 'out of reach' : wait > 0 ? `ready in ${wait}` : short ? 'not enough mana' : shut ? (soulOf(sk) === 'n' ? 'only the Night can do it' : 'only the Day can do it') : `cooldown ${sk.cooldown - 1}`}</span></span>
        {#if breaks(`skill:${sk.id}`, sk)}<span class="small cbl" style="--c:#d0544a">✗ Breaks your oath</span>{/if}
        {#if oath && weighs(sk)}<span class="small cbl" style="--c:#d9c07a">{weighs(sk)}</span>{/if}
        {#if souls && !shut && soulSays(sk)}<span class="small cbl" style="--c:{soulOf(sk) === 'n' ? '#8fb0ec' : '#f2bd4d'}">{soulSays(sk)}</span>{/if}
        {#if hourSays(sk)}<span class="small cbl" style="--c:#dcb77f">⧗ {hourSays(sk)}</span>{/if}
        {#if ghostSays(sk)}<span class="small cbl" style="--c:#b7c9a2">👻 {ghostSays(sk)}</span>{/if}
        {#if verseSays(sk)}<span class="small cbl" style="--c:#e9dfc6">✒️ {verseSays(sk)}</span>{/if}
        {#if tideSays(sk)}<span class="small cbl" style="--c:#6ec3dd">🌊 {tideSays(sk)}</span>{/if}
        {#if commandSays(sk)}<span class="small cbl" style="--c:#e08a92">⚑ {commandSays(sk)}</span>{/if}
        {#if boiler && machNote(sk)}<span class="small cbl" style="--c:#d1935c">{machNote(sk)}</span>{/if}
        {#if copy}<span class="small cbl">🎭 {__t('copies {0}', [copy])}</span>{/if}
        {#if hit}<span class="small cbl">💥 Clash: 50% stronger, and it loses this move and its strike</span>{/if}
        {#if cb}<span class="small cbl">🔗 {STATE_TEXT[cb.st].name}: {planWords(cb.p)}{#if cb.with}{' '}<span class="muted">· a duet with {cb.with}</span>{/if}</span>{#if desk}{' '}<ComboTag skill={sk} read />{/if}
        {:else}<ComboTag skill={sk} />{/if}
        <span class="small muted">{__t(sk.description)}</span>
        <SkillFacts skill={sk} compact />
        </span>
      </button>
    {/each}
  </div>
{/snippet}

{#snippet tags()}
  <VariantTag v={foeVariant} />
  {#if fightQuests.length}<span class="qtag" title={fightQuests.map((q) => `${q.title}: ${q.progress}/${q.need}`).join('\n')}>📜 Quest</span>{/if}
{/snippet}

<div class="panel stack fight" bind:this={root} class:over={!active} class:party class:packed={pack.some((p) => p.in)} class:carded={boiler || oath || souls || cmd || hours || cards || ghost || tide || desk}>
  <div class="spread top">
    <h2>
      {#if battle.kind === 'boss'}<span class="epic">☠</span>{/if}
      {battle.monster_name} <span class="muted small"><span class="nb">lv {battle.monster_level}</span><span class="pcs">{battle.kind === 'boss' ? ' · boss' : ''}</span></span>
      {#if !screen.phone}{@render tags()}{/if}
    </h2>
    <span class="muted small tnow">
      <span class="pcs">{battle.mode === 'auto' ? 'Auto fight · ' : ''}{party ? 'Party fight · ' : ''}</span><span class="turns" class:soon={active && turnsLeft <= 10} class:last={active && turnsLeft <= 3}
        title="A fight lasts at most {turnMax} turns. After turn {turnMax} the monster loses interest and slinks away: no reward, no penalty.">⏳ Turn {Math.min(turnNow, turnMax)} of {turnMax}</span><Info label="How a fight works"><p>You have <strong>{turnMax} turns</strong> to win{phases > 1 ? ' (a boss with two health bars stays longer)' : ''}. After that the monster loses interest and slinks away: no reward, no penalty.</p>{#if foeVariant && (foeVariant.size !== 'normal' || foeVariant.rar !== 'common')}<p>Not a usual one: health {times(foeVariant.hp)}, damage {times(foeVariant.dmg)}, XP and gold {times(foeVariant.pay)}{foeVariant.loot !== 1 ? `, gear drops ${times(foeVariant.loot)}` : ''}.</p>{/if}<p>{#if party}Everyone acts, then the monster strikes (it goes for Wardens and defenders more often).{/if} A turn lasts at least {clock.min} s and at most {clock.max} s; when the time runs out, you fight on instinct with your Auto-Battle settings. {#if (battle.pets ?? []).length}Your companions act after you each turn, and the monster sometimes goes for them instead of you.{/if} Attack can land twice ({Math.round(Number(battle.hero.double ?? 0) * 100)}% double strike chance). Skills use one attack and most cost mana. Buttons with ▾ only open a list and never use your turn; choosing something from the list does. Defend, Skip and Flee end your turn. The skills list stays open between turns until you close it. Out of reach, Attack becomes Advance (the first one is a Charge); Fall back opens the distance once every 4 turns. Keys: A attack, R fall back, S skills, I items, D defend, B belt medicine, M belt mana potion, W skip.</p></Info>
    </span>
    {#if tools && active}<span class="tools">{@render tools()}</span>{/if}
  </div>

  {#if active && turnsLeft <= 10}
    <p class="small banner warn" class:hurry={turnsLeft <= 3}>⏳ {turnsLeft === 0 ? `Last turn: ${battle.monster_name} slinks away after it, and you get nothing.` : `${battle.monster_name} is losing interest: it slinks away in ${turnsLeft} more turn${turnsLeft === 1 ? '' : 's'}, and you get nothing.`}</p>
  {/if}
  {#if justWon}
    <p class="small banner good">Victory over {justWon.monster_name}: +{justWon.xp.toLocaleString()} XP, +{justWon.gold.toLocaleString()} gold. But the noise drew something else.</p>
  {/if}
  {#if battle.ambush && active}
    <p class="bad small banner">Ambush! It struck first{battle.turn <= 1 ? ', but a first strike never knocks you out' : ''}. Fight, or try to flee.</p>
  {/if}
  {#if active && !party && ms.fresh === battle.turn && battle.turn > 1}
    <p class="small banner breath">{battle.monster_name} has just stepped up. Until this turn ends the others strike only from the flank and cannot knock you out.</p>
  {/if}
  {#if active && ms.rising}
    <p class="small banner rise"><strong>Second bar.</strong> {ms.text || 'It rises again, stronger.'} It spends this turn gathering strength: heal up or strike.</p>
  {:else if warning && active}
    <p class="small banner warn">⚠ {warning}</p>
  {/if}

  {#if pf && active && ms.gi}
    <GiantCard gi={ms.gi} turn={turnNow} hp={monHp} max={monMax} last={phase >= phases} heroes={pf.heroes} me={me.character.id} />
  {/if}

  <BattleStage {scene} night={!!sky()?.night && !sky()?.underground} hero={{ key: 'me', name: me.character.name, url: myFigure, out: out || battle.hero_hp <= 0 || battle.status === 'lost' }} heroHp={battle.hero_hp}
    {friends} {behind} pets={(battle.pets ?? []).map((p) => ({ icon: p.icon ?? '🐾', art: petArt(p), name: p.name, down: !!p.max_hp && (p.hp ?? 0) <= 0 }))}
    foe={{ key: 'foe', name: battle.monster_name, url: null }} beast={foeBeast} foeHp={monHp} foeKey={`${battle.id}|${battle.monster_name}|${monMax}`} crits={battle.crits} {flank}
    dist={ranged ? dist : null} reach={myReach} foeReach={mReach} intent={active ? __t(intent) : ''} danger={!!nextMove?.warned || heavyNext} guarding={active && guarded} stunned={foeStunned} status={follow && pf?.status === 'won' ? 'won' : battle.status} {caption} />

  {#if !active}
    <FightEnd {battle} {pf} {othersFight} {canAgain} leader={isLeader} giant={!!ms.gi} bars={phases} {turnMax} slain={slainList} hp={youHp} now={tick} />
  {/if}

  <div class="foe">
    <Meter value={monHp} max={monMax} kind="enemy" size="lg" label={battle.monster_name} floaters={false} />
    <div class="facts">
    {#if active}
      <!-- v0.34.5: Poise, and what is open on it for a combo. -->
      <div class="combo small">
        <span class="poise" class:broken title={broken ? 'Its Poise is broken: it takes 30% more damage until the end of this turn.' : 'Every combo cracks its Poise. When it breaks, the foe drops its next move, cannot strike that turn and takes 30% more damage until the end of your next turn.'}>
          {#if broken}💥 Broken: +30% damage{:else}<span class="muted">Poise</span>{#if pois.max > 10}<strong>{pois.left} / {pois.max}</strong>{:else}{#each { length: pois.max } as _, i}<i class:gone={i >= pois.left}></i>{/each}{/if}{/if}
        </span>
        {#each open as o (o.id)}
          {@const look = stateLook(o.id)}
          <span class="cstate" style="--c:{look.color}" title="{STATE_TEXT[o.id].name}: {STATE_TEXT[o.id].text}">{look.icon} {STATE_TEXT[o.id].name} · {o.left}{#if o.by && o.by !== me.character.id && names[o.by]}<span class="muted">{' '}· {names[o.by]}</span>{/if}</span>
        {/each}
        {#if ms.ch && ms.ch.n > 1 && ms.ch.t + 4 >= turnNow}<span class="muted" title="Combos within 4 turns of each other: each one hits harder than the last.">Chain ×{ms.ch.n}</span>{/if}
        {#if moves.length && (ms.rising || toNext > 0)}<span class="muted">{ms.rising ? 'gathering strength this turn' : `special attack in ${toNext} turn${toNext === 1 ? '' : 's'}`}</span>{/if}
        {#if hasKit}<Info label="What it can do"><div class="kitinfo">
        {#each traits as t (t.id)}<div><strong>{t.name}.</strong> <span class="muted">{t.blurb}</span></div>{/each}
        {#if moves.length}
          <div class="rot">
            <span class="muted">Every {every === 2 ? '2nd' : every === 3 ? '3rd' : `${every}th`} turn, in this order:</span>
            {#each moves as mv, i (i)}<span class="mv" class:nx={active && i === nextIdx}>{mv.name}{mv.warned ? ' ⚠' : ''}</span>{/each}
          </div>
          {#each [...new Map(moves.map((m) => [m.id, m])).values()] as mv (mv.id)}<div><strong>{mv.name}.</strong> <span class="muted">{mv.blurb}</span></div>{/each}
        {/if}
        {#if phases > 1 && phase === 1}<div class="muted">When the first bar is emptied it rises again with a larger second bar, harder hits and new attacks.</div>{/if}
        </div></Info>{/if}
      </div>
    {:else if hasKit}
      <div class="combo small"><span class="muted">What it could do</span>{#if hasKit}<Info label="What it can do"><div class="kitinfo">
        {#each traits as t (t.id)}<div><strong>{t.name}.</strong> <span class="muted">{t.blurb}</span></div>{/each}
        {#if moves.length}
          <div class="rot">
            <span class="muted">Every {every === 2 ? '2nd' : every === 3 ? '3rd' : `${every}th`} turn, in this order:</span>
            {#each moves as mv, i (i)}<span class="mv" class:nx={active && i === nextIdx}>{mv.name}{mv.warned ? ' ⚠' : ''}</span>{/each}
          </div>
          {#each [...new Map(moves.map((m) => [m.id, m])).values()] as mv (mv.id)}<div><strong>{mv.name}.</strong> <span class="muted">{mv.blurb}</span></div>{/each}
        {/if}
        {#if phases > 1 && phase === 1}<div class="muted">When the first bar is emptied it rises again with a larger second bar, harder hits and new attacks.</div>{/if}
        </div></Info>{/if}</div>
    {/if}
    {#if phases > 1}
      <div class="phases small" title="This boss has two health bars. The second is larger and it fights harder.">
        <span class="ph" class:on={phase === 1} class:spent={phase > 1}>Bar 1</span>
        <span class="ph two" class:on={phase === 2}>Bar 2{phase === 1 ? ' · waits behind the first' : ' · stronger'}</span>
      </div>
    {/if}
    <div class="chips small">
      {#if screen.phone}{@render tags()}{/if}
      {#if phases > 1}<span class="chip danger ph1">{__t('Bar {0} of {1}', [phase, phases])}</span>{/if}
      <span class="chip" style="--c:{DMG_INFO[mType].color}" title="The damage it deals">{DMG_INFO[mType].icon} deals {DMG_INFO[mType].name.toLowerCase()}</span>
      {#each mRes as r (r.type)}
        <span class="chip" class:weak={r.v < 0} style="--c:{DMG_INFO[r.type].color}" title={r.v < 0 ? 'Weak to this' : 'Resists this'}>
          {DMG_INFO[r.type].icon} {__t(r.v < 0 ? 'weak' : 'resists')} {Math.round(Math.abs(r.v) * 100)}%
        </span>
      {/each}
      {#if (pf && active ? pf.stunned : battle.stunned)}<span class="chip state">stunned</span>{/if}
      {#if (pf && active ? pf.m_weak_turns : battle.m_weak_turns) > 0}<span class="chip state">weakened {pf && active ? pf.m_weak_turns : battle.m_weak_turns}</span>{/if}
      {#if (pf && active ? pf.dot_turns : battle.dot_turns)}<span class="chip state">lingering {pf && active ? pf.dot_dmg : battle.dot_dmg}/turn · {pf && active ? pf.dot_turns : battle.dot_turns}</span>{/if}
      {#if pf && pf.strikes > 1}<span class="chip state" title={__t('Twice with 3 or more heroes. In a party of 6 or more once for every two heroes who stand, and every hero past the fourth makes its blows harder.')}>{__t('{0} strikes a turn', [strikesNow(pf.strikes, active ? standing : pf.heroes.length)])}{active && harderBlows(standing) > 0 ? ` · +${harderBlows(standing)}%` : ''}</span>{/if}
      {#if active && ms.mk && ms.mk.u >= turnNow}<span class="chip state" title="It takes more damage from everything">🎯 open +{pct(ms.mk.p)}% · {ms.mk.u - turnNow + 1}</span>{/if}
      {#if active && ms.fb && ms.fb.u >= turnNow}<span class="chip state" title="If it makes a special move all the same, it takes this much arcane damage">✋ {__t('forbidden: {0} damage', [Math.round(ms.fb.d).toLocaleString()])} · {ms.fb.u - turnNow + 1}</span>{/if}
      {#if hands}<span class="chip state" title="Every new hand that strikes it makes all blows on it stronger, 5 hands at most">📣 {__t('Focus: {0}', [plural(hands.hands, 'hand', 'hands')])} +{hands.pct}% · {hands.left}</span>{/if}
      {#if sealed}<span class="chip state" title="It cannot use its special moves">🤐 sealed · {sealed}</span>{/if}
      {#if active && (ms.barrier ?? 0) > 0}<span class="chip state" title="Soaks your hits until it breaks">🛡 barrier {Math.round(ms.barrier ?? 0).toLocaleString()}</span>{/if}
      {#if active && ms.counter}<span class="chip danger" title="Every blow landed within its reach is answered at 150% this turn">↩ counter stance</span>{/if}
      {#if active && (ms.rage ?? 0) > 0}<span class="chip danger" title="It hits harder every turn">🔥 enraged +{pct(ms.rage)}%</span>{/if}
      {#if active && (ms.stolen ?? 0) > 0}<span class="chip danger" title="Win the fight to get it back">💰 it holds {ms.stolen} of your gold</span>{/if}
      {#if active && ms.adapt && ms.adapt.n > 0}<span class="chip state" title="Switch damage type to clear it">{DMG_INFO[ms.adapt.t as DmgType]?.icon ?? ''} hardened +{Math.min(40, ms.adapt.n * 8)}%</span>{/if}
    </div>
    </div>
    {#if pack.length}
      <div class="pack small">
        {#if pack.some((p) => p.in)}<span class="muted lead" title="All of them act every turn: those at your flank strike at {Math.round((packLed ? PACK.flankLed : PACK.flank) * 100)}% strength, the one in front strikes in full. When the one in front falls, the next steps up.">Also in this fight ({pack.length}):</span>{/if}
        {#each pack as p, i (i)}
          {#if p.in}
          <div class="pm" class:in={p.in} class:main={p.main}>
            <span class="pn">{#if p.main}<span title="The monster you attacked">★{' '}</span>{/if}{p.name} <span class="muted">lv {p.level}</span></span>
            {#if p.in}<span class="pbar"><Meter value={p.hp} max={p.mx ?? p.hp} kind="enemy" size="xs" floaters={false} /></span>{/if}
            <span class="muted ps">{p.in ? `at your flank · ${Math.round((packLed ? PACK.flankLed : PACK.flank) * 100)}% hits` : `on its way · turn ${p.arrive ?? '?'}`}{p.st?.stunned ? ' · stunned' : ''}{p.st?.dt ? ' · burning' : ''}</span>
            {#if p.in}
              <button class="tgt" disabled={game.busy} onclick={() => act(`target:${i}`)}
                title={party ? 'Turn on it: your blows and skills go to it, while the rest of your party keeps its own pick. Free: it does not use your turn.' : `Turn on it: it comes in front of you and strikes in full, while ${battle.monster_name} keeps its wounds and strikes from the flank. Free: it does not use your turn.`}>🎯 Target</button>
            {/if}
          </div>
          {/if}
        {/each}
        {#if coming.length}
          <!-- v0.22.25: the ones still on their way share one line, so the cards that matter (and the buttons) stay high on a phone. -->
          <span class="muted coming">On the way: {coming.map((p) => `${p.name} (lv ${p.level}, turn ${p.arrive ?? '?'})`).join(' · ')}</span>
        {/if}
      </div>
    {/if}
  </div>

  {#if pf && (active || othersFight) && mates.length}
    <PartyTiles {mates} turn={turnNow} aim={helpAim?.k === 'a' ? helpAim.id : null} canAim={active && hasForOne} total={pf.heroes.length} {standing} {share}
      onaim={(h) => (helpAim = h ? { k: 'a', id: h.character_id, name: h.name } : null)} />
  {/if}
  {#if !docked || (battle.pets?.length && !screen.phone)}
    <div class="you">
      {#if !docked}{@render ownBar()}{/if}
      <Companions pets={battle.pets ?? []} compact={screen.phone} aim={helpAim?.k === 'p' ? helpAim.i : null}
        onaim={active && healsOne ? (i) => (helpAim = i === null ? null : { k: 'p', i, name: battle.pets![i].name }) : undefined} />
    </div>
  {/if}

  {#if active}
    {#if myTurnDone}
      <p class="small banner wait">
        {waitingFor.length > 4 ? __t('Waiting for {0} heroes.', [waitingFor.length]) : waitingFor.length ? `Waiting for ${waitingFor.join(', ')}.` : 'The monster is about to act.'}
      </p>
    {/if}
    {#if !line}{@render classCard()}{/if}
    {#if myTurnDone && turnStart !== null}<TurnClock start={turnStart} {now} waiting label="Turn ends" />{/if}
    <div class="dock">
    <!-- What is on you stands on the buttons, not above them: it was the first thing to slide out of sight. -->
    <div class="mychips">
      {#if screen.phone && battle.pets?.length}
        <!-- Who fights beside you takes one place in the row, with its health as its colour; a tap aims your healing. -->
        <div class="chips small" role="group" aria-label={__t('Who fights beside you')}>
          {#each battle.pets as p, i (`${p.id}:${i}`)}
            {@const full = p.max_hp ? Math.max(0, p.hp ?? 0) / p.max_hp : 1}
            {@const mine = helpAim?.k === 'p' && helpAim.i === i}
            <svelte:element this={healsOne && p.max_hp && full > 0 ? 'button' : 'span'} class="chip pet" class:aimed={mine} class:low={full < 0.35} role={healsOne && p.max_hp && full > 0 ? 'button' : undefined} aria-pressed={healsOne ? mine : undefined} style="--f:{Math.round(100 * full)}%"
              title={p.name} onclick={healsOne && p.max_hp && full > 0 ? () => (helpAim = mine ? null : { k: 'p', i, name: p.name }) : undefined}>{p.icon || '🐾'} {p.name}{#if p.max_hp}{' '}<b>{full > 0 ? `${Math.max(1, Math.round(100 * full))}%` : __t('down')}</b>{/if}{#if p.part}{' '}⚙{p.part}{/if}{#if p.turns}{' '}· {p.turns}{/if}</svelte:element>
          {/each}
        </div>
      {/if}
    {#if active && (hs.bleed || hs.burn || hs.poison || hs.sunder || hs.enfeeble || hs.hex || silenced || dazed)}
      <div class="chips small ails" aria-label="What ails you">
        {#if hs.bleed}<span class="chip danger" title="Damage at the start of each turn">🩸 bleeding {hs.bleed.d}/turn · {hs.bleed.t}</span>{/if}
        {#if hs.burn}<span class="chip danger" title="Damage at the start of each turn">🔥 burning {hs.burn.d}/turn · {hs.burn.t}</span>{/if}
        {#if hs.poison}<span class="chip danger" title="Damage at the start of each turn. Stacks up to 3 times.">☠ poisoned{(hs.poison.n ?? 1) > 1 ? ` ×${hs.poison.n}` : ''} {hs.poison.d}/turn · {hs.poison.t}</span>{/if}
        {#if hs.sunder}<span class="chip danger" title="30% less physical resistance">⛓ armor torn · {hs.sunder}</span>{/if}
        {#if hs.hex}<span class="chip danger" title="You take 20% more damage from everything">☠ hexed · {hs.hex - 1}</span>{/if}
        {#if hs.enfeeble}<span class="chip danger" title="You deal less damage">❄ you deal {pct(hs.enfeeble_p ?? 0.25)}% less · {hs.enfeeble}</span>{/if}
        {#if silenced}<span class="chip danger" title="No skills this turn">🤐 skills sealed · {hs.silence}</span>{/if}
        {#if dazed && hs.grip}<span class="chip danger" title={__t('The giant holds you: Defend, wait or use your belt')}>✊ {__t('held')}</span>
        {:else if dazed}<span class="chip danger" title="No attack or skill this turn: Defend, wait or use your belt">💫 dazed · {hs.daze}</span>{/if}
      </div>
    {/if}

    {#if ba && !(cmd && baMine)}
      <div class="chips small"><span class="chip good" title="A banner stands here. It is worth more every turn, 5 turns at most.">⚑ {names[ba.by] ? __t('Banner of {0}', [names[ba.by]]) : __t('Banner')}: {stood > 0 ? __t('+{0}% damage, −{1}% damage taken', [bannerDmg(ba, stood), bannerGuard(ba, stood)]) : __t('from the next turn')}</span></div>
    {/if}
    {#if active && (mech.length || ansChip)}
      <div class="chips small mech" aria-label="Your mechanic">
        {#each mech as c}<span class="chip good" title={c.title}>{c.icon} {c.text}</span>{/each}
        {#if ans && ansChip}<span class="chip" class:good={ansChip.ready} title="Your answer, on the enemy's turn. {answerWhen(ans)}: {ans.what}">{ansChip.text}</span>{/if}
      </div>
    {/if}
    {#if active && newRange && ((rg.far ?? 0) > 0 || band || (rg.brace ?? 0) > 0)}
      <div class="chips small range">
        {#if band}<span class="chip" class:good={band.good} class:danger={!band.good} title={(rg.near ?? 0) < 0 ? 'Your shots hit harder at 1 step or closer' : band.good ? 'Your shots hit harder from 4 steps or more' : 'A long weapon is clumsy with the monster on top of you. Fall back to open the distance.'}>{band.text}</span>{/if}
        {#if newRange && (rg.far ?? 0) > 0 && !band}<span class="chip" title="Long shot from 4 steps or more, point blank at 1 step or closer">➶ long shot from 4 steps</span>{/if}
        {#if newRange && (rg.brace ?? 0) > 0 && dist > mReach && dist <= myReach}<span class="chip good" title="A monster that steps closer while inside your reach takes a free strike">⚑ braced: free strike at {Math.round((rg.brace ?? 0) * 100)}% when it steps in</span>{/if}
      </div>
    {/if}
    {#if buffs.length}
      <div class="chips small" aria-label="Blessings on you">{#each buffs as bf (bf.k)}<span class="chip good">{bf.name}: {Math.max(0, bf.until - battle.turn)} turn{bf.until - battle.turn === 1 ? '' : 's'}</span>{/each}</div>
    {/if}
    </div>
    {#if docked}{@render ownBar()}{/if}
    {#if !myTurnDone}
      <div class="small turnline">
        <span title={__t('Attacks this turn: {0} of {1} left. Attack speed {2}', [battle.swings_left, battle.swings_total, Number(battle.hero.speed).toFixed(2)])}>
          <span class="aw">{__t('Attacks')}{' '}</span>{#each { length: battle.swings_total } as _, i}<span class="pip" class:spent={i < used}></span>{/each}
        </span>
        {#if hasForOne && allies.length}
          <!-- v0.40.8: whom your support skills help. A tap on a hero or a companion aims them, a tap here takes them back. -->
          <button class="aim" class:on={!!helpAim} class:long={!!helpAim && nameStep(helpAim.name) > 0} disabled={!helpAim} onclick={() => (helpAim = null)} aria-label={helpAim ? __t('Your help goes to {0}. Tap to help yourself again.', [helpAim.name]) : __t('Your help goes to yourself')}
            title={__t('Heals, shields, mana and blessings for one go to the hero you tap. Companions and summons only take healing. Party skills always reach everyone.')}><span aria-hidden="true">💚→</span> <span class="to">{helpAim ? helpAim.name : __t('You')}</span>{#if helpAim}<span aria-hidden="true">{' '}✕</span>{/if}</button>
        {/if}
        {#if arrowsLeft !== null}<span class="muted" title={ammoLeft(Math.max(0, arrowsLeft - (battle.hits ?? 0)))}>🏹 {Math.max(0, arrowsLeft - (battle.hits ?? 0))}</span>{/if}
        {#if turnStart !== null}<div class="tc"><TurnClock start={turnStart} {now} /></div>{/if}
      </div>
    {/if}
    {#if line}<ClassLine {line} open={sheet === 'card'} busy={hold} live={!myTurnDone} onopen={() => (sheet = 'card')} onact={(a) => act(a)} />{/if}
    {#if bar.length && (screen.phone || (!cards && !skillsOpen)) && !myTurnDone}<SkillBar tiles={bar} busy={hold} onuse={(sk) => act(`skill:${sk.id}${helpSuffix(sk, helpAim)}`)} />{/if}
    <div class="actions">
      {#if (battle.hero.gear as { no_attack?: boolean } | undefined)?.no_attack}
        <button class="big" class:primary={!brace} disabled={dazed} aria-disabled={hold} onclick={() => act('attack')} title="{({ shields: 'Two shields', tome_shield: 'Grimoire and shield', grimoires: 'Two grimoires' } as Record<string, string>)[String((battle.hero.gear as { grip?: string } | undefined)?.grip)] ?? 'Your hands are full'}: no basic attack, skills only. Channel to gather 12% mana; ends your turn.">Channel</button>
      {:else if !inReach}
        <button class="big" class:primary={!brace} disabled={dazed} aria-disabled={hold} onclick={() => act('attack')} title="Out of your reach ({myReach}). Close in by {newRange ? advanceBy : battle.h_move ?? 1} step(s); ends your turn.{newRange && !hs.charged ? ' Your first advance of a fight is a charge: one extra step.' : ''}">{stepWord}</button>
      {:else}
        <button class="big" class:primary={!brace} disabled={dazed} aria-disabled={hold} onclick={() => act('attack')} title={dazed ? 'You are dazed this turn: Defend, wait or use your belt' : ''}>{dazed ? (hs.grip ? __t('Held') : 'Dazed') : 'Attack'}{#if breaks('attack')}<OathCrack />{/if}<PlanTick fits={fits('attack')} /></button>
      {/if}
      <button class="guard" class:primary={brace} disabled={out} aria-disabled={hold} onclick={() => act('guard')} title={out ? 'You have no hands out here' : party ? 'End your turn, take half damage and draw the monster\'s attention' : 'End your turn and take half damage'}>Defend{#if breaks('guard')}<OathCrack />{/if}<PlanTick fits={fits('guard')} /></button>
      {#if !cards && skills.length}<button class="drop" class:open={skillsOpen && !screen.phone} aria-expanded={screen.phone ? sheet === 'skills' : skillsOpen} onclick={openSkills} title="What each of your skills does (key S). Opening the list does not use your turn.">
        <span>Skills</span><span class="caret" aria-hidden="true">{skillsOpen && !screen.phone ? '▴' : '▾'}</span>
      </button>{/if}
      {#if kit}
      <button class="drop" class:open={itemsOpen} aria-expanded={itemsOpen} disabled={out} aria-disabled={hold} onclick={openItems} title="Show or hide the medicine, potions, mana and other consumables you carry (key I). Opening the list does not use your turn.">
        <span>{brief ? __t('Items {0}', [kitCount]) : __t('Items ({0})', [kitCount])}{#if breaks('use:')}<OathCrack />{/if}</span><span class="caret" aria-hidden="true">{itemsOpen ? '▴' : '▾'}</span>
      </button>
      {:else}
      <button disabled={out || battle.bandages < 1} aria-disabled={hold} onclick={() => act('bandage')} title="Use what is on your belt (set it in the City), ends your turn. {Math.round(Number(battle.hero.belt_heal ?? 0.3) * 100)}% HP">
        {battle.hero.belt_name ?? 'Bandage'} ({battle.bandages}){#if breaks('bandage')}<OathCrack />{/if}
      </button>
      <button disabled={out || (battle.potions ?? 0) < 1} aria-disabled={hold} onclick={() => act('potion')} title="Drink the mana potion on your belt (set it at the Apothecary), ends your turn. {Math.round(Number(battle.hero.potion_mana ?? 0) * 100)}% mana">
        {battle.hero.potion_name ?? 'Mana potion'} ({battle.potions ?? 0}){#if breaks('potion')}<OathCrack />{/if}
      </button>
      {/if}
      {#if ranged}
        {#if newRange}
        <button disabled={dist >= 8 || fbLeft > 0} aria-disabled={hold} onclick={() => act('retreat')} title="Step back {battle.h_move ?? 1} step(s){(rg.parting ?? 0) > 0 ? ` and loose a parting shot at ${Math.round((rg.parting ?? 0) * 100)}%` : ''}; ends your turn. A monster that has to step in again does not strike that turn. Once every 4 turns.">{brief ? __t('Step back') : __t('Fall back')}{fbLeft > 0 ? ` (${fbLeft})` : ''}{#if breaks('retreat')}<OathCrack />{/if}</button>
        {:else}
        <button disabled={dist >= 8} aria-disabled={hold} onclick={() => act('retreat')} title="Step back one step; ends your turn">{brief ? __t('Step back') : __t('Fall back')}{#if breaks('retreat')}<OathCrack />{/if}</button>
        {/if}
      {/if}
      <button aria-disabled={hold} onclick={() => act('skip')} title="End your turn without acting">{brief ? __t('Pass turn') : __t('Skip turn')}{#if breaks('skip')}<OathCrack />{/if}</button>
      <button disabled={(out && bodyDown(hs.cm))} aria-disabled={hold} onclick={() => act('flee')} title={out && bodyDown(hs.cm) ? 'You cannot leave your body lying here' : party ? 'Try to leave the fight. Your party fights on.' : 'Try to escape. No reward, no penalty.'}>Flee</button>
    </div>
    </div>
    {#if itemsOpen && kit && !myTurnDone && !out}
      {@render itemList()}
    {/if}
    {#if skillsOpen && !screen.phone && !cards}
      {@render skillList()}
    {/if}
  {/if}

  <div class="side"><BattleLog {lines} live={active} {names} me={me.character.id} foe={battle.monster_name} /></div>
  <p class="said" role="status">{said}</p>
</div>

{#if sheet && active}
  <PhoneSheet title={sheet === 'items' ? __t('Items') : sheet === 'skills' ? __t('Skills') : (line?.name ?? '')} z="var(--z-win)" onclose={() => (sheet = null)}>
    {#snippet head()}{#if turnStart !== null}<TurnClock start={turnStart} {now} waiting={myTurnDone} />{/if}{/snippet}
    {#if sheet === 'items'}{@render itemList()}{:else if sheet === 'skills'}{@render skillList()}{:else}{@render classCard()}<KitWords kit={kitList} known={me.character.mixes ?? []} />{/if}
  </PhoneSheet>
{/if}

<style>
  .side > :global(.blog) { margin-top: 0.3rem; }
  .nb { white-space: nowrap; }
  .aim { min-width: 0; min-height: 0; max-width: 11.5rem; display: flex; align-items: center; gap: 0.3rem; padding: 0.12rem 0.55rem; border-radius: 999px; background: transparent; border-color: var(--line); color: var(--muted); font-size: inherit; font-weight: 400; }
  .aim:disabled { opacity: 1; border-color: transparent; padding-inline: 0; }
  .aim.on { border-color: var(--good); color: var(--good); }
  .aim .to { min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .aim > span { flex: none; }
  .aim.long .to { font-size: 0.86em; letter-spacing: -0.02em; }
  .aim > .to { flex: 0 1 auto; }
  .said { position: absolute; width: 1px; height: 1px; margin: 0; overflow: hidden; clip-path: inset(50%); }
  .tnow { flex: none; }
  .top h2 { flex: 1; min-width: 0; }
  .tools { flex: none; display: flex; align-items: center; gap: 0.4rem; }
  .mychips { display: flex; flex-wrap: wrap; gap: 0.35rem; }
  .mychips:empty { display: none; }
  .mychips > .chips { display: contents; }
  .qtag { font-size: max(0.75rem, var(--fs-min)); font-weight: normal; color: var(--accent); border: 1px solid var(--accent); border-radius: 999px; padding: 0.05rem 0.45rem; vertical-align: middle; }
  .foe, .facts, .you { display: grid; grid-template-columns: minmax(0, 1fr); gap: 0.45rem; }
  .chips { display: flex; flex-wrap: wrap; gap: 0.3rem; }
  .turns { white-space: nowrap; }   /* v0.22.23: "Turn 1 of 80" no longer breaks before the number on phones */
  .chip { --c: var(--muted); border: 1px solid color-mix(in srgb, var(--c) 45%, transparent); color: var(--c); border-radius: 999px; padding: 0.05rem 0.5rem; font-size: max(0.75rem, var(--fs-min)); background: color-mix(in srgb, var(--c) 10%, transparent); }
  .ph1 { display: none; }
  .chip.weak { border-style: dashed; }
  .chip.pet { --c: var(--good); position: relative; min-height: 0; font-weight: 400; background: linear-gradient(to right, color-mix(in srgb, var(--c) 26%, transparent) var(--f), transparent var(--f)); }
  .chip.low { --c: var(--bad); }
  .chip.aimed { box-shadow: 0 0 0 1px var(--c); }
  button.chip::after { content: ''; position: absolute; inset: -9px 0; }
  .chip.state { --c: var(--accent); }
  .chip.danger { --c: var(--bad); }
  .chip.good { --c: var(--good); }
  .phases { display: grid; grid-template-columns: 1fr 1.3fr; gap: 4px; }
  .ph { text-align: center; padding: 0.1rem 0.4rem; border-radius: 6px; border: 1px solid var(--line); color: var(--muted); background: var(--panel-2); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .ph.on { color: var(--text); border-color: var(--bad); background: color-mix(in srgb, var(--bad) 18%, transparent); }
  .ph.two.on { border-color: #e8973a; background: color-mix(in srgb, #e8973a 22%, transparent); }
  .ph.spent { text-decoration: line-through; opacity: 0.6; }
  .kitinfo { display: grid; gap: 0.3rem; padding: 0.5rem 0.6rem; border-radius: 8px; background: var(--panel-2); border: 1px solid var(--line); }
  .pack { display: flex; flex-wrap: wrap; gap: 0.3rem 0.4rem; align-items: center; margin: 0.35rem 0; }
  .pack .pm { display: flex; flex-wrap: wrap; align-items: center; gap: 0.15rem 0.45rem; border: 1px solid var(--border); border-radius: 10px; padding: 0.2rem 0.5rem; min-width: 0; max-width: 100%; }
  .pack .pm.in { border-color: var(--danger, #c0564b); }
  .pack .pm.main { border-style: double; border-width: 3px; }
  .pack .pn { white-space: nowrap; overflow: hidden; text-overflow: ellipsis; max-width: 14rem; }
  .pack .pbar { width: 5.5rem; flex: none; }
  .pack .ps { white-space: nowrap; }
  .pack .coming { flex-basis: 100%; min-width: 0; overflow-wrap: anywhere; }
  .pack .tgt { min-height: 0; padding: 0.1rem 0.5rem; font-size: inherit; }
  .banner.breath { color: var(--accent); background: rgba(201, 161, 74, 0.12); }
  .banner.good { color: var(--good, #6a6); background: rgba(106, 170, 106, 0.12); }
  .rot { display: flex; flex-wrap: wrap; gap: 0.3rem; align-items: center; }
  .mv { border: 1px solid var(--line); border-radius: 4px; padding: 0 0.4rem; }
  .mv.nx { border-color: var(--accent); color: var(--accent); }
  .ails { margin-top: 0.1rem; }
  .banner.rise { color: #f0b060; background: rgba(232, 151, 58, 0.14); border: 1px solid #8a5a20; }
  .dt { font-size: 0.85em; }
  /* Attack and Defend lead; the rest shares one row below them, however many there are. */
  .dock { display: grid; grid-template-columns: minmax(0, 1fr); gap: 0.5rem; }
  .actions { display: flex; flex-wrap: wrap; gap: 0.4rem; }
  .actions button { flex: 1 1 calc(20% - 0.4rem); min-width: 0; }
  .actions .guard { flex: 1 1 30%; min-height: 52px; font-size: 1.05rem; }
  .turnline { display: flex; flex-wrap: wrap; align-items: center; gap: 0.3rem 0.9rem; }
  .turnline .tc { flex: 1 1 11rem; min-width: 0; }
  /* Dropdown toggles look different from actions: dashed outline, caret, no fill. */
  .actions .drop { display: flex; align-items: center; justify-content: space-between; gap: 0.3rem; background: transparent; border-style: dashed; }
  .actions .drop .caret { font-size: 0.8em; opacity: 0.8; }
  .actions .drop.open { border-style: solid; border-color: var(--accent); color: var(--accent); background: color-mix(in srgb, var(--accent) 10%, transparent); border-bottom-left-radius: 0; border-bottom-right-radius: 0; }
  .skills, .kit { display: grid; gap: 0.4rem; }
  .kitcat { text-transform: uppercase; letter-spacing: 0.06em; margin-top: 0.3rem; }
  .tag { font-size: max(0.7rem, var(--fs-min)); padding: 0 0.35rem; border: 1px solid var(--line); border-radius: 4px; color: var(--accent); }
  .skill { display: flex; align-items: center; text-align: left; gap: 0.6rem; }
  .skill.lit { border-color: var(--c); box-shadow: inset 4px 0 0 var(--c), 0 0 12px color-mix(in srgb, var(--c) 35%, transparent); }
  .cbl { color: var(--c); font-weight: 600; }
  .combo { display: flex; flex-wrap: wrap; align-items: center; gap: 0.3rem 0.6rem; }
  .poise { display: inline-flex; align-items: center; gap: 0.3rem; }
  .combo > :global(.info) { margin-left: 0; }
  .poise .muted { margin-right: 0.2rem; }
  .poise i { width: 0.6rem; height: 0.6rem; transform: rotate(45deg); background: #cdb98a; border-radius: 1px; }
  .poise i.gone { background: transparent; box-shadow: inset 0 0 0 1px var(--line); }
  .poise.broken { color: #f0c860; font-weight: 600; }
  .cstate { color: var(--c); border: 1px solid var(--c); border-radius: 999px; padding: 0 0.5rem; font-weight: 600; background: color-mix(in srgb, var(--c) 14%, transparent); }
  .skt { display: flex; flex-direction: column; align-items: stretch; gap: 0.15rem; flex: 1; min-width: 0; }
  .actions .big { flex: 1 1 55%; min-height: 52px; font-size: 1.1rem; }
  .pip { display: inline-block; width: 10px; height: 10px; border-radius: 50%; background: var(--accent); margin-left: 4px; }
  .pip.spent { background: var(--line); }
  .banner { margin: 0; padding: 0.4rem 0.6rem; border-radius: 8px; background: rgba(208, 100, 79, 0.12); }
  .turns.soon { color: var(--accent); font-weight: 600; }
  .turns.last { color: var(--bad-text); }
  .banner.warn.hurry { color: var(--bad-text); background: rgba(208, 100, 79, 0.14); }
  .banner.warn { color: var(--accent); background: rgba(201, 161, 74, 0.12); }
  .banner.wait { color: var(--text); background: rgba(91, 155, 213, 0.12); display: flex; justify-content: space-between; gap: 0.5rem; flex-wrap: wrap; }
  /* v0.40.8: PC. Your bar and the buttons stay at the edge of the window whatever stands above them. */
  @media (min-width: 861px) {
    .dock { position: sticky; bottom: 0; z-index: 8; margin: 0.75rem -1rem 0; padding: 0.6rem 1rem 0.75rem; background: var(--panel); border-top: 1px solid var(--line); }
    .fight.party > :global(.stage) { --h: clamp(150px, 24vh, 240px); }
    .party .phases { display: none; }
    .party .ph1 { display: inline; }
    .fight.party:has(> :global(.many)) > :global(.stage) { --h: clamp(140px, 22vh, 240px); }
  }
  /* Room beside the fight: the log stands there, as high as the window, and takes no height from it. */
  @media (min-width: 1100px) {
    .fight { position: relative; padding-right: calc(1rem + 316px); }
    .side { margin: 0; position: absolute; top: 1rem; right: 1rem; bottom: 1rem; width: 300px; }
    .side > :global(.blog) { position: sticky; top: 1rem; margin: 0; height: min(100%, calc(100dvh - 6.6rem)); max-height: none; box-sizing: border-box; }
    .dock { margin-right: 0; padding-right: 0; }
    /* One row of buttons: the two that matter are the widest. */
    .actions { flex-wrap: nowrap; }
    .actions button { flex: 1 1 0; min-height: 52px; padding-inline: 0.5rem; }
    .actions .big { flex: 2.2 1 0; }
    .actions .guard { flex: 1.4 1 0; }
  }
  @media (min-width: 861px) and (max-height: 820px) {
    .fight > :global(.stage) { --h: 170px; }
    .fight.party > :global(.stage), .fight.party:has(> :global(.many)) > :global(.stage) { --h: clamp(120px, 18vh, 240px); }
  }
  @media (max-width: 480px) {
    /* v0.22.12: columns may shrink below their longest word, so long labels wrap instead of pushing the row off the screen.
       v0.40.3: between words, never inside one; the five small ones keep their size at Biggest text. */
    .actions button { padding: 0.4rem 0.2rem; font-size: calc(0.86rem / var(--fs-scale)); line-height: 1.15; overflow-wrap: break-word; hyphens: manual; }
    .actions button:not(.big, .guard) { position: relative; flex: 1 1 0; min-width: min-content; }
    .actions button:not(.big, .guard) > :global(.crack) { position: absolute; top: -4px; right: -3px; }   /* the mark takes no room from the word */
    .actions .guard { font-size: 1rem; }
    .actions .drop { gap: 0.15rem; justify-content: center; }
    .actions .caret { display: none; }   /* here they open a sheet: the dashed edge says enough, the word needs the room */
    .actions .drop > span:first-child { min-width: 0; flex: 1; text-align: center; }
  }
  /* v0.22.17: phones. The fight fills the screen (see Adventure.svelte): the log sits between the foe and your own
     bars and takes the room that is left, so the buttons stay at the bottom of the screen. */
  @media (max-width: 860px) {
    .fight { display: flex; flex-direction: column; }
    .fight > :global(*) { flex: none; }
    .fight > :global(* + *) { margin-top: 0.5rem; }
    .side { display: contents; }
    .fight > .side > :global(.blog) { order: 1; margin-top: 0.5rem; flex: 1 1 3rem; min-height: 3rem; max-height: none; font-size: 0.95rem; }
    .fight > .you, .fight > :global(.tclock), .fight > .banner.wait, .fight > .dock { order: 2; }
    /* v0.40.8: who you fight stays in sight when the rest slides. */
    .fight > .top { position: sticky; top: -0.7rem; z-index: 9; margin: -0.35rem -0.75rem 0; padding: 0.35rem 0.75rem; background: var(--panel); }
    .fight > .top + :global(*) { margin-top: 0.1rem; }
    .fight h2 { font-size: calc(1.2rem / var(--fs-scale)); margin: 0; }
    .pcs, .phases { display: none; }
    .ph1 { display: inline; }
    /* A pack: one line for each of them (how hard they hit is in the guide and under a long press). */
    .pack .lead, .pack .ps { display: none; }
    .pack { gap: 0.25rem; margin: 0.2rem 0 0; }
    .pack .pm { flex: 1 1 100%; flex-wrap: nowrap; padding: 0.1rem 0.15rem 0.1rem 0.5rem; }
    .pack .pm.main { border-width: 1px; border-style: solid; }
    .pack .pn { flex: 1; }
    .pack .tgt { padding: 0.25rem 0.6rem; }
    /* Classes with a card of their own need the room more than the scene does. */
    .fight.carded > :global(.stage) { --h: 108px; }
    .foe, .facts { gap: 0.35rem; }
    /* v0.40.3: one line under the foe's bar; it slides when a lot is open on it. */
    .foe .combo { flex-wrap: nowrap; overflow-x: auto; scrollbar-width: none; white-space: nowrap; }
    .foe .combo > :global(*) { flex: none; }
    .tnow { font-size: calc(0.85rem / var(--fs-scale)); }
    .pack .coming { white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
    /* v0.40.3: when it is over, what came of it and where to go stand right under the scene; the foe and the log come after. */
    .fight.over > .foe, .fight.over > :global(.mates), .fight.over > .you { order: 1; }
    .fight.party > :global(.stage) { --h: 132px; }
    :global(html[data-text='xlarge']) .fight.party > :global(.stage) { --h: 84px; }
    .fight.party > .side > :global(.blog) { flex-basis: 3.2rem; min-height: 3.2rem; }
    /* However much stands above, the buttons stay in sight. */
    .fight > .dock { position: sticky; bottom: calc(-0.7rem - env(safe-area-inset-bottom)); z-index: 8; margin-inline: -0.75rem; padding: 0.35rem 0.75rem calc(0.7rem + env(safe-area-inset-bottom)); margin-bottom: calc(-0.7rem - env(safe-area-inset-bottom)); background: var(--panel); }
    .dock { gap: 0.4rem; }
    .fight .chip { font-size: 0.82rem; padding: 0.1rem 0.55rem; }
    /* What is on the foe and on you takes one line each and slides sideways. */
    .foe .chips, .mychips { flex-wrap: nowrap; overflow-x: auto; scrollbar-width: none; margin-inline: -0.75rem; padding: 0 0.75rem; }
    .mychips { margin-block: -9px; padding-block: 9px; }   /* a finger finds the low chips of the companions */
    .foe .chips > :global(*), .mychips .chip { flex: none; white-space: nowrap; }
    /* v0.40.3: the dock is a tool, not a text: at Biggest it keeps its height, so that the foe stays in sight above it. */
    .actions button { min-height: calc(2.75rem / var(--fs-scale)); }
    .actions .big, .actions .guard { min-height: calc(3.2rem / var(--fs-scale)); }
    .actions .big { font-size: 1.15rem; }
    .skill .spread { flex-wrap: wrap; gap: 0 0.6rem; }
    .turnline { flex-wrap: nowrap; }
    .turnline > span { flex: none; }
    /* Whom you help and the clock need the line more than the word does. */
    .turnline:has(> .aim) .aw, .turnline:has(> .aim.on) :global(.inst) { display: none; }
    .turnline { column-gap: 0.6rem; }
    .turnline .tc { flex: 1 1 0; }
  }
  /* Narrow phones: the foe and the turn on one line. */
  @media (max-width: 380px) {
    .fight h2 { font-size: calc(1.08rem / var(--fs-scale)); }
    .tnow { font-size: calc(0.8rem / var(--fs-scale)); }
    .top { gap: 0.3rem; }
  }
  /* Short phones: what is on you needs the room more than the last strip of the scene does. */
  @media (max-width: 860px) and (max-height: 760px) {
    .fight:not(.over) { padding-top: 0.3rem; }
    .fight:not(.over) > .top { top: -0.3rem; margin-top: 0; padding-block: 0.1rem; }
    .fight:not(.over) > :global(* + *) { margin-top: 0.3rem; }
    .fight:not(.over) .dock { gap: 0.25rem; padding-top: 0.15rem; padding-bottom: calc(0.45rem + env(safe-area-inset-bottom)); }
    .fight:not(.over) :is(.foe, .facts) { gap: 0.25rem; }
    .fight:not(.over) .actions .big, .fight:not(.over) .actions .guard { min-height: calc(2.8rem / var(--fs-scale)); }
    .fight:not(.over) .actions button { min-height: calc(2.5rem / var(--fs-scale)); padding-block: 0.25rem; }
    .fight:not(.party, .over, .carded) > :global(.stage) { --h: 118px; }
    .fight.carded:not(.over) > :global(.stage) { --h: 92px; }
    .fight:not(.over) > .side > :global(.blog) { flex-basis: 2.7rem; min-height: 2.7rem; }
    .fight.party:not(.over) > :global(.stage) { --h: 84px; }
    :global(html[data-text='xlarge']) .fight:not(.over) > :global(.stage) { --h: 60px; }
    /* A party needs its tiles and its buttons in sight: what is known of the foe shares one line that slides, and the log gives way first. */
    .fight.party:not(.over) .facts { display: flex; align-items: center; overflow-x: auto; scrollbar-width: none; margin-inline: -0.75rem; padding: 0 0.75rem; }
    .fight.party:not(.over) .facts > * { flex: none; overflow: visible; margin: 0; padding: 0; }
    .fight.party:not(.over) > .side > :global(.blog) { flex-basis: 1.7rem; min-height: 1.7rem; }
  }
  .range:empty { display: none; }
</style>
