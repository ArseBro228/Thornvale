<!-- i18n:skip -->
<script lang="ts">
  // v0.31.4 admin: the Test lab (v0.31.5: on every server where it is switched on, the players' one included). Test heroes ("bots") made, set up, moved, commanded and
  // fast-forwarded in bulk. All the work is in lib/lab.svelte.ts; this is its screen.
  import { onDestroy, onMount } from 'svelte';
  import { supabase } from '../lib/supabase';
  import { game } from '../lib/game.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { className } from '../lib/types';
  import { races, loadRaces, raceName } from '../lib/races.svelte';
  import { openSides, loadSides, sideName } from '../lib/sides.svelte';
  import {
    lab, selected, loadBots, squads, pick, select, spawn, setup, order, step, warp, remove, peek, catalog, startAuto, stopAuto,
    run, stopScenario, builtins, loadSaved, saveScenario, deleteScenario, stepText, modeText, spanText,
    live, liveNow, liveConfig, liveText, loadPhrases, addPhrases, deletePhrases,
    type Bot, type Kit, type Mode, type Scenario, type Step, type Who, type Action, type LogEntry, type Live, type Phrase,
  } from '../lib/lab.svelte';
  import { COMMANDS, GROUPS, type Cmd } from '../lib/labcommands';

  type Tab = 'make' | 'setup' | 'move' | 'orders' | 'auto' | 'life' | 'time' | 'scenarios';
  let tab = $state<Tab>('make');
  let search = $state('');
  let openLog = $state<number | null>(null);
  let timer: ReturnType<typeof setInterval> | null = null;

  // lists for the pickers
  let classes = $state<string[]>([]);
  let spots = $state<{ id: string; city: string; name: string }[]>([]);
  let monsters = $state<{ id: string; name: string; level: number; zone_id: string }[]>([]);
  let monstersFor = '';

  onMount(async () => {
    void loadRaces();
    void loadSides();
    await loadBots().catch(() => {});
    void loadSaved().catch(() => {});
    const { data } = await supabase.from('class_roles').select('class');
    classes = [...new Set(((data ?? []) as { class: string }[]).map((r) => r.class))].sort();
    const all: typeof spots = [];
    for (let from = 0; ; from += 1000) {
      const { data: page } = await supabase.from('city_spots').select('id, city, name').order('city').order('sort').range(from, from + 999);
      all.push(...((page ?? []) as typeof spots));
      if (!page || page.length < 1000) break;
    }
    spots = all;
    // the list follows what the heroes do while something moves on its own
    timer = setInterval(() => { if (!lab.busy && (lab.autos.length || lab.running) && document.visibilityState === 'visible') void loadBots().catch(() => {}); }, 6000);
  });
  onDestroy(() => { if (timer) clearInterval(timer); });

  const ticked = $derived(lab.bots.filter((b) => selected.has(b.id)));
  const shown = $derived(lab.bots.filter((b) => !search.trim() || `${b.name} ${b.squad} ${b.class ?? ''} ${b.location_name ?? ''}`.toLowerCase().includes(search.trim().toLowerCase())));
  const squadList = $derived(squads());
  const zoneName = (id: string | null | undefined) => game.zones.find((z) => z.id === id)?.name ?? id ?? '';
  const myLevel = $derived(lab.me?.level ?? 10);

  // monsters of the places the ticked heroes (and you) stand in, for the monster pickers
  $effect(() => {
    const zones = [...new Set([lab.me?.location, ...ticked.map((b) => b.location)].filter(Boolean) as string[])].sort();
    const key = zones.join(',');
    if (key === monstersFor || !zones.length) return;
    monstersFor = key;
    void supabase.from('monsters').select('id, name, level, zone_id').in('zone_id', zones.slice(0, 40)).order('level').then(({ data }) => {
      monsters = (data ?? []) as typeof monsters;
    });
  });

  function toggle(b: Bot) {
    if (selected.has(b.id)) selected.delete(b.id); else selected.add(b.id);
  }
  function invert() {
    for (const b of shown) toggle(b);
  }

  function doing(b: Bot): string {
    if (b.fight) return `⚔ ${b.fight.monster} ${b.fight.m_hp}/${b.fight.m_max} · own health ${b.fight.hp}/${b.fight.max_hp}`;
    if (b.duel) return b.duel.status === 'pending' ? '🤺 challenged to a duel' : '🤺 in a duel';
    if (b.action) {
      const left = b.action_ends_at ? Math.max(0, Math.round((new Date(b.action_ends_at).getTime() - Date.now()) / 1000)) : 0;
      const what: Record<string, string> = { travel: '🚶 on the road', walk: '🚶 walking', gather: '⛏ gathering', craft: '🔨 crafting', pvp: '🤺 in a duel', rest: '💤 resting', hunt: '⚔ hunting' };
      return `${what[b.action] ?? b.action}${left ? `, ${spanText(left)} left` : b.action_ends_at ? ', arrived (catch up)' : ''}`;
    }
    if (b.auto_monster) return '♻ Auto-Battle';
    return b.hp <= 0 ? '💀 down' : 'idle';
  }

  // ---- Make ---------------------------------------------------------------------------------------------------
  let mkCount = $state(5);
  let mkName = $state('Bot');
  let mkSquad = $state('');
  let mkNatural = $state(false);
  let mkKind = $state<'ready' | 'plain' | 'new'>('ready');
  let mkLevel = $state(0);
  let mkClass = $state('spread');
  let mkRace = $state('spread');
  let mkSide = $state('mine');
  let mkGold = $state(2000);
  let mkWhere = $state<'me' | 'place'>('me');
  let mkZone = $state('');
  let mkSpot = $state('');
  $effect(() => { if (!mkLevel && lab.me) mkLevel = lab.me.level; });

  function zoneIdOf(text: string): string {
    const t = text.trim().toLowerCase();
    if (!t) return '';
    const z = game.zones.find((x) => x.id === t) ?? game.zones.find((x) => x.name.toLowerCase() === t) ?? game.zones.find((x) => x.name.toLowerCase().includes(t));
    return z?.id ?? '';
  }
  const placeOf = (where: 'me' | 'place', zoneText: string, spot: string): Kit['place'] | null =>
    where === 'me' ? '$me' : zoneIdOf(zoneText) ? { zone: zoneIdOf(zoneText), spot: spot || null } : null;

  async function make() {
    const place = mkKind === 'new' ? { zone: 'gull_wreck' } : placeOf(mkWhere, mkZone, mkSpot);
    if (!place) return void (lab.log = lab.log); // nothing chosen: the field shows it
    const base: Kit = mkKind === 'new' ? {} : { level: Math.max(1, mkLevel), race: mkRace, side: mkSide, gold: mkGold, heal: true };
    const kit: Kit = mkKind === 'ready' ? { ...base, class: mkClass, role: 'auto', stats: 'auto', gear: 'auto', skills: 'auto' } : mkKind === 'plain' ? { ...base, ...(mkClass !== 'spread' || true ? { class: mkClass } : {}) } : {};
    const count = Math.max(1, Math.min(60, Math.round(mkCount)));
    const s: Step = { do: 'spawn', count, name: mkName.trim() || 'Bot', ...(mkSquad.trim() ? { squad: mkSquad.trim() } : {}), ...(mkNatural ? { natural: true } : {}), set: { ...kit, place } };
    await spawn(s.count, { name: s.name, squad: s.squad, set: s.set, natural: s.natural });
  }

  // ---- Set up -------------------------------------------------------------------------------------------------
  let su = $state({
    level: false, levelV: 20, cls: false, clsV: 'spread', race: false, raceV: 'spread', side: false, sideV: 'mine', gold: false, goldV: 5000,
    profs: false, profsV: 50, stats: false, gear: false, skills: false, heal: true, hp: false, hpV: 25, squad: false, squadV: '', free: false,
    item: false, itemV: '', itemN: 1, itemRarity: '', con: false, conV: '', conN: 10, res: false, resV: '', resN: 50, me: false,
  });
  const suKit = $derived.by((): Kit => {
    const k: Kit = {};
    if (su.free) k.free = true;
    if (su.level) k.level = su.levelV;
    if (su.cls) { k.class = su.clsV; k.role = 'auto'; }
    if (su.race) k.race = su.raceV;
    if (su.side) k.side = su.sideV;
    if (su.profs) k.profs = su.profsV;
    if (su.stats) k.stats = 'auto';
    if (su.gear) k.gear = 'auto';
    if (su.skills) k.skills = 'auto';
    if (su.gold) k.gold = su.goldV;
    if (su.item && su.itemV.trim()) k.items = [{ id: su.itemV.trim(), count: su.itemN, ...(su.itemRarity ? { rarity: su.itemRarity } : {}) }];
    if (su.con && su.conV.trim()) k.consumables = [{ id: su.conV.trim(), qty: su.conN }];
    if (su.res && su.resV.trim()) k.resources = [{ id: su.resV.trim(), qty: su.resN }];
    if (su.heal) k.heal = true;
    if (su.hp) k.hp_pct = su.hpV;
    if (su.squad) k.squad = su.squadV.trim();
    return k;
  });

  // ---- Move ---------------------------------------------------------------------------------------------------
  let mvZone = $state('');
  let mvSpot = $state('');
  let mvFree = $state(true);
  const mvZoneId = $derived(zoneIdOf(mvZone));
  const spotsOf = (zone: string) => spots.filter((s) => s.city === zone);

  // ---- Orders -------------------------------------------------------------------------------------------------
  let group = $state(GROUPS[0]);
  let openCmd = $state<string | null>(null);
  const form = $state<Record<string, Record<string, string | number>>>(
    Object.fromEntries(COMMANDS.map((c) => [c.id, Object.fromEntries((c.fields ?? []).map((f) => [f.key, f.def ?? '']))])),
  );
  const fieldsOf = (c: Cmd) => form[c.id];
  async function give(c: Cmd) {
    const f = { ...fieldsOf(c) };
    for (const fd of c.fields ?? []) if (fd.kind === 'zone') f[fd.key] = zoneIdOf(String(f[fd.key] ?? ''));
    const steps = c.steps(f);
    if (lab.recording) lab.recorded = [...lab.recorded, ...steps];
    await run(steps, c.label);
  }
  // any action
  let actions = $state<Action[]>([]);
  let actQ = $state('');
  let act = $state<Action | null>(null);
  let actArgs = $state<Record<string, string>>({});
  let actFull = $state(false);
  const actFound = $derived(actQ.trim().length < 2 ? [] : actions.filter((a) => a.fn.includes(actQ.trim().toLowerCase().replaceAll(' ', '_'))).slice(0, 24));
  async function openAny() {
    if (!actions.length) actions = await catalog().catch(() => []);
  }
  function chooseAct(a: Action) {
    act = a;
    actArgs = Object.fromEntries(a.args.map((x) => [x.n, '']));
  }
  function actValue(t: string, raw: string): unknown {
    const v = raw.trim();
    if (v.startsWith('$')) return v;
    if (/^(integer|bigint|numeric|smallint|double precision|real)$/.test(t)) return Number(v);
    if (t === 'boolean') return /^(true|yes|1|on)$/i.test(v);
    if (t.endsWith('[]') || t === 'json' || t === 'jsonb') { try { return JSON.parse(v); } catch { return t.endsWith('[]') ? v.split(',').map((x) => x.trim()).filter(Boolean) : v; } }
    return v;
  }
  async function giveAny() {
    if (!act) return;
    const args: Record<string, unknown> = {};
    for (const a of act.args) if (actArgs[a.n]?.trim() !== '' || !a.opt) { if (actArgs[a.n]?.trim() === '' && a.opt) continue; args[a.n] = actValue(a.t, actArgs[a.n] ?? ''); }
    const e = await order('selected', act.fn, args, { full: actFull });
    openLog = e.id;
  }

  // ---- Autopilot ----------------------------------------------------------------------------------------------
  let ap = $state({ answer: true, fight: 'skills' as Mode['fight'], hunt: false, duel: true, siege: false, chat: 0, every: 3, who: 'selected' as string, monster: '' });
  const apMode = $derived.by((): Mode => ({
    ...(ap.answer ? { answer: true } : {}), ...(ap.fight ? { fight: ap.fight } : {}), ...(ap.hunt ? { hunt: true } : {}), ...(ap.hunt && ap.monster ? { monster: ap.monster } : {}),
    ...(ap.duel ? { duel: true } : {}), ...(ap.siege ? { siege: true } : {}), ...(ap.chat > 0 ? { chat: ap.chat } : {}),
  }));

  // ---- Life on the server (v0.31.6) ---------------------------------------------------------------------------
  let lf = $state({ hunt: true, wander: true, answer: true, duels: false, chat: 'rare' as NonNullable<Live['chat']>, en: true, ua: true, who: 'selected' as string });
  const lfMode = $derived.by((): Live => ({
    hunt: lf.hunt, wander: lf.wander, answer: lf.answer, duels: lf.duels, chat: lf.chat,
    langs: [...(lf.en ? ['en'] : []), ...(lf.ua ? ['ua'] : [])],
  }));
  const living = $derived(lab.bots.filter((b) => b.live));
  let pace = $state({ live_batch: 60, chat_gap_global: 300, chat_gap_place: 180, chat_gap_hero: 1500 });
  let paceFor = '';
  $effect(() => {
    const l = lab.life;
    const key = l ? `${l.live_batch}|${l.chat_gap_global}|${l.chat_gap_place}|${l.chat_gap_hero}` : '';
    if (l && key !== paceFor) { paceFor = key; pace = { live_batch: l.live_batch, chat_gap_global: l.chat_gap_global, chat_gap_place: l.chat_gap_place, chat_gap_hero: l.chat_gap_hero }; }
  });
  const ago = (iso: string | null | undefined) => {
    if (!iso) return 'never';
    const s = Math.max(0, Math.round((Date.now() - new Date(iso).getTime()) / 1000));
    return s < 90 ? `${s} s ago` : s < 5400 ? `${Math.round(s / 60)} min ago` : `${Math.round(s / 3600)} h ago`;
  };
  // chat lines
  let phOpen = $state(false);
  let phLang = $state('en');
  let phKind = $state<Phrase['kind']>('any');
  let phScope = $state<Phrase['scope']>('both');
  let phText = $state('');
  let phFilter = $state('');
  const phShown = $derived((lab.phrases ?? []).filter((p) => p.lang === phLang && (!phFilter.trim() || p.body.toLowerCase().includes(phFilter.trim().toLowerCase()))));
  const phLangs = $derived([...new Set(['en', 'ua', ...Object.keys(lab.life?.phrases ?? {})])]);
  async function openPhrases() {
    phOpen = !phOpen;
    if (phOpen && !lab.phrases) await loadPhrases();
  }
  async function addLines() {
    const lines = phText.split('\n').map((x) => x.trim()).filter(Boolean);
    if (!lines.length) return;
    await addPhrases(phLang, phKind, phScope, lines);
    phText = '';
    void loadBots();
  }

  // ---- Time ---------------------------------------------------------------------------------------------------
  let tm = $state({ bots: true, me: false, guild: false, custom: 10, unit: 60 });
  const SPANS: [number, string][] = [[60, '1 minute'], [300, '5 minutes'], [1800, '30 minutes'], [3600, '1 hour'], [6 * 3600, '6 hours'], [86400, '1 day'], [7 * 86400, '7 days']];
  async function skip(secs: number) {
    if (!tm.bots && !tm.me) return;
    await warp(tm.bots ? 'selected' : [], secs, { me: tm.me, guild: tm.guild });
  }

  // ---- Scenarios ----------------------------------------------------------------------------------------------
  let scName = $state('');
  let scAbout = $state('');
  let script = $state('');
  let scriptErr = $state('');
  const ready = $derived(builtins());
  async function play(s: Scenario) {
    if (s.builtin && lab.bots.length + s.steps.reduce((n, x) => n + (x.do === 'spawn' ? x.count : 0), 0) > lab.maxBots) return;
    await run(s.steps, s.name);
  }
  function parseScript(): Step[] | null {
    scriptErr = '';
    try {
      const v = JSON.parse(script) as unknown;
      if (!Array.isArray(v) || !v.length || v.some((x) => !x || typeof x !== 'object' || typeof (x as { do?: unknown }).do !== 'string')) throw new Error('A script is a list of steps: [{ "do": "spawn", "count": 3 }, ...]');
      return v as Step[];
    } catch (e) {
      scriptErr = e instanceof Error ? e.message : String(e);
      return null;
    }
  }
  async function saveSteps(steps: Step[]) {
    if (scName.trim().length < 2) { scriptErr = 'Give it a name first.'; return; }
    try { await saveScenario(scName.trim(), scAbout.trim(), steps); scName = ''; scAbout = ''; scriptErr = ''; } catch (e) { scriptErr = e instanceof Error ? e.message : String(e); }
  }

  // ---- looking at one hero ------------------------------------------------------------------------------------
  let seen = $state<{ bot: Bot; state: Record<string, unknown> } | null>(null);
  async function look(b: Bot) {
    try { seen = { bot: b, state: await peek(b.id) }; } catch { seen = null; }
  }
  const seenFacts = $derived.by(() => {
    if (!seen) return [] as [string, string][];
    const s = seen.state as { character?: Record<string, unknown>; stats?: Record<string, unknown>; hp?: number; inventory?: unknown[]; battle?: unknown; quests?: unknown[] };
    const c = s.character ?? {};
    return [
      ['Health', `${s.hp ?? '?'} / ${s.stats?.max_hp ?? '?'}`], ['Gold', String(c.gold ?? '')], ['Free stat points', String(c.stat_points ?? '')],
      ['Attack / Armor', `${s.stats?.atk ?? '?'} / ${s.stats?.def ?? '?'}`], ['Bag', `${(s.inventory ?? []).length} items`], ['In a fight', s.battle ? 'yes' : 'no'],
    ] as [string, string][];
  });

  async function removeTicked() {
    if (!ticked.length) return;
    if (!await confirm(`Remove ${ticked.length} test ${ticked.length === 1 ? 'hero' : 'heroes'} for good? Everything they own goes with them.`)) return;
    await remove('selected');
  }
  async function removeAll() {
    if (!lab.bots.length) return;
    if (!await confirm(`Remove ALL ${lab.bots.length} test heroes for good?`)) return;
    stopAuto();
    await remove('all');
  }
  const resultText = (e: LogEntry) => (e.error ? `failed: ${e.error}` : `${e.ok} done${e.bad ? `, ${e.bad} refused` : ''}`);
  const TABS: [Tab, string][] = [['make', '➕ Make'], ['setup', '🎒 Set up'], ['move', '📍 Move'], ['orders', '📣 Orders'], ['auto', '🤖 Autopilot'], ['life', '🌙 Live on the server'], ['time', '⏩ Time'], ['scenarios', '🎬 Scenarios']];
  const needTick = $derived(ticked.length === 0);
