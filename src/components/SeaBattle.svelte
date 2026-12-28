<script lang="ts">
  // "Battles at Sea": the window of a battle between the ship the hero is on and corsairs, a beast, or (duel) a ship of other players. What the other side is about to do stands in the middle;
  // every post gets one order a turn: the hero's own post, and for the captain every post that nobody has. It opens by itself on every page of the game, and can be put away to look at the map.
  import { holdFocus } from '../lib/modal';
  import Info from './Info.svelte';
  import SeaScene, { type SeaFx } from './SeaScene.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { whileSeen } from '../lib/seen';
  import { __t, plural } from '../lib/i18n/index.svelte';
  import { screen } from '../lib/screen.svelte';
  import { logLine } from '../lib/logtext.svelte';
  import { answer, cannot, distanceAfter, mended, ORDERS, POSTS, shots, volley, type Orders, type Post } from '../lib/seabattle';
  import { duelCannot, duelHarm, duelMended, duelNext, duelVolley } from '../lib/seaduel';
  import { closeSea, DIST, DIST_S, DUEL_END, DUEL_ORDER, DUEL_PLAN, END, giveOrders, loadSea, MAW_END, ORDER, PLAN, POST, seaFight, seaWin, secsLeft, startSea, takePost, WHY_NOT } from '../lib/seabattle.svelte';
  import { myShip, ships, waterName } from '../lib/ships.svelte';
  import { sky } from '../lib/clime.svelte';
  import { figureOf, loadFigures } from '../lib/figures.svelte';
  import { outfit, wornOf } from '../lib/gearslots';
  import { heroUrl } from '../lib/stage';
  import type { BattleLine } from '../lib/types';

  const b = $derived(seaFight.now), st = $derived(b?.st);
  const c = $derived(game.me!.character);
  const captain = $derived(b?.captain === c.id);
  const ship = $derived((ships.state?.ships ?? []).find((s) => s.id === b?.ship) ?? (myShip()?.id === b?.ship ? myShip() : null));
  const beast = $derived(b?.foe.sort === 'beast'), duel = $derived(!!b?.duel);
  const no = (p: Post, o: string) => (!st ? null : duel ? duelCannot(st, p, o) : cannot(st, p, o));
  const say = $derived(duel ? DUEL_ORDER : ORDER);
  const plan = $derived(!st?.plan ? null : duel ? DUEL_PLAN[st.plan as keyof typeof DUEL_PLAN] : PLAN[st.plan as keyof typeof PLAN]);

  $effect(() => startSea());
  // The hero sails, and no time says when the ship arrives: it is in a battle.
  const met = $derived((c.action === 'sail' && !c.action_ends_at) || myShip()?.state === 'battle');
  $effect(() => { if (met) void loadSea(); });
  // Once after the game was opened: how the battle ended that the mates fought alone.
  let asked = false;
  $effect(() => { if (!asked && ships.state && (ships.state.aboard || ships.state.ships.length)) { asked = true; if (!met) void loadSea(); } });

  let now = $state(serverNow());
  $effect(() => { if (b?.status !== 'active') return; now = serverNow(); const t = setInterval(() => (now = serverNow()), 500); return () => clearInterval(t); });
  const left = $derived(b ? secsLeft(b, now) : 0);
  let late = 0;
  $effect(() => { if (b?.status === 'active' && b.turn_ends_at && left <= 0 && now - late > 2500 && !document.hidden) { late = now; void loadSea(); } });

  // Two crews wait for each other: whoever has spoken looks often whether the others have, too. (The nudge from the server is quicker, but it can get lost.)
  const waits = $derived(!duel || b?.status !== 'active' ? 0 : b.ready ? 3000 : 8000);
  $effect(() => { if (waits) return whileSeen(loadSea, waits); });

  // ---- the fight on their deck has its own window ----
  const deckFight = $derived(game.lastBattle?.mode === 'manual' && game.monsters.find((m) => m.id === game.lastBattle?.monster_id)?.zone_id === 'corsair_deck');
  const onDeck = $derived((b?.status === 'boarding' && b.fighting && !!game.me?.battle) || !!game.me?.battle || deckFight || c.action === 'pvp');
  let sent = 0;
  $effect(() => { if (b?.status === 'boarding' && !duel && b.fighting && b.fight && sent !== b.fight) { sent = b.fight; game.wantTab = 'adventure'; game.fightShow++; } });
  const fightOn = $derived(!!game.me?.battle || c.action === 'pvp');
  // Whoever only watches looks every few seconds how it goes. (Two plain yes-or-no values: asking on every new answer would never stop asking.)
  const boarding = $derived(b?.status === 'boarding');
  $effect(() => { if (!boarding || fightOn) return; void loadSea(); return whileSeen(loadSea, 4000); });

  // ---- what the last turn took ----
  let was: { id: number; turn: number; end: unknown; mh: number; ms: number; mc: number; fh: number; fs: number; fc: number } | null = null;
  let fx = $state.raw<SeaFx | null>(null);
  $effect(() => {
    if (!b || !st) return;
    if (was && was.id === b.id && (was.turn !== st.turn || was.end !== st.end)) {
      const d = (x: number, y: number, t: string) => (Math.round(x - y) ? [`${x > y ? '+' : '−'}${Math.abs(Math.round(x - y))} ${t}`] : []);
      fx = { n: (fx?.n ?? 0) + 1, shots: st.shots ?? [],
        me: [...d(st.mh, was.mh, __t('hull')), ...d(st.ms, was.ms, __t('sails')), ...d(st.mc, was.mc, __t('crew'))],
        foe: [...d(st.fh, was.fh, beast ? __t('body') : __t('hull')), ...d(st.fs, was.fs, beast ? b.foe.limb.toLowerCase() : __t('sails')), ...d(st.fc, was.fc, beast ? __t('rage') : __t('crew'))] };
      pick = {};
    } else if (was?.id !== b.id) { fx = null; pick = {}; }
    was = { id: b.id, turn: st.turn, end: st.end, mh: st.mh, ms: st.ms, mc: st.mc, fh: st.fh, fs: st.fs, fc: st.fc };
  });

  // ---- the orders ----
  let pick = $state<Partial<Orders>>({});
  const holder = (p: Post) => b?.posts[p];
  const mine = (p: Post) => holder(p)?.id === c.id || (captain && !(holder(p)?.awake));
  const orders = $derived.by((): Orders => {
    const o: Record<string, string> = { helm: 'side', guns: 'round', deck: 'fix', board: duel && no('board', 'shoot') ? 'repel' : 'shoot' };
    if (st) for (const p of POSTS) {
      const mates = b?.mates?.[p];
      for (const want of [pick[p], b?.orders[p], p === 'board' && mates === 'board' ? 'shoot' : mates]) if (want && !no(p, want)) { o[p] = want; break; }
    }
    return o as unknown as Orders;
  });
  const sk = $derived(b?.skill ?? {});
  const own = $derived(POSTS.filter(mine));
  const waiting = $derived([...POSTS.map(holder).filter((h) => h && h.awake && !h.ready && h.id !== c.id).map((h) => h!.name), ...(duel && b?.foe.awake && !b.foe.ready ? [__t('the crew of {0}', [b.foe.name])] : [])]);
  const send = () => { if (b) void giveOrders(b, Object.fromEntries(own.filter((p) => !no(p, orders[p])).map((p) => [p, orders[p]]))); };

  const part = (gun: string) => (gun === 'round' ? (beast ? __t('body') : __t('hull')) : gun === 'chain' ? (beast ? (b?.foe.limb ?? '').toLowerCase() : __t('sails')) : beast ? __t('rage') : __t('crew'));
  /** What an order would do this turn, in a few letters. */
  function does(p: Post, o: string): string {
    if (!st) return '';
    if (duel) {
      if (p === 'guns') return `−${Math.round(st.blow?.[o as Orders['guns']]?.[Math.min(3, st.d)] ?? 0)} ${part(o)}`;
      if (p === 'helm') return o === 'side' ? __t('+{0}% volley', [Math.round(45 + 100 * (st.fx.side ?? 0) + 50 * (sk.helm ?? 0))]) : o === 'dodge' ? __t('less harm') : o === 'away' && st.d === 3 ? __t('escape') : o === 'close' && st.d === 0 ? __t('stay with them') : DIST_S[Math.max(0, Math.min(3, st.d + (o === 'close' ? -1 : 1)))].toLowerCase();
      if (p === 'deck') return o === 'fix' ? __t('+{0} hull', [duelMended(st, 'fix', sk)]) : o === 'mend' ? __t('+{0} sails', [duelMended(st, 'mend', sk)]) : __t('a third less');
      return o === 'shoot' ? dNext > 1 ? __t('if near enough') : `−${Math.round(shots(sk))} ${__t('crew')}` : o === 'hook' ? __t('hold them') : o === 'board' ? __t('a deck fight') : st.hook ? __t('cut the ropes') : __t('if they come');
    }
    if (p === 'guns') return `−${Math.round(volley(st, orders, o as Orders['guns'], sk))} ${part(o)}`;
    if (p === 'helm') return o === 'side' ? __t('+{0}% volley', [Math.round(45 + 100 * (st.fx.side ?? 0) + 50 * (sk.helm ?? 0))]) : o === 'dodge' ? __t('half harm') : o === 'away' && st.d === 3 ? __t('escape') : DIST_S[Math.max(0, Math.min(3, st.d + (o === 'close' ? -1 : 1)))].toLowerCase();
    if (p === 'deck') return o === 'fix' ? __t('+{0} hull', [mended(st, 'fix', sk)]) : o === 'mend' ? __t('+{0} sails', [mended(st, 'mend', sk)]) : __t('a third less');
    return o === 'shoot' ? `−${Math.round(shots(sk))} ${beast ? __t('rage') : __t('crew')}` : o === 'hook' ? DIST_S[0].toLowerCase() : o === 'board' ? __t('a deck fight') : st.plan === 'boardme' || st.plan === 'snap' ? __t('now!') : __t('no need');
  }
  const harm = $derived.by(() => {
    if (!st) return '';
    const h = duel ? duelHarm(st, orders, sk) : answer(st, orders, sk);
    return ([[h.hull, __t('hull')], [h.sails, __t('sails')], [h.crew, __t('crew')]] as [number, string][]).filter(([n]) => n >= 0.5).map(([n, t]) => `−${Math.round(n)} ${t}`).join(', ');
  });
  const dNext = $derived(!st ? 0 : duel ? duelNext(st, orders) : distanceAfter(st, orders));
  /** Where they are at the end of the turn: the Maw draws everybody one step closer. */
  const dThen = $derived(st?.plan === 'maw' ? Math.max(0, dNext - 1) : dNext);
  /** What goes out of the own guns this turn: they were loaded in the turn before. */
  const mineNow = $derived(duel && st?.load && dNext <= 3 ? `−${Math.round(duelVolley(st, orders.helm, st.load, dNext, sk))} ${part(st.load)}` : '');
  const faster = $derived(!duel || !st ? '' : st.pace >= 1.06 ? __t('Your ship is faster.') : st.pace <= 0.94 ? __t('Their ship is faster.') : __t('Both ships are equally fast.'));

  // v0.39.5: whoever stands at a post stands on the deck, too, in the gear they wear.
  const myFigure = $derived(game.me ? heroUrl({ race: c.race, look: c.portrait }, outfit(wornOf(game.me.inventory))) : null);
  $effect(() => { if (b) void loadFigures(POSTS.map((p) => b.posts[p]).filter((h) => h && h.id !== c.id).map((h) => h!.name)); });
  const onPosts = $derived(POSTS.flatMap((post) => { const h = b?.posts[post], url = !h ? null : h.id === c.id ? myFigure : figureOf(h.name); return url ? [{ post, url }] : []; }));

  const bars = $derived(!st || !b ? [] : [
    { who: b.ship_name, rows: [[__t('Hull'), st.mh, 100], [__t('Sails'), st.ms, 100], [__t('Crew'), st.mc, st.m0]] as [string, number, number][] },
    { who: b.foe.name, rows: [[beast ? __t('Body') : __t('Hull'), st.fh, st.xh], [beast ? b.foe.limb : __t('Sails'), st.fs, st.xs], [beast ? __t('Rage') : __t('Crew'), st.fc, st.xc]] as [string, number, number][] },
  ]);
  const log = $derived([...(st?.log ?? [])].reverse());
  const show = $derived(seaFight.open && !seaWin.hidden && !onDeck);
  const over = $derived(b?.status === 'over'), end = $derived(!b || !over || !st?.end ? null : duel ? DUEL_END[st.end as keyof typeof DUEL_END] : (b.leviathan ? MAW_END[st.end] : null) ?? END[st.end as keyof typeof END]);
  const place = (id: string | null | undefined) => game.zones.find((z) => z.id === id)?.name ?? '';
  const goods = $derived(Object.entries(b?.loot.res ?? {}));
  function put() { if (over) closeSea(); else { seaWin.hidden = true; game.wantTab = 'adventure'; } }
  function keys(e: KeyboardEvent) { if (e.key === 'Escape' && !(e.target as HTMLElement).closest('.info-c')) { e.stopPropagation(); put(); } }
  let win = $state<HTMLDivElement>();
  $effect(() => { if (show && win && !win.contains(document.activeElement)) win.focus(); });
