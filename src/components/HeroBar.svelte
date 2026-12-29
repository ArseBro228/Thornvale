<script lang="ts">
  import type { Snippet } from 'svelte';
  import { holdFocus } from '../lib/modal';
  import { store } from '../lib/store';
  import { screen } from '../lib/screen.svelte';
  import { pvp } from '../lib/pvp.svelte';
  import { __t, U, fmtDur } from '../lib/i18n/index.svelte';
  import { line } from '../lib/line.svelte';
  import { game, heroHp, liveMana } from '../lib/game.svelte';
  import { className } from '../lib/types';
  import { legSeconds } from '../lib/nextstep.svelte';
  import DualMeter from './DualMeter.svelte';
  import Meter from './Meter.svelte';
  import ActivityWindow from './ActivityWindow.svelte';
  import NavIcon from './NavIcon.svelte';
  import HeroPortrait from './HeroPortrait.svelte';
  import { raceName, loadRaces } from '../lib/races.svelte';
  import { dishName } from '../lib/cooking.svelte';
  import { sideName, sides } from '../lib/sides.svelte';
  import { wars } from '../lib/guildwar.svelte';
  import { guildView } from '../lib/guild.svelte';
  import { myShip, waterName } from '../lib/ships.svelte';
  import { seaFight, seaWin } from '../lib/seabattle.svelte';
  import { longTime, rested, restText } from '../lib/homes.svelte';
  import { climeData, gloomBite, seasonOf, sky, wardLeft, weatherOf } from '../lib/clime.svelte';

  // v0.22.17: on phones (`phone`) the bar is the name, purse and pouch on one line, one tall health and mana bar
  // with the XP as a thin line under it, and one line for what you are doing. Guide, settings and admin are
  // tiles of the "More" sheet there.
  // v0.22.28: on phones the name block is a level badge (its ring is the XP) with the name and class under
  // each other; the purse is a coin and a number. Tapping the name (any device) opens a small hero card.
  let { phone = false, /** phones: folded while the screen under it is scrolled */ tucked = false, unsaved = false, onsettings, onnav, extra }: { phone?: boolean; tucked?: boolean; /** a guest hero: a red dot on Settings */ unsaved?: boolean; onsettings?: () => void; onnav?: (tab: 'hero' | 'perks') => void;
    /** v0.42.3: one more line beside them on a PC ("Save your hero") */ extra?: Snippet } = $props();

  let now = $state(Date.now());
  $effect(() => {
    const t = setInterval(() => (now = Date.now()), 1000);
    return () => clearInterval(t);
  });
  const me = $derived(game.me!);
  const hpNow = $derived(heroHp(now + game.clockSkewMs));
  // In a fight: that fight's mana. Outside: what the last fight left, slowly refilling.
  const fight = $derived(me.battle && me.battle.status === 'active' ? me.battle : null);
  const maxMana = $derived(fight ? (fight.max_mana ?? 0) : (me.max_mana ?? 0));
  const mana = $derived(fight ? (fight.mana ?? 0) : liveMana(now + game.clockSkewMs));
  // v0.6.5: what you are doing, visible from every tab.
  const c = $derived(me.character);
  const left = $derived(c.action_ends_at ? Math.max(0, Math.ceil((new Date(c.action_ends_at).getTime() - now - game.clockSkewMs) / 1000)) : 0);
  const fmt = (s: number) => fmtDur(s);
  const zoneName = (id: string | null) => game.zones.find((z) => z.id === id)?.name ?? '';
  // v0.13.0: the place you head for (a long road names the land), with the time left and a progress fill.
  const destName = $derived.by(() => {
    const z = game.zones.find((x) => x.id === c.action_zone);
    const here = game.zones.find((x) => x.id === c.location);
    if (z && here && z.region !== here.region) return game.regions.find((r) => r.id === z.region)?.name ?? z.name;
    return z?.name ?? '';
  });
  // v0.16.9: a journey over several roads gets a bar cut into one segment per road, each with its own
  // time, and the total left. The road you are on is timed by the server; the ones ahead are worked out
  // from the road lengths like the map does; the ones behind are remembered in this browser.
  const regionOf = (id: string | null | undefined) => game.zones.find((z) => z.id === id)?.region ?? null;
  const regionName = (id: string | null) => game.regions.find((r) => r.id === id)?.name ?? '';
  const roadSecs = (a: string | null, b: string) => {
    const r = game.roads.find((x) => (x.a === a && x.b === b) || (x.b === a && x.a === b));
    return Math.round(legSeconds(r?.seconds ?? 0, a ?? '', b));
  };
  type Leg = { to: string; secs: number };
  type Trip = { final: string; done: Leg[]; cur: string; curSecs: number };
  const tripKey = $derived(`tv-journey-${c.id}`);
  let trip = $state<Trip | null>(null);
  const onRoad = $derived(c.action === 'travel' || ((c.route?.length ?? 0) > 0 && c.action === 'fight'));
  $effect(() => {
    if (!onRoad) {
      if (!c.action && !(c.route?.length)) { trip = null; store.del(tripKey); }
      return;
    }
    if (c.action !== 'travel') return;
    const cur = regionOf(c.action_zone);
    const from = regionOf(c.location);
    if (!cur || cur === from) return;
    const final = c.route?.length ? c.route[c.route.length - 1] : cur;
    let t: Trip | null = trip;
    if (!t) t = store.json<typeof t>(tripKey, null);
    const legSecs = Math.round(span / 1000);
    if (!t || t.final !== final) t = { final, done: [], cur, curSecs: legSecs };
    else if (t.cur !== cur) t = { final, done: [...t.done, { to: t.cur, secs: t.curSecs }], cur, curSecs: legSecs };
    else t = { ...t, curSecs: Math.max(t.curSecs, legSecs) };
    // The roads behind must end where you stand now, or they belong to another trip.
    if (t.done.length && t.done[t.done.length - 1].to !== from) t = { ...t, done: [] };
    if (JSON.stringify(t) !== JSON.stringify(trip)) {
      trip = t;
      store.setJson(tripKey, t);
    }
  });
  type Seg = { to: string; name: string; secs: number; left: number; state: 'done' | 'now' | 'next' };
  const segs = $derived.by<Seg[] | null>(() => {
    if (c.action !== 'travel' || !trip) return null;
    const cur = regionOf(c.action_zone);
    if (cur !== trip.cur) return null;
    const ahead = c.route ?? [];
    const out: Seg[] = trip.done.map((l) => ({ to: l.to, name: regionName(l.to), secs: l.secs, left: 0, state: 'done' as const }));
    out.push({ to: cur, name: regionName(cur), secs: Math.max(trip.curSecs, left), left, state: 'now' });
    ahead.forEach((id, i) => {
      const s = roadSecs(i ? ahead[i - 1] : cur, id);
      out.push({ to: id, name: regionName(id), secs: s, left: s, state: 'next' });
    });
    return out.length > 1 ? out : null;
  });
  // v0.27.2: a walk inside a land over several stops shows the time to the last stop, not only to the next one.
  // The stops ahead are timed from the path lengths, scaled like the leg under way (mount, race, weather).
  const pathSecs = (a: string | null, b: string | null) => game.paths.find((x) => (x.a === a && x.b === b) || (x.b === a && x.a === b))?.seconds ?? 0;
  const walkAhead = $derived.by(() => {
    const stops = c.walk_route ?? [];
    if (c.action !== 'travel' || !stops.length) return 0;
    const base = pathSecs(c.location, c.action_zone);
    const ratio = base > 0 ? Math.max(0.2, Math.min(3, span / 1000 / base)) : 1;
    let s = 0;
    stops.forEach((id, i) => { s += Math.max(10, Math.round(pathSecs(i ? stops[i - 1] : c.action_zone, id) * ratio)); });
    return s;
  });
  // When this walk began (remembered per destination), for one progress fill over the whole walk.
  let walkFrom = $state<{ to: string; at: number } | null>(null);
  $effect(() => {
    const stops = c.walk_route ?? [];
    const to = c.action === 'travel' && stops.length ? stops[stops.length - 1] : null;
    if (!to) { walkFrom = null; return; }
    if (walkFrom?.to === to) return;
    const key = `tv-walk-${c.id}`;
    let w = store.json<{ to: string; at: number } | null>(key, null);
    if (!w || w.to !== to || !(w.at <= aStart)) w = { to, at: aStart || snow };
    walkFrom = w;
    store.setJson(key, w);
  });
  const tripLeft = $derived(segs ? segs.reduce((a, x) => a + x.left, 0) : 0);
  const segIdx = $derived(segs ? segs.findIndex((x) => x.state === 'now') : -1);

  // v0.16.1: one status line for every activity, on its own row so it never gets squeezed out:
  // what you do, a detail, the time left and a progress fill. Tap it to go to the Adventure tab.
  const snow = $derived(now + game.clockSkewMs);
  const aStart = $derived(c.action_started_at ? new Date(c.action_started_at).getTime() : 0);
  const aEnd = $derived(c.action_ends_at ? new Date(c.action_ends_at).getTime() : 0);
  const span = $derived(Math.max(1000, aEnd - aStart));
  const pctOf = (from: number, to: number) => Math.max(0, Math.min(100, ((snow - from) / Math.max(1, to - from)) * 100));
  type Kind = 'fight' | 'pvp' | 'travel' | 'walk' | 'gather' | 'craft' | 'group' | 'auto' | 'sail';
  type Status = { kind: Kind; icon: string; text: string; detail?: string; time?: string; pct?: number };
  const status = $derived.by<Status | null>(() => {
    if (me.battle?.status === 'active') return { kind: 'fight', icon: '⚔', text: `Fighting ${me.battle.monster_name}`, detail: `turn ${me.battle.turn}` };
    if (c.action === 'pvp') return pvp.fight?.siege ? { kind: 'pvp', icon: '⚔', text: `The battle for ${pvp.fight.siege.land}`, detail: `round ${Math.min(pvp.fight.round, pvp.fight.max_rounds)}` } : pvp.fight?.sea ? { kind: 'pvp', icon: '⚔', text: 'On the deck', detail: 'crew against crew' } : { kind: 'pvp', icon: '⚔', text: 'In the ring', detail: 'a live duel is running' };
    if (c.action === 'travel') {
      const more = c.route?.length ?? 0;
      const walks = c.walk_route?.length ?? 0;
      if (segs && left > 0)
        return { kind: 'travel', icon: '🧭', text: `Travelling to ${destName}`, detail: `road ${segIdx + 1} of ${segs.length} · journey to ${regionName(segs[segs.length - 1].to)}`, time: `${fmt(tripLeft)} in all` };
      if (walks && left > 0) {
        const total = left + walkAhead;
        const from = walkFrom?.at ?? aStart;
        return { kind: 'travel', icon: '🚶', text: `Walking to ${zoneName(c.walk_route![walks - 1])}`,
          detail: `next stop ${destName} in ${fmt(left)} · ${walks + 1} ${walks + 1 === 1 ? 'stop' : 'stops'} left`,
          time: `${fmt(total)} in all`, pct: pctOf(from, snow + total * 1000) };
      }
      if (left > 0 && regionOf(c.action_zone) === regionOf(c.location))
        return { kind: 'travel', icon: '🚶', text: `Walking to ${destName}`, time: fmt(left), pct: pctOf(aStart, aEnd) };
      return left > 0
        ? { kind: 'travel', icon: '🧭', text: `Travelling to ${destName}`,
            detail: more ? `then ${more} more ${more === 1 ? 'land' : 'lands'}` : undefined,
            time: fmt(left), pct: pctOf(aStart, aEnd) }
        : { kind: 'travel', icon: '🧭', text: `Arriving at ${destName}…`, pct: 100 };
    }
    // v0.37.2: at sea. The ship goes on from water to water; the detail says where the voyage ends.
    if (c.action === 'sail') {
      const b = seaFight.now;
      if (!c.action_ends_at && b && b.status !== 'over') return { kind: 'sail', icon: '⚔', text: `A battle at sea: ${b.foe.name}`, detail: `turn ${b.st.turn}` };
      const s = myShip(), last = s?.dock_at ? zoneName(s.dock_at) : s?.route.length ? waterName(s.route.at(-1)) : '';
      return { kind: 'sail', icon: '⛵', text: left > 0 ? `Sailing to ${destName}` : `Reaching ${destName}…`, detail: last && last !== destName ? `then on to ${last}` : undefined, time: left > 0 ? fmt(left) : undefined, pct: pctOf(aStart, aEnd) };
    }
    if (c.action === 'gather') {
      const run = c.gather_run;
      const found = run && !run.ended ? Object.values(run.res ?? {}).reduce((x, y) => x + y, 0) : 0;
      const place = zoneName(c.location);
      // Between syncs an Auto-Gather run keeps cycling, so the countdown loops with it.
      const loops = !!(c.gather_auto || c.gather_left);
      const l = !aEnd ? 0 : snow <= aEnd || !loops ? Math.max(0, Math.ceil((aEnd - snow) / 1000)) : Math.ceil((span - ((snow - aEnd) % span)) / 1000);
      return {
        kind: 'gather', icon: '⛏', text: place ? (c.gather_auto ? `Auto-gathering at ${place}` : `Gathering at ${place}`) : c.gather_auto ? __t('Auto-gathering') : __t('Gathering'),
        detail: [c.gather_auto ? '' : c.gather_left ? `${c.gather_left} more after this` : '', found ? __t('{0} found', [found.toLocaleString()]) : ''].filter(Boolean).join(' · ') || undefined,
        time: fmt(l), pct: Math.max(0, Math.min(100, 100 - ((l * 1000) / span) * 100)),
      };
    }
    if (c.action === 'craft') {
      const j = c.craft_job;
      const done = j ? Math.min(j.n, Math.floor((snow - aStart) / 1000 / Math.max(1, j.secs))) : 0;
      if (j?.cook) return { kind: 'craft', icon: '🍲', text: `Cooking ${dishName(j)}`, detail: `pot ${Math.min(j.n, done + 1)} of ${j.n}`, time: left > 0 ? fmt(left) : 'finishing…', pct: pctOf(aStart, aEnd) };  // v0.31.9
      return { kind: 'craft', icon: '⚒', text: `Crafting ${j?.name ?? ''}`.trim(), detail: j ? `piece ${Math.min(j.n, done + 1)} of ${j.n}` : undefined, time: left > 0 ? fmt(left) : 'finishing…', pct: pctOf(aStart, aEnd) };
    }
    if (c.action === 'walk') return { kind: 'walk', icon: '🚶', text: 'Walking across town', time: U(left, 's'), pct: pctOf(aStart, aEnd) };
    if (c.action === 'group') {
      const run = game.party?.auto?.run;
      const m = run?.monster_name;
      if (aStart > snow) return { kind: 'group', icon: '⚔', text: `Group Auto-Battle · fighting${m ? ` ${m}` : ''}`, time: fmt(Math.ceil((aStart - snow) / 1000)) };   // v0.22.24
      return left > 0
        ? { kind: 'group', icon: '👥', text: `Group Auto-Battle${m ? ` · ${m}` : ''}`, detail: run ? `${run.won}/${run.fights} won` : undefined, time: fmt(left), pct: pctOf(aStart, aEnd) }
        : { kind: 'group', icon: '👥', text: `Group Auto-Battle${m ? ` · ${m}` : ''}`, detail: 'next fight…' };
    }
    if (c.auto_monster) {
      const m = game.monsters.find((x) => x.id === c.auto_monster)?.name;
      // v0.22.24: fights take time; the next search starts when the fight is over.
      if (c.action === 'hunt' && aStart > snow)
        return { kind: 'auto', icon: '⚔', text: `Auto-Battle · fighting${m ? ` ${m}` : ''}`, time: fmt(Math.ceil((aStart - snow) / 1000)) };
      return c.action === 'hunt' && left > 0
        ? { kind: 'auto', icon: '⟳', text: 'Auto-Battle · resting', detail: m ? `next: ${m}` : undefined, time: fmt(left), pct: pctOf(aStart, aEnd) }
        : { kind: 'auto', icon: '⟳', text: `Auto-Battle${m ? ` · ${m}` : ''}`, detail: c.action === 'hunt' ? 'next fight…' : undefined };
    }
    return null;
  });
  // v0.33.3: the war badge: the next thing our guild's wars are counting down to. Tap it for the Guild tab; a siege opens its land.
  const warBadge = $derived.by<{ icon: string; text: string; title: string; land?: string } | null>(() => {
    const w = wars.data;
    if (!w) return null;
    const secs = (iso: string) => Math.max(0, Math.ceil((new Date(iso).getTime() - snow) / 1000));
    const live = (w.sieges ?? []).find((x) => x.live);
    if (live) return { land: live.region, icon: '⚔', text: `Battle for ${live.land}`, title: 'The battle for the land is being fought' };
    const sg = [...(w.sieges ?? [])].sort((a, b) => a.ends_at.localeCompare(b.ends_at))[0];
    if (sg) return { land: sg.region, icon: '🏹', text: `Siege of ${sg.land} ${fmt(secs(sg.ends_at))}`, title: sg.attacking ? 'Our side besieges this land: the battle begins when the countdown ends' : 'Our side defends this land: the battle begins when the countdown ends' };
    const mob = (w.wars ?? []).filter((x) => x.status === 'mobilising').sort((a, b) => a.opens_at.localeCompare(b.opens_at))[0];
    if (mob) return { icon: '⚑', text: `Mobilising ${fmt(secs(mob.opens_at))}`, title: 'A war of our guild opens when the countdown ends' };
    if ((w.wars ?? []).some((x) => x.status === 'open')) return { icon: '⚔', text: 'At war', title: 'Our guild is at war' };
    return null;
  });
  // A siege stands on the map, where it can be seen and joined; a war between guilds on the Diplomacy tab of the Guild page.
  const openWar = () => {
    const land = warBadge?.land;
    if (land) { game.mapLand = land; game.mapOpen = true; game.wantTab = 'adventure'; return; }
    guildView.tab = 'diplomacy';
    game.wantTab = 'guild';
  };

  // Things that quietly block you, as small warnings beside your name.
  const resUsed = $derived(Object.values(me.resources ?? {}).reduce((x, y) => x + y, 0));
  const loanLeft = $derived(me.bank?.due && !me.bank.late ? Math.max(0, (new Date(me.bank.due).getTime() - snow) / 1000) : null);
  const openWarn = (view: string) => { if (!view) { cardOpen = true; return; } game.wantTab = 'hero'; game.heroView = view as typeof game.heroView; };
  const warns = $derived([
    ...(me.bag && me.bag.used >= me.bag.capacity ? [{ icon: '🎒', text: 'Bag full', title: 'Your bag is full: sell, dismantle or store something. Tap to open your bag.', view: 'gear' }] : []),
    ...(me.res_cap && resUsed >= me.res_cap ? [{ icon: '📦', text: 'Resources full', title: 'Your Resource Bag is full: gathering stops until you craft, sell or carry more. Tap to open it.', view: 'materials' }] : []),
    // v0.37.5: a loan that is overdue, or due within a day. Tapping it opens the hero card, where the sum stands.
    ...(me.bank?.late ? [{ icon: '🏦', text: 'Overdue debt', title: 'Your loan at the bank is overdue: the bank keeps half of all gold you get until it is paid.', view: '' }]
      : loanLeft !== null && loanLeft < 86400 ? [{ icon: '🏦', text: 'Loan due today', title: 'Your loan at the bank is due within a day. On that day the bank takes the gold from your account.', view: '' }] : []),
  ]);
  // v0.40.3: on a narrow phone a full bag and a full resource bag are one sign: two of them left "U…" of the name.
  const signs = $derived.by(() => {
    const full = warns.filter((w) => w.view);
    return screen.tight && full.length > 1 ? [{ ...full[0], text: full.map((w) => w.text).join(', '), title: full.map((w) => w.title).join('\n') }, ...warns.filter((w) => !w.view)] : warns;
  });
  // v0.14.9: offline auto-combat still being replayed in the background.
  const replayPct = $derived(game.catchup ? Math.max(1, Math.min(99, Math.round((1 - game.catchup.behind / Math.max(1, game.catchup.total)) * 100))) : 0);
  const replayLeft = $derived(game.catchup ? fmtDur(Math.ceil(game.catchup.behind / 60000) * 60) : '');
  // v0.18.2: tapping the status line opens the window of that process. A fight and the ring are windows
  // already: the fight comes back if it was hidden, and the ring is always on screen.
  type WinKind = 'travel' | 'walk' | 'gather' | 'craft' | 'group' | 'auto' | 'catchup';
  let winKind = $state<WinKind | null>(null);
  $effect(() => { if (!game.activityOpen) winKind = null; });
  function openStatus() {
    if (!status) return;
    if (status.kind === 'fight') { game.wantTab = 'adventure'; game.fightShow++; return; }
    if (status.kind === 'pvp') return;
    if (status.kind === 'sail') { if (!c.action_ends_at) { seaWin.hidden = false; return; } game.wantTab = 'adventure'; game.mapHere = 1; return; }
    winKind = status.kind;
    game.activityOpen = true;
  }
  function openReplay() { winKind = 'catchup'; game.activityOpen = true; }
  function closeWin() { game.activityOpen = false; }
  const statusTitle = $derived(
    !status ? '' : status.kind === 'fight' ? 'Back to the fight' : status.kind === 'pvp' ? 'The fight is on screen' : status.kind === 'sail' ? (seaFight.now && seaFight.now.status !== 'over' ? 'Back to the battle' : 'Open the sea chart') : 'Open: progress, details and what you can do',
  );
  // v0.22.28: the hero card under the name.
  let cardOpen = $state(false);
  // v0.36.5: a sleep in your own bed. Read when the card opens; the minute is close enough.
  const rest = $derived(cardOpen ? rested() : { pct: 0, work: 0, fight: 0, secs: 0 });
  const xpPct = $derived(Math.max(0, Math.min(100, (c.xp / Math.max(1, me.xp_to_next)) * 100)));
  const ladderLine = $derived([game.roles.find((r) => r.id === c.role)?.name, game.subclasses.find((x) => x.id === c.subclass)?.name].filter(Boolean).join(' · '));
  function go(tab: 'hero' | 'perks') { cardOpen = false; onnav?.(tab); }
  function goSettings() { cardOpen = false; onsettings?.(); }
  $effect(() => {
    if (!cardOpen) return;
    loadRaces();
  });
  // v0.27.1: the sky chip (night or day, season, weather) and the warning when the night or the gloom is on you.
  const cl = $derived(sky());
  const skyIcons = $derived(cl ? `${cl.night ? '🌙' : '☀'}${cl.weather && cl.weather !== 'clear' ? weatherOf(cl.weather).icon : ''}` : '');
  // v0.30.6: on phones one sky icon: the weather when it is not clear, else the sun or the moon (night also tints the button).
  const skyIcon = $derived(cl ? (cl.weather && cl.weather !== 'clear' ? weatherOf(cl.weather).icon : cl.night ? '🌙' : '☀') : '');
  const skyTitle = $derived(cl ? `${cl.night ? __t('Night') : __t('Day')} · ${seasonOf(cl.season).name()} · ${weatherOf(cl.weather).name()}` : '');
  const ward = $derived(wardLeft(snow));
  const bite = $derived(fight || ward > 0 ? 0 : gloomBite(hpNow.max));
  const dark = $derived.by<{ icon: string; text: string; detail: string } | null>(() => {
    if (!cl || fight) return null;
    if (ward > 0 && (cl.tick ?? 0) > 0) return { icon: '🛡', text: __t('Warded: the gloom takes nothing'), detail: __t('{0} left', [fmtDur(ward)]) };
    if (bite > 0) return { icon: '🌑', text: __t('The gloom: −{0} HP every 5 s', [bite.toLocaleString()]),
      detail: (cl.regen ?? 1) <= 0 ? __t('no natural healing') : cl.pitched ? (cl.sit_camp ? __t('the camp fire holds it back') : __t('your camp holds it back')) : cl.camp ? __t('your fire holds it back') : __t('slow healing') };
    if (cl.aggro) return { icon: '🌙', text: __t('Night: the monsters here hunt you'), detail: __t('do not stand idle') };
    return null;
  });
  /** 1,234 below 100k, then 123k and 1.2M, so a rich purse fits a phone. */
  const goldText = $derived(
    c.gold < 100_000 ? c.gold.toLocaleString() : c.gold < 1_000_000 ? `${Math.floor(c.gold / 1000)}k` : `${(c.gold / 1_000_000).toFixed(1)}M`,
  );
  // v0.30.5: Royal Reputation, the second currency: the hero's own kingdom's, with every kingdom's in the tooltip.
  const repN = $derived(c.side ? (me.reps?.[c.side] ?? 0) : 0);
  const repText = $derived(repN < 100_000 ? repN.toLocaleString() : `${Math.floor(repN / 1000)}k`);
  const repTitle = $derived.by(() => {
    if (!sides.loaded) return undefined;   // the kingdoms have no names yet
    const all = Object.entries(me.reps ?? {}).filter(([, n]) => n > 0);
    const head = c.side ? __t('Royal Reputation with {0}: {1}', [sideName(c.side), repN.toLocaleString()]) : __t('Royal Reputation: earned at the Royal Court in a kingdom capital');
    const rest = all.filter(([s]) => s !== c.side).map(([s, n]) => `${sideName(s)}: ${n.toLocaleString()}`);
    return rest.length ? `${head}\n${rest.join('\n')}` : head;
  });