</script>

<div class="stack lab">
  <div class="spread head">
    <div>
      <h3>🧪 Test lab {#if lab.release}<span class="tag bad">release server</span>{:else}<span class="tag good">test server</span>{/if}</h3>
      <p class="small muted">Test heroes are real heroes without a player. Tick some, then give an order: they do it exactly as players would.</p>
      {#if lab.release}
        <p class="small release-note">This is the players' server. Real players see these heroes in places, in chat and on the duel ladder, and can trade with, duel and fight beside them. Whatever a test hero gives away or takes is real. Autopilot runs only while this tab stays open; heroes told to live on the server go on without it.</p>
      {/if}
    </div>
    <div class="small right">
      <strong>{lab.bots.length}</strong> / {lab.maxBots} heroes · <strong>{ticked.length}</strong> ticked
      <button class="link" disabled={lab.busy} onclick={() => void loadBots()}>Refresh</button>
    </div>
  </div>

  {#if lab.running}
    <div class="strip run" role="status">
      <span>▶ <strong>{lab.running.name}</strong> · step {lab.running.at} of {lab.running.total}: {lab.running.what}</span>
      <button class="small" onclick={stopScenario}>Stop</button>
    </div>
  {/if}
  {#if lab.autos.length}
    <div class="strip">
      <span class="small"><strong>🤖 Running:</strong></span>
      {#each lab.autos as a (a.id)}
        <span class="chip small" title="{modeText(a.mode)} · every {a.every} s · {a.ticks} steps, {a.acts} actions">
          {a.label} <span class="muted">({typeof a.who === 'string' ? a.who : `${a.who.length} heroes`}; {a.last || 'starting'})</span>
          <button class="link" aria-label="Stop {a.label}" onclick={() => stopAuto(a.id)}>✕</button>
        </span>
      {/each}
      <button class="small" onclick={() => stopAuto()}>Stop all</button>
    </div>
  {/if}

  <div class="cols">
    <!-- the heroes -->
    <section class="tool stack">
      <div class="row wrap">
        <input bind:value={search} placeholder="Find by name, squad, class, place" aria-label="Find heroes" style="flex:1;min-width:9rem" />
        <button class="small" onclick={() => select(shown.map((b) => b.id))}>All</button>
        <button class="small" onclick={() => selected.clear()}>None</button>
        <button class="small" onclick={invert}>Invert</button>
      </div>
      {#if squadList.length}
        <div class="row wrap small">
          <span class="muted">Squads:</span>
          {#each squadList as s (s.name)}
            <button class="chip" title="Tick this squad (Shift: add to the ticked)" onclick={(e) => select(`squad:${s.name}`, e.shiftKey)}>{s.name} <span class="muted">{s.count}</span></button>
          {/each}
        </div>
      {/if}
      <div class="bots" role="list">
        {#if lab.loaded && !lab.bots.length}
          <p class="muted small pad">No test heroes yet. Make some on the right, or run a ready scenario from 🎬 Scenarios.</p>
        {/if}
        {#each shown as b (b.id)}
          <div class="bot" class:on={selected.has(b.id)} role="listitem">
            <label class="tick"><input type="checkbox" checked={selected.has(b.id)} onchange={() => toggle(b)} aria-label="Tick {b.name}" /></label>
            <button class="who link" onclick={() => toggle(b)} title="Tick or untick">
              <strong>{b.name}</strong>
              <span class="muted">lv {b.level}{b.class ? ` ${className(b.class as never) ?? b.class}` : ''}{b.role ? ` · ${b.role}` : ''}</span>
              {#if b.live}<span class="tag" title="Lives on the server: {liveText(b.live)}. Last turn {ago(b.live_at)}{b.live_did ? `: ${b.live_did}` : ''}">🌙</span>{/if}
              {#if b.squad}<span class="tag">{b.squad}</span>{/if}
              {#if b.guild}<span class="tag">[{b.guild.tag}]</span>{/if}
              {#if b.party}<span class="tag" title="In a party of {b.party.size}">👥 {b.party.size}{b.party.leader ? ' ★' : ''}</span>{/if}
              {#if b.waiting}<span class="tag warn" title="Invitations, requests or challenges that wait for an answer">✉ {b.waiting}</span>{/if}
            </button>
            <span class="where small">{b.location_name ?? b.location}{b.city_spot ? ` · ${spots.find((s) => s.id === b.city_spot)?.name ?? b.city_spot}` : ''}</span>
            <span class="doing small">{doing(b)}</span>
            <span class="last small" title={b.live && b.live_did ? b.live_did : b.last?.err ?? ''}>
              {#if b.live && b.live_did}🌙 {b.live_did}
              {:else if b.last}<span class:bad={!b.last.ok} class:good={b.last.ok}>{b.last.ok ? '✓' : '✗'}</span> {b.last.fn}{b.last.err ? `: ${b.last.err}` : ''}{/if}
            </span>
            <button class="link small eye" onclick={() => void look(b)} title="See this hero's own state">👁</button>
          </div>
        {/each}
      </div>
      <div class="spread small">
        <span class="muted">{shown.length} shown</span>
        <span class="row">
          <button class="small bad" disabled={lab.busy || needTick} onclick={() => void removeTicked()}>Remove ticked</button>
          <button class="small bad" disabled={lab.busy || !lab.bots.length} onclick={() => void removeAll()}>Remove all</button>
        </span>
      </div>
      {#if seen}
        <div class="tool stack small">
          <div class="spread"><strong>{seen.bot.name}</strong><button class="link" onclick={() => (seen = null)}>Close</button></div>
          <div class="facts">{#each seenFacts as [k, v] (k)}<span><span class="muted">{k}</span> {v}</span>{/each}</div>
          <details><summary>Everything its own game screen gets</summary><pre>{JSON.stringify(seen.state, null, 1).slice(0, 20000)}</pre></details>
        </div>
      {/if}
    </section>

    <!-- the orders -->
    <section class="tool stack">
      <div class="row tabs wrap">
        {#each TABS as [id, label] (id)}
          <button class:active={tab === id} onclick={() => { tab = id; if (id === 'orders') void openAny(); }}>{label}</button>
        {/each}
      </div>

      {#if tab === 'make'}
        <div class="stack">
          <div class="row wrap">
            <label>How many <input type="number" min="1" max="60" bind:value={mkCount} style="width:4.5rem" /></label>
            <label>Name <input bind:value={mkName} maxlength="10" style="width:7rem" disabled={mkNatural} /></label>
            <label title="Names like Morwen, Talerik or GrimBard instead of Bot_001"><input type="checkbox" bind:checked={mkNatural} /> ordinary names</label>
            <label>Squad <input bind:value={mkSquad} maxlength="24" placeholder="optional label" style="width:9rem" /></label>
          </div>
          <div class="kinds">
            <label class="kind" class:on={mkKind === 'ready'}><span class="kt"><input type="radio" bind:group={mkKind} value="ready" /> <strong>Ready for anything</strong></span><span class="small muted">A class and subclass, gear of their level on, skills learnt, stat points spent.</span></label>
            <label class="kind" class:on={mkKind === 'plain'}><span class="kt"><input type="radio" bind:group={mkKind} value="plain" /> <strong>Plain</strong></span><span class="small muted">Level, class, race and gold only: free points, starter weapon. Quick to make.</span></label>
            <label class="kind" class:on={mkKind === 'new'}><span class="kt"><input type="radio" bind:group={mkKind} value="new" /> <strong>Brand-new players</strong></span><span class="small muted">Level 1 at the Wreck of the Gull, as after "Create hero".</span></label>
          </div>
          {#if mkKind !== 'new'}
            <div class="row wrap">
              <label>Level <input type="number" min="1" max="70" bind:value={mkLevel} style="width:4.5rem" /></label>
              <label>Class
                <select bind:value={mkClass}>
                  <option value="spread">each in turn</option><option value="random">random</option>
                  {#each classes as c (c)}<option value={c}>{className(c as never) ?? c}</option>{/each}
                </select>
              </label>
              <label>Race
                <select bind:value={mkRace}><option value="spread">each in turn</option><option value="random">random</option>{#each races.list as r (r.id)}<option value={r.id}>{raceName(r.id)}</option>{/each}</select>
              </label>
              <label>Side
                <select bind:value={mkSide}><option value="mine">mine</option><option value="spread">each in turn</option><option value="random">random</option>{#each openSides() as s (s.id)}<option value={s.id}>{sideName(s.id)}</option>{/each}</select>
              </label>
              <label>Gold <input type="number" min="0" bind:value={mkGold} style="width:7rem" /></label>
            </div>
            <div class="row wrap">
              <label><input type="radio" bind:group={mkWhere} value="me" /> beside me <span class="muted small">({zoneName(lab.me?.location)})</span></label>
              <label><input type="radio" bind:group={mkWhere} value="place" /> at</label>
              <input list="lab-zones" bind:value={mkZone} placeholder="a place" disabled={mkWhere !== 'place'} style="width:12rem" />
              {#if mkWhere === 'place' && spotsOf(zoneIdOf(mkZone)).length}
                <select bind:value={mkSpot} aria-label="Spot in the city"><option value="">at the gate</option>{#each spotsOf(zoneIdOf(mkZone)) as s (s.id)}<option value={s.id}>{s.name}</option>{/each}</select>
              {/if}
            </div>
          {/if}
          <div class="row">
            <button class="primary" disabled={lab.busy || (mkKind !== 'new' && mkWhere === 'place' && !zoneIdOf(mkZone))} onclick={() => void make()}>Make {mkCount} {mkCount === 1 ? 'hero' : 'heroes'}</button>
            {#if mkKind === 'ready' && mkCount > 8}<span class="small muted">Fully kitted heroes take about a second each.</span>{/if}
          </div>
        </div>

      {:else if tab === 'setup'}
        <div class="stack">
          <p class="small muted">Tick what to change; the rest stays as it is. Applies to the ticked heroes.</p>
          <div class="opts">
            <label><input type="checkbox" bind:checked={su.level} /> Level <input type="number" min="1" max="70" bind:value={su.levelV} disabled={!su.level} style="width:4.5rem" /> <span class="muted small">(only up)</span></label>
            <label><input type="checkbox" bind:checked={su.cls} /> Class
              <select bind:value={su.clsV} disabled={!su.cls}><option value="spread">each in turn</option><option value="random">random</option>{#each classes as c (c)}<option value={c}>{className(c as never) ?? c}</option>{/each}</select></label>
            <label><input type="checkbox" bind:checked={su.race} /> Race
              <select bind:value={su.raceV} disabled={!su.race}><option value="spread">each in turn</option><option value="random">random</option>{#each races.list as r (r.id)}<option value={r.id}>{raceName(r.id)}</option>{/each}</select></label>
            <label><input type="checkbox" bind:checked={su.side} /> Side
              <select bind:value={su.sideV} disabled={!su.side}><option value="mine">mine</option><option value="spread">each in turn</option><option value="random">random</option>{#each openSides() as s (s.id)}<option value={s.id}>{sideName(s.id)}</option>{/each}</select></label>
            <label><input type="checkbox" bind:checked={su.gold} /> Gold, exactly <input type="number" min="0" bind:value={su.goldV} disabled={!su.gold} style="width:7rem" /></label>
            <label><input type="checkbox" bind:checked={su.profs} /> Every proficiency at least <input type="number" min="0" max="100" bind:value={su.profsV} disabled={!su.profs} style="width:4.5rem" /></label>
            <label><input type="checkbox" bind:checked={su.stats} /> Spend free stat points</label>
            <label><input type="checkbox" bind:checked={su.gear} /> Put on gear of their level</label>
            <label><input type="checkbox" bind:checked={su.skills} /> Learn and equip skills</label>
            <label><input type="checkbox" bind:checked={su.heal} /> Heal and fill mana</label>
            <label><input type="checkbox" bind:checked={su.hp} /> Health at <input type="number" min="0" max="100" bind:value={su.hpV} disabled={!su.hp} style="width:4.5rem" /> %</label>
            <label><input type="checkbox" bind:checked={su.squad} /> Squad label <input bind:value={su.squadV} maxlength="24" disabled={!su.squad} style="width:8rem" /></label>
            <label><input type="checkbox" bind:checked={su.item} /> Give item <input bind:value={su.itemV} placeholder="item id" disabled={!su.item} style="width:9rem" /> ×
              <input type="number" min="1" max="50" bind:value={su.itemN} disabled={!su.item} style="width:4rem" />
              <select bind:value={su.itemRarity} disabled={!su.item} aria-label="Rarity"><option value="">rolled</option>{#each ['common', 'uncommon', 'rare', 'epic', 'legendary', 'mythical'] as r (r)}<option value={r}>{r}</option>{/each}</select></label>
            <label><input type="checkbox" bind:checked={su.con} /> Give consumable <input bind:value={su.conV} placeholder="id" disabled={!su.con} style="width:9rem" /> × <input type="number" min="1" bind:value={su.conN} disabled={!su.con} style="width:4.5rem" /></label>
            <label><input type="checkbox" bind:checked={su.res} /> Give material <input bind:value={su.resV} placeholder="id" disabled={!su.res} style="width:9rem" /> × <input type="number" min="1" bind:value={su.resN} disabled={!su.res} style="width:4.5rem" /></label>
            <label title="Out of fights, duels, trades, journeys, parties and Auto-Battle first"><input type="checkbox" bind:checked={su.free} /> Free them first</label>
            <label title="Give your own hero the same"><input type="checkbox" bind:checked={su.me} /> Also my own hero</label>
          </div>
          <div class="row">
            <button class="primary" disabled={lab.busy || (needTick && !su.me) || !Object.keys(suKit).length} onclick={() => void setup('selected', suKit, { me: su.me })}>Apply to {ticked.length} ticked{su.me ? ' and me' : ''}</button>
            <span class="small muted">Item, consumable and material ids are in the admin's Heroes tab and in the Item database.</span>
          </div>
        </div>

      {:else if tab === 'move'}
        <div class="stack">
          <div class="row wrap">
            <button class="primary" disabled={lab.busy || needTick} onclick={() => void setup('selected', { ...(mvFree ? { free: true } : {}), place: '$me' })}>Bring {ticked.length} to me</button>
            <span class="small muted">You are in {zoneName(lab.me?.location)}{lab.me?.city_spot ? `, ${spots.find((s) => s.id === lab.me?.city_spot)?.name ?? ''}` : ''}.</span>
          </div>
          <div class="row wrap">
            <span>Put them at</span>
            <input list="lab-zones" bind:value={mvZone} placeholder="a place (type to search)" style="width:13rem" />
            {#if spotsOf(mvZoneId).length}
              <select bind:value={mvSpot} aria-label="Spot in the city"><option value="">at the gate</option>{#each spotsOf(mvZoneId) as s (s.id)}<option value={s.id}>{s.name}</option>{/each}</select>
            {/if}
            <button disabled={lab.busy || needTick || !mvZoneId} onclick={() => void setup('selected', { ...(mvFree ? { free: true } : {}), place: { zone: mvZoneId, spot: mvSpot || null } })}>Put them there</button>
          </div>
          <label class="small"><input type="checkbox" bind:checked={mvFree} /> Take them out of fights, duels, journeys and parties first</label>
          <p class="small muted">These are instant. To send heroes the way players go (by road, with the journey time and ambushes) use 📣 Orders → Travel, and ⏩ Time to arrive.</p>
        </div>

      {:else if tab === 'orders'}
        <div class="stack">
          <div class="row wrap small">
            {#each GROUPS as g (g)}<button class="chip" class:active={group === g} onclick={() => { group = g; openCmd = null; }}>{g}</button>{/each}
            <button class="chip" class:active={group === 'any'} onclick={() => { group = 'any'; void openAny(); }}>Any action…</button>
          </div>
          {#if group !== 'any'}
            <div class="cmds">
              {#each COMMANDS.filter((c) => c.group === group) as c (c.id)}
                {@const f = fieldsOf(c)}
                <div class="cmd">
                  <div class="cline">
                    <button disabled={lab.busy || !!lab.running || ticked.length < (c.min ?? 1)} onclick={() => (c.fields?.length && openCmd !== c.id ? (openCmd = c.id) : void give(c))}>{c.label}{c.fields?.length && openCmd !== c.id ? '…' : ''}</button>
                    <span class="small muted">{c.hint}</span>
                  </div>
                  {#if c.fields?.length && openCmd === c.id}
                    <div class="row wrap fields">
                      {#each c.fields as fd (fd.key)}
                        <label class="small">{fd.label}
                          {#if fd.kind === 'number'}<input type="number" bind:value={f[fd.key]} style="width:6rem" />
                          {:else if fd.kind === 'select'}<select bind:value={f[fd.key]}>{#each fd.options ?? [] as [v, l] (v)}<option value={v}>{l}</option>{/each}</select>
                          {:else if fd.kind === 'monster'}<select bind:value={f[fd.key]}><option value="">any that lives there</option>{#each monsters as m (m.id)}<option value={m.id}>{m.name} (lv {m.level}, {zoneName(m.zone_id)})</option>{/each}</select>
                          {:else if fd.kind === 'zone'}<input list="lab-zones" bind:value={f[fd.key]} placeholder="a place" style="width:12rem" />
                          {:else if fd.kind === 'spot'}<select bind:value={f[fd.key]}><option value="">choose</option>{#each spots.filter((s) => ticked.some((b) => b.location === s.city)) as s (s.id)}<option value={s.id}>{s.name} ({zoneName(s.city)})</option>{/each}</select>
                          {:else}<input bind:value={f[fd.key]} style="width:{fd.key === 'text' || fd.key === 'body' || fd.key === 'subject' ? '16rem' : '9rem'}" />{/if}
                        </label>
                      {/each}
                      <button class="primary" disabled={lab.busy || !!lab.running || ticked.length < (c.min ?? 1)} onclick={() => void give(c)}>Give the order</button>
                    </div>
                  {/if}
                </div>
              {/each}
            </div>
            {#if needTick}<p class="small warn">Tick at least one hero on the left first.</p>{/if}
          {:else}
            <div class="stack">
              <p class="small muted">Every action a player's game can send, by its name on the server. The ticked heroes each do it as themselves. Values may use
                <code>$me</code> <code>$me_name</code> <code>$self_name</code> <code>$first</code> <code>$next</code> <code>$i</code> <code>$monster</code> <code>$party</code> <code>$duel</code> <code>$trade</code> <code>$item</code> <code>$guild</code>.</p>
              <input bind:value={actQ} placeholder="Search actions: fight, guild, trade, craft…" aria-label="Search actions" />
              {#if actFound.length && (!act || !actQ.includes(act.fn))}
                <div class="row wrap small">{#each actFound as a (a.fn + a.args.length)}<button class="chip" onclick={() => chooseAct(a)}>{a.fn}</button>{/each}</div>
              {/if}
              {#if act}
                <div class="cmd stack">
                  <strong>{act.fn}</strong> <span class="muted small">answers {act.ret}{act.kind ? ` · ${act.kind === 'read' ? 'only reads' : 'changes the hero'}` : ''}</span>
                  {#each act.args as a (a.n)}
                    <label class="small arg">{a.n} <span class="muted">{a.t}{a.opt ? ', optional' : ''}</span> <input bind:value={actArgs[a.n]} placeholder={a.opt ? 'leave empty for the default' : ''} /></label>
                  {/each}
                  <div class="row wrap">
                    <button class="primary" disabled={lab.busy || needTick} onclick={() => void giveAny()}>Give to {ticked.length} ticked</button>
                    <label class="small"><input type="checkbox" bind:checked={actFull} /> show whole answers</label>
                  </div>
                </div>
              {/if}
            </div>
          {/if}
        </div>

      {:else if tab === 'auto'}
        <div class="stack">
          <p class="small muted">Heroes that keep acting by themselves while this page is open. Nothing runs when you close it (for that, see 🌙 Live on the server).</p>
          <div class="opts">
            <label><input type="checkbox" bind:checked={ap.answer} /> Accept invitations, requests, challenges and trades</label>
            <label>In fights with monsters
              <select bind:value={ap.fight}><option value="">do nothing</option><option value="attack">attack</option><option value="skills">use skills, else attack</option><option value="defend">defend</option></select></label>
            <label><input type="checkbox" bind:checked={ap.hunt} /> Start fights: hunt
              <select bind:value={ap.monster} disabled={!ap.hunt}><option value="">any monster of their place</option>{#each monsters as m (m.id)}<option value={m.id}>{m.name} (lv {m.level})</option>{/each}</select></label>
            <label><input type="checkbox" bind:checked={ap.duel} /> Take their turns in duels and land battles</label>
            <label><input type="checkbox" bind:checked={ap.siege} /> In a siege: strike the walls (besiegers) or mend them (defenders)</label>
            <label>Chat now and then <select bind:value={ap.chat}><option value={0}>no</option><option value={0.05}>rarely</option><option value={0.15}>sometimes</option><option value={0.4}>a lot</option></select></label>
          </div>
          <div class="row wrap">
            <label>Who <select bind:value={ap.who}><option value="selected">the {ticked.length} ticked</option><option value="all">all test heroes</option>{#each squadList as s (s.name)}<option value={`squad:${s.name}`}>squad {s.name}</option>{/each}</select></label>
            <label>every <select bind:value={ap.every}>{#each [2, 3, 5, 10, 30] as s (s)}<option value={s}>{s} s</option>{/each}</select></label>
            <button class="primary" disabled={!Object.keys(apMode).length || (ap.who === 'selected' && needTick)} onclick={() => startAuto(ap.who as Who, apMode, ap.every)}>Start</button>
            <button disabled={lab.busy || !Object.keys(apMode).length || (ap.who === 'selected' && needTick)} onclick={() => void step(ap.who as Who, apMode)}>One step only</button>
          </div>
          {#if lab.feed.length}
            <div class="feed small">{#each lab.feed as f, i (f.at + ':' + i)}<div><span class="muted">{new Date(f.at).toLocaleTimeString()}</span> {f.text}</div>{/each}</div>
          {/if}
        </div>

      {:else if tab === 'life'}
        <div class="stack">
          <p class="small muted">Heroes that live on the server itself: no page has to stay open, not even this one. Every minute or few each of them gets a turn: it fights the monsters of its place by hand until Auto-Battle opens for them, walks to places nearby, answers invitations and, rarely, says a line in chat (Location chat when a player stands beside it, otherwise Global). They also count in the "online" list.</p>
          <div class="opts">
            <label><input type="checkbox" bind:checked={lf.hunt} /> Hunt the monsters of their place</label>
            <label><input type="checkbox" bind:checked={lf.wander} /> Walk to neighbouring places of their level</label>
            <label><input type="checkbox" bind:checked={lf.answer} /> Accept party, friend and guild invitations and trades</label>
            <label title="A player can then win duel rating from them"><input type="checkbox" bind:checked={lf.duels} /> Accept duels and fight them</label>
            <label>Speak <select bind:value={lf.chat}><option value="off">never</option><option value="rare">rarely</option><option value="some">sometimes</option><option value="often">often</option></select></label>
            <span class="row">Lines in <label><input type="checkbox" bind:checked={lf.en} /> English</label> <label><input type="checkbox" bind:checked={lf.ua} /> Ukrainian</label></span>
          </div>
          <div class="row wrap">
            <label>Who <select bind:value={lf.who}><option value="selected">the {ticked.length} ticked</option><option value="all">all test heroes</option>{#each squadList as s (s.name)}<option value={`squad:${s.name}`}>squad {s.name}</option>{/each}</select></label>
            <button class="primary" disabled={lab.busy || (lf.who === 'selected' && needTick)} onclick={() => void live(lf.who as Who, lfMode)}>Start living</button>
            <button disabled={lab.busy || (lf.who === 'selected' && needTick)} onclick={() => void live(lf.who as Who, null)}>Stop</button>
            <button disabled={lab.busy || !living.length} title="Do not wait for the minute: the living heroes among them take a turn at once" onclick={() => void liveNow(lf.who as Who)}>A turn now</button>
          </div>
          <p class="small">
            <strong>{living.length}</strong> of {lab.bots.length} live on the server.
            <span class="muted">Last round: {ago(lab.life?.ran_at)}{lab.life?.note ? ` (${lab.life.note})` : ''}. {liveText(lfMode)}.</span>
          </p>
          <details>
            <summary class="small">Pace and waiting times between chat lines</summary>
            <div class="row wrap small" style="margin-top:0.4rem">
              <label title="How many heroes get a turn in one minute at most">Turns a minute <input type="number" min="1" max="300" bind:value={pace.live_batch} style="width:5rem" /></label>
              <label title="All test heroes together say at most one line in Global chat in this many seconds">Global: one line in <input type="number" min="10" bind:value={pace.chat_gap_global} style="width:5.5rem" /> s</label>
              <label title="In one place they say at most one line in Location chat in this many seconds">A place: one line in <input type="number" min="10" bind:value={pace.chat_gap_place} style="width:5.5rem" /> s</label>
              <label title="One hero waits this long between two lines of its own">One hero: one line in <input type="number" min="10" bind:value={pace.chat_gap_hero} style="width:5.5rem" /> s</label>
              <button class="small" disabled={lab.busy} onclick={() => void liveConfig(pace)}>Save</button>
            </div>
          </details>
          <div>
            <button class="link small" onclick={() => void openPhrases()}>{phOpen ? '▾' : '▸'} Chat lines ({Object.entries(lab.life?.phrases ?? {}).map(([l, n]) => `${l}: ${n}`).join(', ') || 'none'})</button>
            {#if phOpen}
              <div class="stack" style="margin-top:0.4rem">
                <div class="row wrap small">
                  <label>Language <select bind:value={phLang}>{#each phLangs as l (l)}<option value={l}>{l}</option>{/each}</select></label>
                  <input class="small" bind:value={phFilter} placeholder="Find a line" aria-label="Find a line" style="flex:1;min-width:8rem" />
                  <span class="muted">{phShown.length} lines</span>
                </div>
                <div class="feed small">
                  {#each phShown as p (p.id)}
                    <div class="spread"><span><span class="muted">{p.kind === 'any' ? '' : p.kind === 'wild' ? 'wilds · ' : 'city · '}{p.scope === 'both' ? '' : p.scope === 'place' ? 'Location · ' : 'Global · '}</span><span data-noi18n>{p.body}</span></span>
                      <button class="link" aria-label="Remove this line" onclick={() => void deletePhrases([p.id]).then(() => loadBots())}>✕</button></div>
                  {/each}
                  {#if !phShown.length}<span class="muted">No lines in this language yet.</span>{/if}
                </div>
                <textarea rows="3" bind:value={phText} placeholder={'New lines, one per line. {place} and {monster} are filled in.'} aria-label="New lines"></textarea>
                <div class="row wrap small">
                  <label>Fits <select bind:value={phKind}><option value="any">anywhere</option><option value="wild">in the wilds</option><option value="city">in a city</option></select></label>
                  <label>Said in <select bind:value={phScope}><option value="both">Location or Global</option><option value="place">Location only</option><option value="global">Global only</option></select></label>
                  <button class="small" disabled={!phText.trim()} onclick={() => void addLines()}>Add lines</button>
                </div>
              </div>
            {/if}
          </div>
        </div>

      {:else if tab === 'time'}
        <div class="stack">
          <p class="small muted">"That much time has passed" for the chosen heroes: journeys end, crafts finish, cooldowns and effects run out, health and mana come back, letters arrive, auctions close. The rest of the world keeps its clock.</p>
          <div class="opts">
            <label><input type="checkbox" bind:checked={tm.bots} /> for the {ticked.length} ticked heroes</label>
            <label><input type="checkbox" bind:checked={tm.me} /> for my own hero</label>
            <label title="Building works, siege timers and the like of the guilds they are in"><input type="checkbox" bind:checked={tm.guild} /> and for their guilds</label>
          </div>
          <div class="row wrap">
            {#each SPANS as [secs, label] (secs)}<button disabled={lab.busy || (!tm.me && (!tm.bots || needTick))} onclick={() => void skip(secs)}>{label}</button>{/each}
          </div>
          <div class="row wrap">
            <input type="number" min="1" bind:value={tm.custom} style="width:5rem" aria-label="How much" />
            <select bind:value={tm.unit} aria-label="Unit"><option value={1}>seconds</option><option value={60}>minutes</option><option value={3600}>hours</option><option value={86400}>days</option></select>
            <button disabled={lab.busy || (!tm.me && (!tm.bots || needTick))} onclick={() => void skip(Math.round(tm.custom * tm.unit))}>Skip</button>
          </div>
        </div>

      {:else}
        <div class="stack">
          <p class="small muted">A scenario is a list of orders. The ready ones make their own heroes beside you.</p>
          <div class="cmds">
            {#each ready as s (s.name)}
              <div class="cmd"><div class="cline"><button disabled={lab.busy || !!lab.running} onclick={() => void play(s)}>▶ {s.name}</button><span class="small muted">{s.about}</span></div></div>
            {/each}
          </div>
          {#if lab.saved.length}
            <h4>Saved by admins</h4>
            <div class="cmds">
              {#each lab.saved as s (s.id)}
                <div class="cmd">
                  <div class="row wrap">
                    <button disabled={lab.busy || !!lab.running} onclick={() => void play(s)}>▶ {s.name}</button>
                    <button class="link small" onclick={() => { script = JSON.stringify(s.steps, null, 1); scName = s.name; scAbout = s.about; }}>Edit</button>
                    <button class="link small" onclick={async () => await confirm(`Delete the scenario "${s.name}"?`) && s.id != null && deleteScenario(s.id)}>Delete</button>
                  </div>
                  <p class="small muted">{s.about || s.steps.map(stepText).join(' → ')}{s.made_by ? ` · by ${s.made_by}` : ''}</p>
                </div>
              {/each}
            </div>
          {/if}

          <h4>Make your own</h4>
          <div class="row wrap">
            <button class:active={lab.recording} onclick={() => { lab.recording = !lab.recording; }}>{lab.recording ? '⏹ Stop writing down' : '⏺ Write down my orders'}</button>
            {#if lab.recorded.length}
              <button class="link small" onclick={() => (script = JSON.stringify(lab.recorded, null, 1))}>Edit as text</button>
              <button class="link small" onclick={() => (lab.recorded = [])}>Clear</button>
            {/if}
            <span class="small muted">{lab.recording ? 'Every order you give in the other tabs is added below.' : 'Give orders as usual; they are written down as steps you can save and replay.'}</span>
          </div>
          {#if lab.recorded.length}
            <ol class="small steps">{#each lab.recorded as s, i (i)}<li>{stepText(s)}</li>{/each}</ol>
          {/if}
          <details ontoggle={(e) => { if ((e.currentTarget as HTMLDetailsElement).open && !script) script = JSON.stringify(lab.recorded.length ? lab.recorded : [{ do: 'spawn', count: 3, squad: 'demo', set: { level: 10, class: 'spread', gear: 'auto' } }, { do: 'order', fn: 'send_chat', args: { p_body: 'Hello $me_name, I am $self_name' } }], null, 1); }}>
            <summary>As text (for scripts and fine changes)</summary>
            <textarea bind:value={script} rows="9" spellcheck="false" aria-label="Scenario steps as JSON"></textarea>
            <p class="small muted">Steps: spawn, setup, order, me, step, auto, auto_stop, warp, wait, select, remove. "who": selected (default), all, squad:x, first:n, rest, odd, even, name:x. The same works from the browser console as <code>tvlab.run([...])</code>; <code>tvlab.help()</code> lists everything.</p>
            <div class="row wrap">
              <button disabled={lab.busy || !!lab.running || !script.trim()} onclick={() => { const st = parseScript(); if (st) void run(st, scName.trim() || 'Script'); }}>▶ Run this</button>
            </div>
          </details>
          <div class="row wrap">
            <input bind:value={scName} maxlength="60" placeholder="Name" style="width:11rem" aria-label="Scenario name" />
            <input bind:value={scAbout} maxlength="300" placeholder="What it is for (optional)" style="flex:1;min-width:10rem" aria-label="About" />
            <button disabled={!lab.recorded.length && !script.trim()} onclick={() => { const st = script.trim() ? parseScript() : lab.recorded; if (st) void saveSteps(st); }}>Save for all admins</button>
          </div>
          {#if scriptErr}<p class="small bad">{scriptErr}</p>{/if}
        </div>
      {/if}
    </section>
  </div>

  <!-- what happened -->
  <section class="tool stack">
    <div class="spread"><h4>What happened</h4>{#if lab.log.length}<button class="link small" onclick={() => (lab.log = [])}>Clear</button>{/if}</div>
    {#if !lab.log.length}<p class="small muted">Orders and their answers, hero by hero, appear here.</p>{/if}
    <ul class="list small">
      {#each lab.log.slice(0, 30) as e (e.id)}
        <li>
          <button class="link logline" onclick={() => (openLog = openLog === e.id ? null : e.id)}>
            <span class:bad={!!e.error || (e.bad > 0 && e.ok === 0)} class:warn={e.bad > 0 && e.ok > 0} class:good={!e.error && e.bad === 0}>{e.error ? '✗' : e.bad ? '◐' : '✓'}</span>
            <span class="muted">{new Date(e.at).toLocaleTimeString()}</span> {e.title} <span class="muted">· {resultText(e)} · {e.ms} ms</span>
          </button>
          {#if openLog === e.id || (e.bad > 0 && e === lab.log[0])}
            <div class="results">
              {#each e.results.filter((r) => openLog === e.id || !r.ok).slice(0, 100) as r, i (i)}
                <div><span class:bad={!r.ok} class:good={r.ok}>{r.ok ? '✓' : '✗'}</span> <strong>{r.name}</strong> {r.err ?? (typeof r.r === 'string' ? r.r : r.r != null ? JSON.stringify(r.r) : '')}</div>
              {/each}
            </div>
          {/if}
        </li>
      {/each}
    </ul>
  </section>

  <datalist id="lab-zones">{#each game.zones as z (z.id)}<option value={z.name}>{z.id}</option>{/each}</datalist>
</div>

<style>
  .lab { container-type: inline-size; }
  .tag.bad { border-color: #a33; color: #ef5a5a; }
  .release-note { margin: 0.35rem 0 0; padding: 0.4rem 0.6rem; border: 1px solid #a33; border-radius: 6px; color: #ef8a8a; max-width: 62ch; }
  .lab h3, .lab h4 { margin: 0; }
  .lab :global(input[type='checkbox']), .lab :global(input[type='radio']) { width: 1.05rem; height: 1.05rem; min-height: 0; padding: 0; margin: 0; flex: none; accent-color: var(--accent); }
  .lab input:not([type='checkbox']):not([type='radio']), .lab select { padding: 0.3rem 0.5rem; min-height: 2.1rem; }
  .tabs button { padding: 0.3rem 0.65rem; font-size: 0.92rem; min-height: 2.1rem; }
  .kt { display: inline-flex; align-items: center; gap: 0.4rem; }
  .head p { margin: 0.2rem 0 0; }
  .right { text-align: right; white-space: nowrap; }
  .tool { padding: 0.75rem; border: 1px solid var(--line); border-radius: 8px; min-width: 0; }
  .wrap { flex-wrap: wrap; }
  .cols { display: grid; grid-template-columns: minmax(0, 1fr); gap: 0.75rem; align-items: start; }
  @container (min-width: 1080px) { .cols { grid-template-columns: minmax(0, 1.15fr) minmax(0, 1fr); } .bots { max-height: 34rem; } }
  .strip { display: flex; flex-wrap: wrap; gap: 0.4rem; align-items: center; padding: 0.45rem 0.6rem; border: 1px solid var(--line); border-radius: 8px; }
  .strip.run { border-color: #c9a14a; justify-content: space-between; }
  .bots { max-height: 17.5rem; overflow-y: auto; border: 1px solid var(--line); border-radius: 6px; }
  .bot { display: grid; grid-template-columns: auto minmax(0, 1.5fr) minmax(0, 1fr) auto; grid-template-areas: 'tick who where eye' 'tick doing last eye'; gap: 0 0.5rem; padding: 0.25rem 0.45rem; border-bottom: 1px solid var(--line); align-items: center; }
  .bot .link { min-height: 0; }
  .bot:last-child { border-bottom: 0; }
  .bot.on { background: color-mix(in srgb, var(--accent) 12%, transparent); }
  .tick { grid-area: tick; display: flex; }
  .who { grid-area: who; text-align: left; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; color: inherit; text-decoration: none; padding: 0; min-height: 0; }
  .where { grid-area: where; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; color: var(--muted); }
  .doing { grid-area: doing; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .last { grid-area: last; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; color: var(--muted); }
  .eye { grid-area: eye; }
  .pad { padding: 0.6rem; margin: 0; }
  .tag { display: inline-block; padding: 0 0.35rem; border-radius: 6px; border: 1px solid var(--line); font-size: 0.75rem; margin-left: 0.2rem; font-weight: 400; }
  .tag.good { border-color: #5a8a3a; color: #7fb069; }
  .tag.warn { border-color: #c9a14a; color: #c9a14a; }
  .chip { display: inline-flex; align-items: center; gap: 0.25rem; padding: 0.1rem 0.55rem; border: 1px solid var(--line); border-radius: 999px; min-height: 0; }
  .chip.active, .tabs button.active { border-color: var(--accent); color: var(--accent); }
  .kinds { display: grid; grid-template-columns: repeat(auto-fit, minmax(11rem, 1fr)); gap: 0.5rem; }
  .kind { display: flex; flex-direction: column; gap: 0.15rem; padding: 0.5rem; border: 1px solid var(--line); border-radius: 8px; cursor: pointer; }
  .kind.on { border-color: var(--accent); }
  .opts { display: grid; grid-template-columns: repeat(auto-fit, minmax(15rem, 1fr)); gap: 0.4rem 1rem; }
  .opts label, .row label { display: inline-flex; align-items: center; gap: 0.3rem; flex-wrap: wrap; }
  .cmds { display: flex; flex-direction: column; }
  .cmd { padding: 0.4rem 0; border-bottom: 1px solid var(--line); }
  .cmd:last-child { border-bottom: 0; }
  .cline { display: grid; grid-template-columns: minmax(11rem, auto) minmax(0, 1fr); gap: 0.6rem; align-items: center; }
  .cline button { justify-self: start; text-align: left; }
  .fields { margin-top: 0.4rem; }
  @container (max-width: 560px) { .cline { grid-template-columns: minmax(0, 1fr); gap: 0.2rem; } }
  .cmd p { margin: 0.25rem 0 0; }
  .arg { display: flex; gap: 0.4rem; align-items: center; flex-wrap: wrap; }
  .arg input { flex: 1; min-width: 8rem; }
  .feed { max-height: 11rem; overflow-y: auto; border: 1px solid var(--line); border-radius: 6px; padding: 0.4rem; }
  .facts { display: flex; flex-wrap: wrap; gap: 0.3rem 1rem; }
  .list { list-style: none; margin: 0; padding: 0; }
  .list li { border-bottom: 1px solid var(--line); padding: 0.15rem 0; }
  .logline { text-align: left; color: inherit; text-decoration: none; padding: 0.1rem 0; min-height: 0; width: 100%; }
  .results { padding: 0.2rem 0 0.4rem 1.2rem; max-height: 14rem; overflow-y: auto; overflow-wrap: anywhere; }
  .steps { margin: 0; padding-left: 1.4rem; }
  textarea { width: 100%; font-family: ui-monospace, monospace; font-size: 0.8rem; }
  pre { max-height: 16rem; overflow: auto; font-size: 0.72rem; white-space: pre-wrap; overflow-wrap: anywhere; }
  code { font-size: 0.8rem; }
  .bad { color: #ef5a5a; }
  .good { color: #7fb069; }
  .warn { color: #c9a14a; }
  button.bad { border-color: #a33; }
  @container (max-width: 560px) {
    .right { white-space: normal; text-align: left; }
    .head { flex-direction: column; align-items: flex-start; }
    .bot { grid-template-columns: auto minmax(0, 1fr) auto; grid-template-areas: 'tick who eye' 'tick where eye' 'tick doing eye' 'tick last eye'; }
    .who { white-space: normal; }
  }
</style>