</script>

{#if show && b && st}
  <div class="sea-backdrop" role="presentation">
    <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
    <div class="panel seawin" role="dialog" aria-modal="true" aria-label="A battle at sea" tabindex="-1" {@attach holdFocus} bind:this={win} onkeydown={keys}>
      <div class="head">
        <div class="ttl"><h2>{b.foe.name}</h2><span class="small muted">{#if duel}{b.foe.title}, captain {b.foe.captain}, lv {b.foe.level}{#if b.foe.guild}{' '}[{b.foe.guild}]{/if}{:else}{b.foe.title === b.foe.name ? '' : `${b.foe.title}, `}lv {b.level}{/if}{' · '}{waterName(b.water)}</span></div>
        {#if !over && duel}<Info label="How a battle works">
          <p><strong>Both crews give their orders at the same time.</strong> You see what they have in their guns, and they see what is in yours. What their helmsman and their boarders do you only see when it happens.</p>
          <p><strong>The guns fire what was loaded in the turn before.</strong> What you order now is fired in the next turn.</p>
          <p><strong>The faster ship decides</strong> whether you come nearer or not. Torn sails make a ship slow. From more than three steps away a ship is gone.</p>
          <p><strong>The winner takes a quarter of the cargo</strong>, as much as fits, and the bounty on the captain. A ship beaten with the guns leaves half of that to the sea. The beaten ship is towed to a port and is safe for two hours.</p>
          <p>Heroes at a post do better than the mates. Whoever says nothing in time leaves it to them. After twenty turns it gets dark, and everybody goes home.</p>
        </Info>{:else if !over}<Info label="How a battle works">
          <p><strong>Three things can break on a ship:</strong> the hull, the sails and the crew. Break the hull and she sinks: you fish out half of her cargo. Take the crew and she strikes her flag, or storm her deck: the whole cargo is yours. A beast has a body, something it grabs with, and rage.</p>
          <p><strong>You always see what comes next.</strong> Every turn each post gets one order, then everything happens at once: the helm, the boarders, the guns, the deck, and at last what they said they would do.</p>
          <p><strong>Heroes make a difference.</strong> A post with a hero does better than one with mates, up to a quarter. Posts without a hero listen to the captain. Whoever says nothing in time leaves it to the mates.</p>
          <p>A beaten ship is towed to the nearest port. It is never lost, but a part of its cargo is.</p>
        </Info>{/if}
        <button class="small" onclick={put}>{over ? __t('Close') : screen.phone ? __t('Map') : __t('Look at the map')}</button>
      </div>

      <div class="scene" class:short={over}><SeaScene {st} {ship} foe={duel && b.foe.hull ? { hull: b.foe.hull, build: b.foe.build!, parts: b.foe.parts! } : null} night={ships.state?.night} rain={['rain', 'storm'].includes(sky()?.weather ?? '')} {fx} heroes={onPosts} />
        <span class="gauge" title={DIST[st.d]}><span aria-hidden="true">{#each [0, 1, 2, 3] as d (d)}<i class:on={d <= st.d}></i>{/each}</span> {DIST[st.d]}</span></div>

      <div class="vs" class:huge={!!b.leviathan}>
        {#each bars as x, i (i)}
          <div class="who">
            <strong class="small wn">{x.who}</strong>
            {#each x.rows as [t, v, max]}
              <div class="m small"><span class="muted">{t}</span><span class="track" class:low={v / max < 0.3}><span style="width:{Math.max(0, Math.min(100, (100 * v) / max))}%"></span></span><span class="n">{Math.round(v)}</span></div>
            {/each}
          </div>
        {/each}
      </div>

      {#if b.leviathan?.ships.length}
        <p class="small fleet"><strong>{__t('One beast, one body.')}</strong> {__t('All ships fight the same Leviathan:')} {#each b.leviathan.ships as s, i (s.id)}{i ? ', ' : ''}<span class:good={s.id === b.ship}>{s.name} <span class="muted">−{Math.round(s.hurt).toLocaleString()}{s.fights ? '' : ` ${__t('(gone)')}`}</span></span>{/each}.</p>
      {/if}

      {#if end}
        <div class="end" class:win={end.good === true} class:loss={end.good === false}>
          {#if b.away}<p class="small muted">Nobody aboard was awake, so the mates saw to it.</p>{/if}
          {#if duel && b.gank && b.mine}<p class="small muted">Their captain was so far below you that there was nothing to win.</p>{/if}
          <h3>{beast && !b.leviathan && st.end === 'fled' ? __t('You got away from it') : end.title}</h3>
          <p class="small">{end.text}</p>
          <ul class="loot">
            {#if b.loot.gold}<li>💰 {duel ? __t('Bounty: {0} gold', [b.loot.gold.toLocaleString()]) : __t('{0} gold', [b.loot.gold.toLocaleString()])}</li>{/if}
            {#if b.loot.xp}<li>+{b.loot.xp.toLocaleString()} XP</li>{/if}
            {#if b.loot.sailing}<li>+{b.loot.sailing} Sailing</li>{/if}
            {#each goods as [id, n] (id)}<li>{n} × {game.resources[id]?.name ?? id}</li>{/each}
          </ul>
          {#if goods.length}<p class="small muted">The materials are in the hold.{#if b.loot.gone}{' '}{plural(b.loot.gone, 'piece', 'pieces')} did not fit and went back to the sea.{/if}</p>
          {:else if end.good === false && b.loot.gone}<p class="small bad">{plural(b.loot.gone, 'piece', 'pieces')} of the cargo are gone.</p>{/if}
          <p class="small">{#if b.loot.men}{plural(b.loot.men, 'sailor', 'sailors')} will not come back.{' '}{/if}{#if b.loot.port}You are in {place(b.loot.port)}. The shipyard repairs the hull.{:else if b.loot.on}The voyage goes on.{:else}The ship lies at anchor.{/if}</p>
          <div class="row"><button class="primary" onclick={closeSea}>Go on</button></div>
        </div>
      {:else if b.status === 'boarding'}
        <p class="plan"><span class="ic" aria-hidden="true">⚔</span><span>{duel ? __t('The heroes of both ships fight on the deck. The ships lie side by side until that is over.') : __t('Your friends fight on the enemy deck. The ships lie side by side until that is over.')}</span></p>
      {:else if plan}
        <p class="plan" aria-live="polite"><span class="ic" aria-hidden="true">{plan.icon}</span><span><strong>{plan.says}</strong> <span class="small muted help">{plan.help}</span>
          <span class="small sum">{#if harm}With these orders: <span class="bad">{harm}</span>.{:else}With these orders nothing hurts you.{/if}{#if duel}{#if mineNow}{' '}Your guns: <span class="good">{mineNow}</span>.{/if}{' '}<span class="muted">{faster}{#if b.foe.awake === 0}{' '}Nobody over there is awake.{/if}{#if b.foe.ready && !b.ready}{' '}They have given their orders and wait for you.{/if}</span>{:else if dThen !== st.d}{' '}<span class="muted">Then: {DIST[dThen].toLowerCase()}.</span>{/if}</span></span><span class="helpi"><Info label="What to do about it"><p>{plan.help}</p></Info></span></p>

        <div class="posts">
          {#each POSTS as p (p)}
            {@const h = holder(p)}
            {@const my = mine(p)}
            <div class="post" class:my role="group" aria-label={POST[p].name}>
              <div class="ph small"><strong>{POST[p].icon} {duel && p === 'guns' ? __t('Load next') : POST[p].name}</strong>
                <span class="muted">{#if h?.id === c.id}you{#if sk[p]}{' '}+{Math.round(100 * sk[p])}%{/if}{:else if h?.awake}{h.name}{#if h.ready}{' '}✓{/if}{:else}the mates{/if}</span>
                {#if (!h || !h.awake) && h?.id !== c.id}<button class="link small go" disabled={game.busy} onclick={() => void takePost(p)} title="A hero at a post does better than the mates">stand here</button>{/if}
                <Info label={POST[p].name}><p>{POST[p].what}</p>{#each ORDERS[p] as o (o)}<p><strong>{say[p][o].name}.</strong> {say[p][o].what}</p>{/each}</Info></div>
              {#if p === 'guns' && !b.armed}
                <p class="small muted noguns">This ship has no guns. The shipyard of any port casts some.</p>
              {:else}
                <div class="os" style="--n:{ORDERS[p].length}">
                  {#each ORDERS[p] as o (o)}
                    {@const not = no(p, o)}
                    {@const on = (my || h?.ready) && !not && orders[p] === o}
                    <button class:on aria-pressed={on} disabled={!my || !!not || b.ready || game.busy} title={say[p][o].what} onclick={() => (pick = { ...pick, [p]: o })}>
                      <span class="o">{p === 'board' && o === 'shoot' && beast ? __t('Harpoons') : say[p][o].name}</span>
                      <span class="e">{not ? WHY_NOT[not] : does(p, o)}</span></button>
                  {/each}
                </div>
              {/if}
            </div>
          {/each}
        </div>

        <div class="give">
          {#if b.ready}<span>{#if waiting.length}Waiting for {waiting.join(', ')}…{:else}…{/if}</span>
          {:else if own.length}<button class="primary" disabled={game.busy} onclick={send}>{own.length > 1 ? __t('Give the orders') : __t('Give the order')}</button>
          {:else}<span class="small">Choose a post, or watch.</span>{/if}
          <span class="time" class:low={left <= 10}><span class="track"><span style:transform="scaleX({Math.min(1, left / 45)})"></span></span><span class="n">{left}</span></span>
          <span class="small muted">Turn {st.turn}</span>
        </div>
      {/if}

      {#if log.length}
        <ul class="log small" aria-live="polite">
          {#each log as l, i (i)}{#if i === 0 || log[i - 1].t !== l.t}<li class="t">Turn {l.t}</li>{/if}<li class={l.w}>{logLine(l as unknown as BattleLine)}</li>{/each}
        </ul>
      {/if}
    </div>
  </div>
{:else if b && b.status !== 'over' && seaWin.hidden && !onDeck}
  <button class="sea-pill" onclick={() => (seaWin.hidden = false)}>⚔ Back to the battle: {b.foe.name}{#if b.status === 'active'}{' · '}{left} s{/if}</button>
{/if}

<style>
  .sea-backdrop { position: fixed; inset: 0; z-index: 40; background: rgba(8, 7, 5, 0.72); display: grid; place-items: center; padding: 0.8rem; }
  .seawin { --foot: var(--s-4); width: min(880px, 100%); max-height: calc(100dvh - 1.6rem); overflow-y: auto; display: grid; grid-template-columns: minmax(0, 1fr); grid-auto-rows: max-content; gap: 0.55rem; outline: none; }
  .head { display: flex; align-items: center; gap: 0.5rem; }
  .ttl { flex: 1; min-width: 0; display: flex; flex-wrap: wrap; align-items: baseline; gap: 0 0.6rem; }
  h2, h3, .seawin p { margin: 0; }
  .scene { position: relative; height: clamp(150px, 30dvh, 270px); border-radius: 10px; overflow: hidden; }
  .gauge { position: absolute; left: 0.5rem; bottom: 0.45rem; padding: 0.1rem 0.6rem; border-radius: 999px; background: rgba(12, 20, 24, 0.72); color: #eef6f1; font-size: max(0.82rem, var(--fs-min)); }
  .gauge i { display: inline-block; width: 9px; height: 9px; margin-right: 3px; border-radius: 50%; border: 1px solid #ffd36b; }
  .gauge i.on { background: #ffd36b; }
  .vs { display: grid; grid-template-columns: 1fr 1fr; gap: 0.4rem 1.2rem; }
  .who { min-width: 0; display: grid; gap: 0.1rem; }
  .who strong { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .m { display: grid; grid-template-columns: 5em 1fr 2.2em; align-items: center; gap: 0.4rem; line-height: 1.3; }
  .m > .muted { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .huge .m { grid-template-columns: 5em 1fr 2.7em; }
  .track { height: 8px; border-radius: 4px; background: rgba(255, 255, 255, 0.09); overflow: hidden; }
  .track > span { display: block; height: 100%; background: var(--accent); transition: width 0.6s ease-out; }
  .m .track > span { background: var(--good); }
  .m .track.low > span { background: var(--bad); }
  .n { font-variant-numeric: tabular-nums; text-align: right; }
  .helpi { display: none; }
  .plan { display: flex; gap: 0.6rem; align-items: center; padding: 0.5rem 0.7rem; border-radius: 10px; background: color-mix(in srgb, var(--bad) 12%, var(--panel-2)); border: 1px solid color-mix(in srgb, var(--bad) 35%, var(--line)); }
  .ic { font-size: 1.5rem; line-height: 1; }
  .sum { display: block; }
  .posts { display: grid; grid-template-columns: 1fr 1fr; gap: 0.55rem 0.9rem; }
  .post { min-width: 0; display: grid; align-content: start; gap: 0.2rem; }
  .ph { display: flex; align-items: center; gap: 0.45rem; min-height: 1.6rem; }
  .ph .muted { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .go { min-height: 0; padding: 0 0.2rem; }
  .os { display: grid; grid-template-columns: repeat(var(--n), minmax(0, 1fr)); gap: 0.3rem; }
  .os button { display: grid; align-content: center; justify-items: center; gap: 0.1rem; min-height: 3.3rem; padding: 0.25rem 0.2rem; line-height: 1.15; white-space: normal; text-align: center; hyphens: auto; }
  .os .o { font-weight: 600; font-size: max(0.86rem, var(--fs-min)); }
  .os .e { font-size: max(0.74rem, var(--fs-min)); color: var(--muted); }
  .os button.on { border-color: var(--accent); background: var(--chosen); }
  .os button.on .e { color: inherit; }
  .os button.on:disabled { opacity: 0.85; }
  .noguns { padding: 0.6rem 0; }
  .give { display: flex; align-items: center; gap: 0.8rem; position: sticky; bottom: 0; background: var(--panel); padding: 0.3rem 0; }
  /* The row of the order sticks to the very edge of the window, so nothing shows under it: the room that the window leaves at the bottom
     moves to whatever is last. (v0.42.6 painted a band under the row instead, and that hid the newest lines of the log.) */
  .seawin:has(> .give) { padding-bottom: 0; }
  .seawin:has(> .give) > :last-child { margin-bottom: var(--foot); }
  .seawin > .give:last-child { margin-bottom: 0; padding-bottom: var(--foot); }
  .give button { min-width: 11rem; }
  .time { flex: 1; display: flex; align-items: center; gap: 0.5rem; }
  .time .track { flex: 1; }
  .time .track > span { transform-origin: left; transition: transform 0.6s ease-out; will-change: transform; }
  .time.low .track > span { background: var(--bad); }
  .time.low .n { color: var(--bad-text); }
  .log { list-style: none; margin: 0; padding: 0.4rem 0.6rem; max-height: 11rem; overflow: auto; background: var(--bg); border-radius: 8px; }
  .log .t { color: var(--muted); font-size: max(0.72rem, var(--fs-min)); margin-top: 0.3rem; }
  .log .foe { color: #e0a090; } .log .loss { color: var(--bad-text); } .log .win { color: var(--accent); } .log .heal { color: var(--good); } .log .info { color: var(--muted); }
  .end { display: grid; gap: 0.4rem; padding: 0.7rem 0.9rem; border-radius: 10px; background: rgba(255, 255, 255, 0.05); }
  .end.win { background: rgba(201, 161, 74, 0.16); } .end.win h3 { color: var(--accent); }
  .end.loss { background: rgba(208, 100, 79, 0.12); } .end.loss h3 { color: var(--bad-text); }
  .loot { list-style: none; margin: 0; padding: 0; display: flex; flex-wrap: wrap; gap: 0.3rem; }
  .loot li { padding: 0.15rem 0.6rem; border-radius: 999px; background: var(--panel-2); border: 1px solid var(--line); }
  .sea-pill { position: fixed; left: 50%; transform: translateX(-50%); bottom: 1rem; z-index: 39; border-color: var(--accent); color: var(--accent); background: var(--panel-2); border-radius: 999px; padding: 0.5rem 1rem; box-shadow: 0 4px 16px rgba(0, 0, 0, 0.55); }
  @media (max-width: 860px) {
    .sea-backdrop { padding: 0; place-items: stretch; background: var(--bg); }
    .seawin { --foot: calc(0.4rem + env(safe-area-inset-bottom)); width: 100%; height: 100dvh; max-height: none; border: 0; border-radius: 0; gap: 0.4rem; padding: calc(0.45rem + env(safe-area-inset-top)) calc(0.7rem + var(--notch-r)) calc(0.4rem + env(safe-area-inset-bottom)) calc(0.7rem + var(--notch-l)); align-content: start; }
    .scene { height: clamp(96px, 17dvh, 170px); }
    .vs { gap: 0.3rem 0.8rem; }
    .ttl { display: block; }
    .ttl h2, .ttl span { display: block; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    .ttl h2 { font-size: 1.1rem; line-height: 1.2; }
    .wn, .help { display: none; }
    .helpi { display: block; margin-left: auto; }
    /* v0.40.3: with the biggest text the names had left no room for the bars. */
    .m { grid-template-columns: calc(5.4em / var(--fs-scale, 1)) minmax(1.2rem, 1fr) 2.1em; gap: 0.3rem; line-height: 1.2; }
    .huge .m { grid-template-columns: 4.6em 1fr 2.5em; }
    .ph { min-height: 0; height: 1.5rem; }
    .os button { padding: 0.15rem 0.1rem; }
    .os .o { font-size: max(0.8rem, var(--fs-min)); }
    .give { gap: 0.5rem; } .give button { min-width: min(11rem, 52vw); } .give > .muted { white-space: nowrap; }
    .posts { grid-template-columns: 1fr; gap: 0.2rem; }
    .post { gap: 0.1rem; }
    .os button { min-height: 2.7rem; }
    .plan { padding: 0.25rem 0.55rem; }
    .gauge { left: 0.3rem; bottom: 0.3rem; }
    .plan .ic { font-size: 1.3rem; }
    .sea-pill { bottom: calc(4.6rem + env(safe-area-inset-bottom)); }
  }
  /* A tablet held upright has the room: a larger picture, the names of the ships and the words about their plan. */
  @media (max-width: 860px) and (min-width: 600px) and (min-height: 900px) {
    .scene { height: clamp(220px, 26dvh, 320px); }
    .wn { display: block; }
    .help { display: inline; }
    .helpi { display: none; }
    .log { max-height: 18rem; }
  }
</style>