</script>

{#snippet lines()}
  <div class="lines" class:both={!!status && !!game.catchup}>
  {#if status}
    <button class="status small" class:timed={status.pct != null} style="--p:{status.pct ?? 0}%" onclick={openStatus} title={statusTitle} aria-haspopup={status.kind === 'fight' || status.kind === 'pvp' ? undefined : 'dialog'} aria-live="off">
      <span>{status.icon}</span><span class="st"><strong>{status.text}</strong>{#if status.detail}<span class="muted">{' '}· {status.detail}</span>{/if}</span>{#if status.time}<span class="tm">{status.time}</span>{/if}{#if status.kind !== 'pvp'}<span class="open" aria-hidden="true">›</span>{/if}
    </button>
  {/if}
  {#if segs && status}
    <div class="legs small" role="group" aria-label="Journey: {segs.length} roads, {fmt(tripLeft)} left in all">
      {#each segs as g, i (i)}
        {@const fill = g.state === 'done' ? 100 : g.state === 'now' ? Math.max(0, Math.min(100, 100 - (g.left / Math.max(1, g.secs)) * 100)) : 0}
        <div class="leg {g.state}" style="flex-grow:{Math.max(1, g.secs)};--p:{fill}%" title="Road {i + 1}: to {g.name} · {g.state === 'done' ? 'done' : g.state === 'now' ? `${fmt(g.left)} left` : `about ${fmt(g.secs)}`}">
          <span class="ln">{i + 1}. {g.name}</span>
          <span class="lt">{g.state === 'done' ? '✓' : g.state === 'now' ? fmt(g.left) : fmt(g.secs)}</span>
        </div>
      {/each}
    </div>
  {/if}
  {#if dark}
    <div class="darkrow">
      <button class="dark small" class:bite={bite > 0} onclick={() => (climeData.open = true)} title="The sky: clock, season, weather, hearths and the dark" aria-haspopup="dialog">
        <span>{dark.icon}</span><span class="st"><strong>{dark.text}</strong><span class="muted">{' '}· {dark.detail}</span></span><span class="open" aria-hidden="true">›</span>
      </button>
      {#if bite > 0}<button class="tend small" onclick={() => (game.pouchOpen = true)} title="Use medicine, potions and healing skills outside a fight">🩹 Tend</button>{/if}
    </div>
  {/if}
  {#if game.catchup}
    <button class="replay small" style="--p:{replayPct}%" onclick={openReplay} title="What is this?" aria-haspopup="dialog">
      <span class="rt">⏳ Replaying the fights from while you were away</span>
      {#if phone && status}<span class="rp">⏳ {replayPct}%</span>{:else}<span class="rp">{replayPct}% · {replayLeft} left</span>{/if}
    </button>
  {/if}
  {#if !phone}{@render extra?.()}{/if}
  </div>
{/snippet}

<div class="bar-wrap" class:phone class:tucked>
  {#if phone}
  <div class="ptop">
    <button class="me" onclick={() => (cardOpen = !cardOpen)} aria-expanded={cardOpen} aria-haspopup="dialog" title="Hero">
      <span class="lvl" style="--x:{xpPct}%" title="XP {c.xp.toLocaleString()} / {me.xp_to_next.toLocaleString()}"><b>{c.level}</b></span>
      <span class="id">
        <span class="nm" class:long={c.name.length > 8}><strong>{c.name}</strong><span class="chev" aria-hidden="true">▾</span></span>
        <span class="cl">{className(c.class)}</span>
      </span>
    </button>
    <span class="pright">
      <span class="purse">
        <span class="coin" title="{c.gold.toLocaleString()} gold"><i aria-hidden="true"></i>{goldText}</span>
        <span class="rep" title={repTitle}><b aria-hidden="true">👑</b>{repText}</span>
      </span>
      <span class="tools">
        {#if line.off}<span class="pwarn off" role="status" title="No connection to the server. The game goes on by itself when it is back." aria-label="Offline">⚡</span>{/if}
        {#if warBadge}<button class="pwarn pwar" title={`${warBadge.text}. ${warBadge.title}`} aria-label={warBadge.text} onclick={openWar}>{warBadge.icon}<i></i></button>{/if}
        {#each signs as w (w.icon)}<button class="pwarn" title={w.title} aria-label={w.text} onclick={() => openWarn(w.view)}>{w.icon}<i></i></button>{/each}
        {#if cl}<button class="psky" class:night={cl.night} onclick={() => (climeData.open = true)} title={skyTitle} aria-label={skyTitle}>{skyIcon}</button>{/if}
        <button class="pouch" onclick={() => (game.pouchOpen = true)} title="Consumables you carry (key P)" aria-label="Consumables"><NavIcon name="pouch" size={19} /></button>
      </span>
    </span>
  </div>
  {:else}
  <div class="spread">
    <span class="who">
      <button class="dname" onclick={() => (cardOpen = !cardOpen)} aria-expanded={cardOpen} aria-haspopup="dialog" title="Hero"><strong>{c.name}</strong></button>
      <span class="muted small">Lv {c.level} {className(c.class)}</span>
      {#if line.off}<span class="offl small" role="status" title="No connection to the server. The game goes on by itself when it is back.">⚡ Offline</span>{/if}
      {#if warBadge}<button class="warn small" title={warBadge.title} onclick={openWar}>{warBadge.icon} {warBadge.text}</button>{/if}
      {#each warns as w (w.icon)}<button class="warn small" title={w.title} onclick={() => openWarn(w.view)}>{w.icon} {w.text}</button>{/each}
      {#if cl}<button class="sky small" class:night={cl.night} onclick={() => (climeData.open = true)} title="The sky: clock, season, weather, hearths and the dark">{skyIcons} <span class="skyt">{skyTitle}</span></button>{/if}
    </span>
    {@render lines()}
    <span class="right">
      <span class="gold" title="{c.gold.toLocaleString()} gold">{goldText} gold</span>
      <span class="rep" title={repTitle}><b aria-hidden="true">👑</b>{repText}<span class="lbl">{' '}{__t('reputation')}</span></span>
    </span>
  </div>
  {/if}
  {#if cardOpen}
    <div class="card-back" role="presentation" onclick={() => (cardOpen = false)}></div>
    <div class="card" role="dialog" aria-label={c.name} tabindex="-1" {@attach holdFocus} onkeydown={(e) => e.key === 'Escape' && (cardOpen = false)}>
      <div class="ch">
        <HeroPortrait {c} size={64} />
        <span class="lvl big" style="--x:{xpPct}%"><b>{c.level}</b></span>
        <span class="id">
          <strong class="cn">{c.name}</strong>
          <span class="muted">{#if c.race}{raceName(c.race)}{" "}{/if}{className(c.class)}</span>
          {#if ladderLine}<span class="muted small">{ladderLine}</span>{/if}
        </span>
      </div>
      <HeroPortrait {c} pick />
      <div class="xp">
        <span class="muted small">XP {c.xp.toLocaleString()} / {me.xp_to_next.toLocaleString()}</span>
        <Meter value={c.xp} max={me.xp_to_next} kind="xp" size="xs" text={false} floaters={false} />
      </div>
      <div class="facts">
        <span class="coin"><i aria-hidden="true"></i>{c.gold.toLocaleString()} gold</span>
        {#if me.bank}<span class="small">🏦 In the bank: {me.bank.gold.toLocaleString()} gold</span>{#if me.bank.owed}<span class="small" class:bad={me.bank.late}>{me.bank.late ? __t('Overdue debt at the bank: {0} gold', [me.bank.owed.toLocaleString()]) : __t('Loan to pay back: {0} gold, {1} left', [me.bank.owed.toLocaleString(), longTime(loanLeft ?? 0)])}</span>{/if}{/if}
        <span class="rep" title={repTitle}><b aria-hidden="true">👑</b>{repN.toLocaleString()} {__t('Royal Reputation')}</span>
        {#if rest.secs > 0}<span class="good small" title="From sleeping in your own bed: more XP from fights, gathering and crafting">🛏 Rested: {restText(rest)}, {fmtDur(Math.ceil(rest.secs / 60) * 60)} left</span>{/if}
        {#each warns as w (w.icon)}<span class="warn small">{w.icon} {w.text}</span>{/each}
      </div>
      <div class="go">
        <button onclick={() => go('hero')}><NavIcon name="hero" size={22} /><span>Hero</span></button>
        <button onclick={() => go('perks')}><NavIcon name="skills" size={22} /><span>Skills</span></button>
        <button onclick={goSettings}><NavIcon name="settings" size={22} /><span>Settings</span>{#if unsaved}<span class="alert"></span>{/if}</button>
      </div>
    </div>
  {/if}
  {#if phone}{@render lines()}{/if}
  {#if game.activityOpen && winKind}
    <ActivityWindow kind={winKind} head={status && status.kind === winKind ? status : null} segs={winKind === 'travel' ? segs : null} {tripLeft}
      replay={game.catchup ? { pct: replayPct, left: replayLeft } : null} onclose={closeWin} />
  {/if}
  <!-- v0.12.1: labels sit inside the bars; out of a fight the bars are slimmer (the fight has its own). -->
  {#if phone}
    <div class="pmeters">
      <DualMeter hp={hpNow.hp} maxHp={hpNow.max} {mana} {maxMana} label="HP" floaters={false} size="lg" />
    </div>
  {:else}
  <div class="meters" class:slim={!fight}>
    <DualMeter hp={hpNow.hp} maxHp={hpNow.max} {mana} {maxMana} label="HP" floaters={false} size={fight ? 'md' : 'xs'} />
    <Meter value={me.character.xp} max={me.xp_to_next} kind="xp" label="XP" size={fight ? 'md' : 'xs'} />
  </div>
  {/if}
</div>

<style>
  .bar-wrap { padding: 0.6rem 1rem; background: var(--panel); border-bottom: 1px solid var(--line); }
  .meters { display: grid; grid-template-columns: 3fr 2fr; gap: 0.75rem; margin-top: 0.35rem; }
  .meters.slim { margin-top: 0.25rem; gap: 0.5rem; }
  @media (max-width: 480px) { .meters { grid-template-columns: 1fr; gap: 0.3rem; } .meters.slim { grid-template-columns: 3fr 2fr; gap: 0.35rem; } }
  .gold { color: var(--accent); white-space: nowrap; }
  .who { display: flex; align-items: baseline; gap: 0.5rem; flex-wrap: wrap; min-width: 0; }
  /* v0.16.1: the status line has a row of its own, the same for every activity. */
  .status { display: flex; align-items: center; gap: 0.45rem; width: 100%; min-height: 0; margin-top: 0.3rem; padding: 0.2rem 0.65rem; border-radius: 8px; font-size: 0.8rem; text-align: left;
    border-color: color-mix(in srgb, var(--accent) 50%, var(--line)); background: var(--panel-2); color: var(--text); }
  .status.timed { background: linear-gradient(to right, color-mix(in srgb, var(--accent) 30%, var(--panel-2)) var(--p), var(--panel-2) var(--p)); }
  .status .st { flex: 1; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; min-width: 0; }
  .status .st strong { color: var(--accent); font-weight: 600; }
  .status .tm { flex: none; font-variant-numeric: tabular-nums; color: var(--text); }
  .status .open { flex: none; color: var(--accent); font-size: 1rem; line-height: 1; margin-left: 0.1rem; }
  .status:hover { border-color: var(--accent); }
  button.warn { min-height: 0; background: transparent; font: inherit; cursor: pointer; }
  button.warn:hover { background: color-mix(in srgb, var(--bad) 15%, transparent); }
  .warn { color: var(--bad-text); border: 1px solid color-mix(in srgb, var(--bad) 55%, var(--line)); border-radius: 999px; padding: 0 0.45rem; white-space: nowrap; }
  @media (max-width: 480px) { .who { gap: 0.1rem 0.4rem; } }
  .right { display: flex; align-items: center; gap: 0.6rem; }
  .lbl { margin-left: 0.3em; }
  @media (max-width: 400px) { .right { gap: 0.35rem; } .gold { font-size: 0.85rem; } .lbl { display: none; } }
  .right { flex: none; }
  button.replay { width: 100%; min-height: 0; font: inherit; text-align: left; cursor: pointer; }
  .replay { display: flex; justify-content: space-between; gap: 0.6rem; margin-top: 0.3rem; padding: 0.15rem 0.6rem; border: 1px solid color-mix(in srgb, var(--accent) 50%, var(--line));
    border-radius: 999px; color: var(--accent); background: linear-gradient(to right, color-mix(in srgb, var(--accent) 28%, transparent) var(--p), transparent var(--p)); }
  .replay .rt { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; min-width: 0; }
  .replay .rp { flex: none; color: var(--text); font-variant-numeric: tabular-nums; }
  /* v0.16.9: one segment per road of a long journey, as wide as its time. */
  .legs { display: flex; gap: 3px; margin-top: 0.25rem; }
  .leg { flex: 1 1 0; min-width: 2.2rem; display: flex; justify-content: space-between; align-items: center; gap: 0.3rem; padding: 0.05rem 0.4rem;
    border: 1px solid var(--line); border-radius: 6px; font-size: max(0.72rem, var(--fs-min)); overflow: hidden; white-space: nowrap;
    background: linear-gradient(to right, color-mix(in srgb, var(--accent) 30%, var(--panel-2)) var(--p), var(--panel-2) var(--p)); }
  .leg .ln { overflow: hidden; text-overflow: ellipsis; min-width: 0; color: var(--muted); }
  .leg .lt { flex: none; font-variant-numeric: tabular-nums; }
  .leg.done { opacity: 0.6; }
  .leg.done .lt { color: var(--good, #6a6); }
  .leg.now { border-color: color-mix(in srgb, var(--accent) 70%, var(--line)); }
  .leg.now .ln { color: var(--accent); }
  .leg.next .lt { color: var(--muted); }
  @media (max-width: 480px) { .leg .ln { display: none; } .leg { justify-content: center; } }
  /* v0.27.1: the sky chip and the night / gloom warning */
  .darkrow { display: flex; gap: 0.35rem; align-items: stretch; width: 100%; margin-top: 0.3rem; }
  .darkrow .dark { margin-top: 0; flex: 1; min-width: 0; }
  .tend { flex: none; min-height: 0; padding: 0.2rem 0.6rem; border-radius: 8px; white-space: nowrap; }
  .phone .darkrow { flex: 1 0 100%; order: 4; margin-top: 0; }
  .phone .tend { min-height: 2.2rem; border-radius: 10px; }
  .sky { min-height: var(--h-1); padding: 0 0.6rem; border-radius: 999px; font: inherit; font-size: 0.8rem; white-space: nowrap; max-width: 100%; overflow: hidden; text-overflow: ellipsis;
    background: transparent; color: var(--muted); border: 1px solid var(--line); cursor: pointer; }
  .sky.night { color: #aab8f0; border-color: color-mix(in srgb, #7f93e6 55%, var(--line)); }
  .sky:hover { border-color: var(--accent); }
  @media (max-width: 700px) { .skyt { display: none; } }
  .dark { display: flex; align-items: center; gap: 0.45rem; width: 100%; min-height: 0; margin-top: 0.3rem; padding: 0.2rem 0.65rem; border-radius: 8px; font-size: 0.8rem; text-align: left;
    border-color: color-mix(in srgb, #7f93e6 55%, var(--line)); background: color-mix(in srgb, #7f93e6 12%, var(--panel-2)); color: var(--text); }
  .dark.bite { border-color: color-mix(in srgb, var(--bad) 60%, var(--line)); background: color-mix(in srgb, var(--bad) 12%, var(--panel-2)); }
  .dark .st { flex: 1; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; min-width: 0; }
  .dark .st strong { font-weight: 600; color: #aab8f0; }
  .dark.bite .st strong { color: #ee8f7c; }
  .dark .open { flex: none; color: var(--accent); font-size: 1rem; line-height: 1; }
  .phone .dark { flex: 1 0 100%; order: 4; margin-top: 0; min-height: 2.2rem; font-size: 0.875rem; border-radius: 10px; }
  /* v0.27.8: inside the row with Tend the warning shrinks to fit (it was a full row wide and pushed the page past the screen edge). */
  .phone .darkrow .dark { flex: 1 1 0; min-width: 0; }
  /* v0.42.3: on a PC all of it stands between the name and the purse, in a line that is always there: when a road, a fight or the night begins, the page
     under it stays where it is. What gets narrow is cut with an ellipsis; its window says all of it. */
  .bar-wrap:not(.phone) .lines { display: flex; flex: 1 1 0; justify-content: center; align-items: center; gap: var(--s-1); min-width: 0; height: 1.75rem; overflow: clip; overflow-clip-margin: 4px; }
  .bar-wrap:not(.phone) .lines > * { flex: 0 1 auto; width: auto; min-width: 5rem; height: 1.75rem; margin-top: 0; }
  .bar-wrap:not(.phone) .lines > .legs { flex: 0 1 18rem; }
  /* The night's warning keeps words beside "Tend". Where the line is short and has a road, a fight or the night to show, the guest's
     reminder stands aside (Settings keeps its red dot); where a sign stands by the name, the sky says its hour and weather by the icons. */
  .bar-wrap:not(.phone) .lines { container: lines / inline-size; }
  .bar-wrap:not(.phone) .lines > .darkrow { min-width: 10rem; }
  @container lines (max-width: 34rem) {
    .lines:has(> .status, > .darkrow, > .replay) > :global(.save) { display: none; }
  }
  /* (.bar-wrap here too: these go over the rules of the line above.) */
  @container lines (max-width: 22rem) {
    .bar-wrap:not(.phone) .lines:has(> .darkrow) > .status { min-width: max-content; }
    .lines:has(> .darkrow) > .status :is(.st, .open) { display: none; }
  }
  @media (max-width: 1500px) { .bar-wrap:not(.phone) .who:has(> .warn) .skyt { display: none; } }
  /* the offer to install the game, which is a card on a phone */
  .bar-wrap:not(.phone) .lines > :global(.hint) { flex: 0 9 auto; flex-wrap: nowrap; min-width: 0; max-width: 34rem; margin: 0; padding: 0 0.4rem 0 0.65rem; font-size: var(--fs-2); }
  .lines > :global(.hint .txt) { flex: 0 1 auto; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .lines > :global(.hint .btns button) { min-height: 0; padding: 0 0.6rem; line-height: 1.4rem; white-space: nowrap; }
  .bar-wrap:not(.phone) .leg .ln { display: none; }
  .bar-wrap:not(.phone) .leg { justify-content: center; }
  .bar-wrap:not(.phone) .who { flex: 0 0 auto; max-width: 60%; }
  @media (max-width: 1100px) {
    .bar-wrap:not(.phone) .spread { flex-wrap: wrap; row-gap: var(--s-1); }
    .bar-wrap:not(.phone) .lines { order: 3; flex: 1 0 100%; }
    .bar-wrap:not(.phone) .who { flex: 1 1 0; max-width: none; }
  }
  /* v0.22.17: the phone bar */
  .phone.bar-wrap { padding: 0.45rem 0.7rem 0.5rem; }
  /* v0.22.28: the phone top row: level badge with the XP as its ring, name over class, coin purse, pouch. */
  .bar-wrap { position: relative; }
  .ptop { display: flex; align-items: center; gap: 0.5rem; min-width: 0; }
  .me { all: unset; display: flex; align-items: center; gap: 0.55rem; flex: 1 1 auto; min-width: 0; cursor: pointer; border-radius: 10px; padding: 0.1rem 0.3rem 0.1rem 0; }
  .me:focus-visible { outline: 2px solid var(--accent); outline-offset: 2px; }
  .lvl { --x: 0%; flex: none; display: grid; place-items: center; width: 2.5rem; height: 2.5rem; border-radius: 50%;
    background: radial-gradient(closest-side, var(--panel-2) 76%, transparent 78% 100%), conic-gradient(#e0b95a var(--x), color-mix(in srgb, var(--accent) 22%, #1a1814) 0);
    font-variant-numeric: tabular-nums; }
  .lvl b { font-size: 1rem; color: var(--accent); font-weight: 700; line-height: 1; }
  .lvl.big { width: 3.2rem; height: 3.2rem; }
  .lvl.big b { font-size: 1.25rem; }
  .id { display: flex; flex-direction: column; min-width: 0; line-height: 1.2; }
  .nm { display: flex; align-items: baseline; gap: 0.3rem; min-width: 0; }
  .nm strong { font-family: var(--font-title); font-size: 1.1rem; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; min-width: 0; }
  .chev { flex: none; font-size: 0.75rem; color: var(--accent); }
  .cl { font-size: max(0.8rem, var(--fs-min)); color: var(--muted); overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  /* v0.30.6: purse = gold over reputation; warnings, sky and pouch sit in one joined group, so the name keeps its room. */
  .pright { flex: none; display: flex; align-items: center; gap: 0.5rem; }
  .purse { display: flex; flex-direction: column; align-items: flex-end; gap: 0.05rem; line-height: 1.15; font-size: 0.95rem; }
  .purse .rep { font-size: max(0.8rem, var(--fs-min)); }
  .rep { display: inline-flex; align-items: center; gap: 0.25rem; color: #c9b7ff; font-weight: 600; font-variant-numeric: tabular-nums; white-space: nowrap; }
  .rep b { font-size: 0.85em; font-weight: normal; }
  .coin { display: inline-flex; align-items: center; gap: 0.35rem; color: var(--accent); font-weight: 600; font-variant-numeric: tabular-nums; white-space: nowrap; }
  .coin i { width: 0.85em; height: 0.85em; border-radius: 50%; background: radial-gradient(circle at 35% 35%, #f6dc8a, #c8962e 60%, #8a6418); box-shadow: inset 0 0 0 1px #6b4c10; }
  .tools { display: flex; align-items: stretch; border: 1px solid var(--line); border-radius: 12px; background: var(--panel-2); overflow: hidden; }
  .tools > button { all: unset; box-sizing: border-box; position: relative; display: grid; place-items: center; width: var(--h-3); height: var(--h-3); cursor: pointer; font-size: 1rem; line-height: 1; }
  .tools > button + button { border-left: 1px solid var(--line); }
  .tools > button:focus-visible { outline: 2px solid var(--accent); outline-offset: -2px; }
  .pouch { color: var(--accent); }
  .psky.night { background: color-mix(in srgb, #7f93e6 18%, transparent); }
  .pwarn { background: color-mix(in srgb, var(--bad) 18%, transparent); }
  .pwarn.off { display: inline-grid; place-items: center; }
  .offl { color: var(--bad-text); white-space: nowrap; }
  .pwarn i { position: absolute; top: 4px; right: 4px; width: 7px; height: 7px; border-radius: 50%; background: var(--bad); }
  /* the hero card */
  .dname { all: unset; cursor: pointer; border-bottom: 1px dotted color-mix(in srgb, var(--accent) 60%, transparent); }
  .dname:hover strong { color: var(--accent); }
  .dname:focus-visible { outline: 2px solid var(--accent); outline-offset: 2px; }
  /* v0.22.30: above the phone tab bar (22), below modals (24-25), so a tab cannot change under an open card. */
  .card-back { position: fixed; inset: 0; z-index: 23; background: rgba(0, 0, 0, 0.35); }
  .card { position: absolute; z-index: 23; top: calc(100% - 0.4rem); left: 0.6rem; width: min(22rem, calc(100vw - 1.2rem)); box-sizing: border-box;
    display: flex; flex-direction: column; gap: 0.6rem; padding: 0.8rem; border: 1px solid color-mix(in srgb, var(--accent) 45%, var(--line)); border-radius: 14px;
    background: var(--panel); box-shadow: 0 12px 32px rgba(0, 0, 0, 0.55); }
  .card .ch { display: flex; align-items: center; gap: 0.7rem; min-width: 0; }
  .card .cn { font-family: var(--font-title); font-size: 1.3rem; overflow-wrap: anywhere; }
  .card .facts { display: flex; flex-wrap: wrap; gap: 0.4rem 0.8rem; align-items: center; }
  .card .go { display: grid; grid-template-columns: repeat(3, minmax(min-content, 1fr)); gap: 0.4rem; }
  .card .xp { display: flex; flex-direction: column; gap: 0.2rem; }
  .card .go button { display: flex; flex-direction: column; align-items: center; gap: 0.2rem; min-width: 0; min-height: 3.4rem; padding: 0.35rem 0.15rem; border-radius: 10px; font-size: max(0.8rem, var(--fs-min)); }
  .card .go button span { max-width: 100%; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .card .go button :global(svg) { color: var(--accent); }
  /* v0.40.3: the name always keeps room for some letters; at Biggest text the reputation is on the hero card only. */
  @media (max-width: 480px) {
    .ptop .id { min-width: 4.5rem; }
    :global(html[data-text='xlarge']) .purse .rep { display: none; }
  }
  @media (max-width: 399px) {
    .ptop, .pright { gap: 0.35rem; }
    .me { gap: 0.4rem; padding-right: 0; }
    .ptop .lvl { width: calc(2.5rem / var(--fs-scale)); height: calc(2.5rem / var(--fs-scale)); }
    /* v0.42.3: the tools keep the width of a finger; the name gives up its arrow and, when it is long, some of its size instead of its last letters. */
    .chev { display: none; }
    .nm.long strong { font-size: calc(0.9rem / var(--fs-scale)); letter-spacing: -0.01em; }
  }
  .phone .pmeters { margin-top: 0.45rem; }
  .phone .lines { display: flex; gap: 0.35rem; align-items: stretch; margin-top: 0.4rem; }
  .phone .lines { flex-wrap: wrap; }
  .phone .legs { flex: 1 0 100%; order: 5; margin-top: 0; }
  .phone .lines:empty { display: none; }
  /* v0.43.1: folded: the name row steps aside; the line of what you are doing and the bar of health and mana stay. */
  .phone.bar-wrap.tucked { padding: 0.25rem 0.7rem 0.3rem; }
  .phone.tucked .ptop { display: none; }
  .phone.tucked .pmeters { margin-top: 0; }
  .phone.tucked .lines { margin-top: 0.25rem; }
  .phone.tucked .status { min-height: 1.9rem; padding-top: 0.1rem; padding-bottom: 0.1rem; }
  .phone .status, .phone .replay { margin-top: 0; min-height: 2.2rem; font-size: 0.875rem; border-radius: 10px; padding: 0.25rem 0.65rem; align-items: center; }
  .phone .status { flex: 1; min-width: 0; border-color: var(--line); }
  /* v0.22.28: on phones the progress is a thin line along the bottom, not a block behind the words. */
  .phone .status.timed { background: linear-gradient(var(--accent), var(--accent)) left bottom / var(--p) 3px no-repeat, var(--panel-2); }
  .phone .lines.both .replay { flex: none; width: auto; }
  .phone .lines.both .replay .rt { display: none; }
  .go .alert { width: 8px; height: 8px; border-radius: 50%; background: var(--bad); }
</style>
