<script lang="ts">
  /**
   * v0.35.4: the place of a Marshal in a fight: the Command they have, the three orders with their price, and below them what the subclass
   * brings: the banner of a Linebreaker, or the map with the plan of a Tactician. Used by the fight screen and by the ring.
   */
  import type { ClassMech } from '../lib/classmech';
  import {
    COMMAND_MAX, FOCUS_MAX, ORDER_LEVEL, VOID_COST, bannerDmg, bannerGuard, bannerTurns, chargeBlow, focusNow, focusPct, freePct, isBanner, isCharge, isPlan, isPlant, isVoid,
    kitRefuse, orderCost, orderRefuse, planEnd, planKinds, shieldPct, stepPct, strikePct, type Banner, type Focus, type Order, type Step,
  } from '../lib/command';
  import { __t, plural } from '../lib/i18n/index.svelte';
  import type { Skill } from '../lib/types';
  import Info from './Info.svelte';

  let { cm, turn, level, banner = null, mine = false, pets = null, allies = [], focus = null, omen = null, ring = false, kit, cd, busy = false, live = true, onact }: {
    cm: ClassMech; /** the turn (the round in the ring) */ turn: number; level: number;
    /** the banner your side stands by */ banner?: Banner | null; /** is it your own? */ mine?: boolean;
    /** who follows you and can strike, by name */ pets?: string | null; /** heroes who hear you */ allies?: { id: string; name: string }[];
    /** the mark of Focus! on the foe in front */ focus?: Focus | null; /** the blow it has announced for this turn */ omen?: string | null; ring?: boolean;
    /** the skills in no slot: the banner and the charge, or Countermand */ kit: Skill[]; cd: (id: string) => number;
    busy?: boolean; /** is it your turn? */ live?: boolean; onact: (a: `order:${string}` | `plan:${string}` | `skill:${string}`) => void;
  } = $props();

  const n = $derived(cm.n ?? 0);
  // --- Orders ---------------------------------------------------------------------------------
  /** Whom Strike! is for: what you picked last, as long as they can hear it. */
  let picked = $state<string | null>(null);
  const who = $derived([
    { id: 'me', name: __t('Me') }, ...(pets ? [{ id: 'pet', name: pets }] : []), ...allies.map((a) => ({ id: `a:${a.id}`, name: a.name })),
    ...(mine && (allies.length || pets) ? [{ id: 'all', name: __t('Everybody') }] : []),
  ]);
  const tg = $derived(who.some((w) => w.id === picked) ? picked! : who.some((w) => w.id === 'pet') ? 'pet' : 'me');
  const no = (o: Order) => orderRefuse(cm, o, o === 'strike' ? tg : 'me', turn, level, mine, !!pets);
  function because(o: Order): string {
    const r = no(o);
    return r === 'level' ? __t('from level {0}', [ORDER_LEVEL[o]]) : r === 'once' ? __t('one order a turn') : r === 'command' ? __t('needs {0} Command', [orderCost(o, tg)]) : r ? __t('nobody hears it') : '';
  }
  const hands = $derived(focusNow(focus, turn));
  const strikeText = $derived.by(() => {
    const more = strikePct(cm) > 0 ? ` · ${__t('+{0}% damage', [strikePct(cm)])}` : '';
    return (tg === 'me' ? __t('you act once more') : tg === 'pet' ? __t('strikes at once, once more') : tg === 'all' ? __t('everybody acts once more') : __t('one more action')) + more;
  });
  const orders = $derived<{ o: Order; name: string; key: string; text: string }[]>([
    { o: 'strike', name: 'Strike!', key: 'C', text: strikeText },
    { o: 'shields', name: 'Shields up!', key: 'X', text: mine && (allies.length > 0) ? __t('everybody guards, and a shield of {0}% HP', [shieldPct(cm)]) : __t('you guard, and a shield of {0}% HP', [shieldPct(cm)]) },
    { o: 'focus', name: 'Focus!', key: 'F', text: hands ? __t('{0} on it: +{1}%', [plural(hands.hands, 'hand', 'hands'), hands.pct]) : __t('every new hand on the foe: +{0}%', [focusPct(cm)]) },
  ]);
  const give = (o: Order) => onact(o === 'strike' ? `order:strike@${tg}` : `order:${o}`);

  // --- The skills in no slot -------------------------------------------------------------------
  const plant = $derived(kit.find(isPlant)), charge = $derived(kit.find(isCharge)), voids = $derived(kit.find(isVoid));
  const refuse = (s: Skill) => kitRefuse(cm, s, cd(s.id), banner, turn, mine);
  function reason(s: Skill): string {
    const r = refuse(s);
    return r === 'cd' ? __t('ready in {0}', [cd(s.id)]) : r === 'one' ? __t('a banner stands already') : r === 'none' ? __t('no banner of yours') : r === 'young' ? __t('from the next turn') : r === 'command' ? __t('needs {0} Command', [isPlant(s) ? 1 : VOID_COST]) : '';
  }
  const stood = $derived(bannerTurns(banner, turn));

  // --- The plan ----------------------------------------------------------------------------------
  const STEPS: Record<Step, { name: string; next: Step }> = { a: { name: 'Attack', next: 's' }, s: { name: 'Skill', next: 'g' }, g: { name: 'Defend', next: 'a' } };
  /** The plan being written; it starts as the one you wrote last. */
  let draft = $state<Step[]>((() => { try { const v = localStorage.getItem('tv-plan') ?? ''; return (/^[asg]{3}$/.test(v) ? v : 'sga').split('') as Step[]; } catch { return ['s', 'g', 'a'] as Step[]; } })());
  const turnStep = (i: number) => { draft = draft.map((s, j) => (j === i ? STEPS[s].next : s)); };
  function write() { const pl = draft.join(''); try { localStorage.setItem('tv-plan', pl); } catch { /* private mode */ } onact(`plan:${pl}`); }
  const pl = $derived(cm.pl ?? '');
  const at = $derived(cm.ps ?? 0);
  const judged = $derived(cm.la === turn);
  function ends(p: string): string {
    const e = planEnd(cm, p);
    const c = __t('+{0} Command', [e.command]);
    return `${e.k === 'a' ? __t('a blow of {0}% of attack', [e.n]) : e.k === 's' ? __t('+{0}% mana, and every skill ready {1} sooner', [e.n, plural(e.m, 'turn', 'turns')]) : __t('a shield of {0}% HP and +{1}% HP', [e.n, e.m])} · ${c}`;
  }
  const now = $derived.by(() => {
    if (!pl) return '';
    if (judged) return __t('This turn went as planned. Next turn: {0}.', [__t(STEPS[(pl[at] ?? 'a') as Step].name)]);
    const s = (pl[at] ?? 'a') as Step;
    if (s === 'g') return omen ? __t('Now Defend. You saw it coming: {0}% of the blow is gone, and you gain 2 Command.', [ring ? 40 : 60]) : __t('Now Defend: a shield of 6% HP.');
    return s === 'a' ? __t('Now Attack: +{0}% damage.', [stepPct(cm)]) : __t('Now a skill: +{0}% damage.', [stepPct(cm)]);
  });

  function onKey(e: KeyboardEvent) {
    const t = e.target as HTMLElement | null;
    if (!live || busy || e.ctrlKey || e.metaKey || e.altKey || (t && (t.tagName === 'INPUT' || t.tagName === 'TEXTAREA'))) return;
    const k = e.key.toUpperCase(), o = orders.find((x) => x.key === k);
    if (o) { if (!no(o.o)) { e.preventDefault(); give(o.o); } return; }
    if (k === 'V') { const s = voids ?? (mine ? charge : plant); if (s && !refuse(s)) { e.preventDefault(); onact(`skill:${s.id}`); } }
  }
</script>

<svelte:window onkeydown={onKey} />

{#snippet pennant(on: boolean, size = 18)}<svg class="pen" class:on viewBox="0 0 20 24" width={size * 0.84} height={size} aria-hidden="true"><path d="M3 23V1.500" class="pole" /><path d="M3.500 2.500h15l-4.200 4.500 4.200 4.500h-15z" class="cloth" /></svg>{/snippet}
{#snippet price(c: number)}<span class="price" title={__t('{0} Command', [c])}>{#each { length: c } as _}{@render pennant(true, 13)}{/each}</span>{/snippet}
{#snippet step(s: Step)}
  <svg viewBox="0 0 32 32" width="26" height="26" aria-hidden="true">
    {#if s === 'a'}<path d="M26 3l3 0 0 3L14 21l-3-3z" /><path d="M8 15l9 9-2 2-3-2-4 5-3-3 5-4-3-3z" />
    {:else if s === 's'}<path d="M16 2l3.500 10.500L30 16l-10.500 3.500L16 30l-3.500-10.500L2 16l10.500-3.500z" />
    {:else}<path d="M16 2l11 4v9c0 7-4.500 12-11 15C9.500 27 5 22 5 15V6z" />{/if}
  </svg>
{/snippet}

<div class="command">
  <div class="top">
    <div class="pens" role="img" aria-label={__t('Command {0} of {1}', [n, COMMAND_MAX])}>{#each { length: COMMAND_MAX } as _, i}{@render pennant(i < n, 30)}{/each}</div>
    <div class="say">
      <strong>{__t('Command')}</strong> <span class="num">{n}/{COMMAND_MAX}</span><Info label="Command"><p>You gain 1 Command every turn, 5 at most, and start a fight with 2. An order costs Command and no turn, and you can give one order a turn.</p><p><strong>Strike!</strong> somebody acts once more: you for 3, your companion or a hero of your party for 2. By your own banner everybody hears it, for 4. <strong>Shields up!</strong> (level 4) guards you this turn and gives a shield. <strong>Focus!</strong> (level 8) turns every hand to one foe, for this turn and the next two: each new hand that strikes it, yours, a companion's or a friend's, makes all blows on it stronger, 5 hands at most.</p></Info>
      <div class="small muted">{cm.og === turn ? __t('Your order for this turn is given.') : __t('One order a turn, and it takes no turn.')}{#if freePct(cm) > 0}{' '}{__t('{0}% of them cost nothing.', [freePct(cm)])}{/if}</div>
    </div>
  </div>

  {#if live}
    {#if who.length > 1}
      <div class="who small" role="group" aria-label={__t('Who strikes')}>
        <span class="muted">{__t('Strike! is for')}</span>
        {#each who as w (w.id)}<button class="chip" class:on={tg === w.id} disabled={busy} onclick={() => (picked = w.id)}>{w.name}</button>{/each}
      </div>
    {/if}
    <div class="orders">
      {#each orders as o (o.o)}
        {@const r = no(o.o)}
        <button class="order" class:hot={!r} disabled={busy || !!r} onclick={() => give(o.o)} title={__t('Key {0}. Takes no turn.', [o.key])}>
          <strong>{__t(o.name)}</strong>{@render price(orderCost(o.o, tg))}
          <span class="small what">{r ? because(o.o) : o.text}</span>
        </button>
      {/each}
    </div>
  {/if}

  {#if isBanner(cm)}
    <div class="part">
      <svg class="banner" class:up={mine} viewBox="0 0 64 76" width="58" height="69" role="img" aria-label={banner ? __t('A banner stands here: turn {0}', [stood]) : __t('No banner')}>
        <path d="M32 75V5" class="staff" /><path d="M32 0l3.500 6h-7z" class="tip" /><path d="M14 9.500h36" class="staff" />
        <path d="M8 75q24-7 48 0z" class="earth" />
        {#if banner}
          <path d="M16 10h32v{20 + stood * 7}l-16-8-16 8z" class="cloth" />
          {#each { length: stood } as _, i}<path d="M20 {14 + i * 7}l12 6 12-6" class="chev" />{/each}
        {/if}
      </svg>
      <div class="say">
        <strong>{banner ? __t('The banner stands') : __t('No banner yet')}</strong><Info label="The banner"><p>Your side fights better by it, and better with every turn it stands: +4% damage and −3% damage taken for each, 5 turns at most.</p><p>It stands where you stand. It falls when you fall back, and when an announced blow wounds you and you have not guarded. It does not fall when a foe of a pack dies.</p><p><strong>Charge!</strong> pulls it out and runs with it: the longer it stood, the harder the blow. You can plant another 3 turns later.</p></Info>
        <div class="small muted">
          {#if banner && stood > 0}{__t('+{0}% damage, −{1}% damage taken', [bannerDmg(banner, stood), bannerGuard(banner, stood)])}{#if stood < banner.m}{' · '}{__t('more every turn')}{/if}
          {:else if banner}{__t('It has only just gone into the ground. It helps from the next turn.')}
          {:else}{__t('Plant one, and stay where you are.')}{/if}
        </div>
        {#if banner && mine && omen}<div class="small late">{__t('Guard yourself: the blow that is coming would take it down.')}</div>{/if}
      </div>
      {#if live}
        <div class="btns">
          {#if banner && mine && charge}
            <button class="do" class:hot={stood >= 4} disabled={busy || !!refuse(charge)} onclick={() => onact(`skill:${charge!.id}`)} title={__t(charge.description)}>
              <strong>{__t('Charge!')}</strong><span class="small">{reason(charge) || __t('{0}% of attack', [chargeBlow(cm, charge, stood)])}</span>
            </button>
          {:else if plant}
            <button class="do" class:hot={!refuse(plant)} disabled={busy || !!refuse(plant)} onclick={() => onact(`skill:${plant!.id}`)} title={__t(plant.description)}>
              <strong>{__t(plant.name)}</strong><span class="small">{#if reason(plant)}{reason(plant)}{:else}{@render price(1)}{/if}</span>
            </button>
          {/if}
        </div>
      {/if}
    </div>
  {:else if isPlan(cm)}
    <div class="part map">
      <div class="route" role="group" aria-label={__t('Your plan')}>
        {#each pl ? pl.split('') : draft as s, i (i)}
          {#if i}<i class="trail" class:gone={!!pl && i <= at}></i>{/if}
          {#if pl}
            <span class="stop" class:done={i < at} class:now={i === at && !judged}>{@render step(s as Step)}<span class="small">{__t(STEPS[s as Step].name)}</span></span>
          {:else}
            <button class="stop" disabled={busy || !live} onclick={() => turnStep(i)} title={__t('Another step')}>{@render step(s as Step)}<span class="small">{__t(STEPS[s as Step].name)}</span></button>
          {/if}
        {/each}
      </div>
      <div class="say">
        <strong>{pl ? __t('The plan, step {0} of 3', [Math.min(3, at + 1)]) : __t('Write a plan')}</strong><Info label="The plan"><p>Three steps, one for each turn: Attack, a skill, or Defend. The first thing you do in a turn is the step. Items, Skip and Fall back do not count, and the plan waits.</p><p>A step that comes true hits 20% harder, or gives a shield of 6% of your max HP. When all three have come true, the last one decides how it ends: a blow, mana and quicker skills, or a wall. Two or three different steps are worth far more than the same one three times.</p><p>Do something else, and the plan is torn up. It costs nothing but the plan. A Defend that was planned for the turn of an announced blow is the best step there is: the blow is weaker still, the foe loses its footing, and you gain 2 Command.</p></Info>
        <div class="small">{pl ? now : __t('Tap a step to change it.')}</div>
        <div class="small end">{__t('At the end: {0}', [ends(pl || draft.join(''))])}</div>
      </div>
      {#if live}
        <div class="btns">
          {#if pl}<button class="do" disabled={busy} onclick={() => onact('plan:off')}><strong>{__t('Tear it up')}</strong><span class="small">{__t('and write another')}</span></button>
          {:else}<button class="do hot" disabled={busy} onclick={write}><strong>{__t('Write it down')}</strong><span class="small">{planKinds(draft.join('')) === 3 ? __t('three different steps') : planKinds(draft.join('')) === 2 ? __t('two different steps') : __t('always the same')}</span></button>{/if}
          {#if voids}
            <button class="do" class:hot={!!omen && !refuse(voids)} disabled={busy || !!refuse(voids)} onclick={() => onact(`skill:${voids!.id}`)} title={__t(voids.description)}>
              <strong>{__t(voids.name)}</strong><span class="small">{#if reason(voids)}{reason(voids)}{:else if omen}{__t('no {0}', [omen])}{:else}{ring ? __t('they hit softer for a turn') : __t('it drops its move')}{/if}</span>
            </button>
          {/if}
        </div>
      {/if}
    </div>
  {/if}
</div>

<style>
  .command { --r: #d24a56; --g: #e3b65a; --m0: var(--muted); --b0: var(--bad); display: grid; gap: 0.5rem; padding: 0.55rem 0.6rem; border-radius: 10px; border: 1px solid color-mix(in srgb, var(--r) 45%, var(--line)); background: linear-gradient(180deg, color-mix(in srgb, var(--r) 13%, var(--panel-2)), var(--panel-2) 60%); }
  .top { display: flex; align-items: center; gap: 0.7rem; min-width: 0; }
  .pens { flex: none; display: flex; gap: 2px; }
  .pen { flex: none; }
  .pen .pole { stroke: #8a7350; stroke-width: 1.800; stroke-linecap: round; }
  .pen .cloth { fill: color-mix(in srgb, var(--muted) 24%, transparent); stroke: color-mix(in srgb, var(--muted) 45%, transparent); stroke-width: 0.8; }
  .pen.on .cloth { fill: var(--r); stroke: #7c1f2a; }
  .say { flex: 1 1 12rem; min-width: 0; overflow-wrap: anywhere; }
  .num { font-weight: 700; font-variant-numeric: tabular-nums; color: var(--g); }
  .who { display: flex; flex-wrap: wrap; align-items: center; gap: 0.3rem; }
  .chip { border-radius: 999px; padding: 0.1rem 0.6rem; min-height: 0; font-size: inherit; max-width: 11rem; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .chip.on { border-color: var(--r); background: color-mix(in srgb, var(--r) 28%, var(--panel-2)); }
  .orders { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 0.4rem; }
  .order { display: grid; grid-template-columns: minmax(0, 1fr) auto; gap: 0.1rem 0.4rem; align-items: center; align-content: start; text-align: left; min-width: 0; line-height: 1.3; }
  .order.hot { border-color: color-mix(in srgb, var(--r) 65%, var(--line)); background: color-mix(in srgb, var(--r) 16%, var(--panel-2)); }
  .what { grid-column: 1 / -1; font-weight: 400; overflow-wrap: anywhere; }
  .price { display: inline-flex; gap: 0; vertical-align: middle; }
  .part { display: flex; align-items: center; gap: 0.7rem; min-width: 0; padding-top: 0.45rem; border-top: 1px solid color-mix(in srgb, var(--r) 28%, var(--line)); }
  .banner { flex: none; }
  .staff { stroke: #8a7350; stroke-width: 2.600; stroke-linecap: round; fill: none; }
  .tip { fill: #cfd5de; }
  .earth { fill: color-mix(in srgb, #6d5a3a 70%, transparent); }
  .cloth { fill: var(--r); stroke: #7c1f2a; stroke-width: 1; }
  .banner:not(.up) .cloth { fill: #7d8aa5; stroke: #465068; }
  .chev { fill: none; stroke: var(--g); stroke-width: 2.600; stroke-linejoin: round; stroke-linecap: round; }
  .late { color: var(--bad); font-weight: 600; }
  .btns { flex: 0 1 auto; display: flex; gap: 0.4rem; min-width: 0; }
  .do { display: grid; gap: 0.1rem; justify-items: center; align-content: center; text-align: center; min-width: 0; overflow-wrap: anywhere; line-height: 1.25; }
  .do.hot { border-color: var(--g); background: color-mix(in srgb, var(--g) 18%, var(--panel-2)); }
  /* The plan lies on a map: a route with three stops. */
  .map { flex-wrap: wrap; border-top: 0; border-radius: 6px; padding: 0.5rem 0.6rem; color: #2f2a1c; --muted: #6a5f45; --bad: #a2302a;
    background: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 220 120' fill='none' stroke='%23b3a273' stroke-width='1.2'%3E%3Cpath d='M150 34q18-20 40-8t14 32-36 18-28-20 10-22zM158 38q12-12 27-5t10 21-25 11-18-13 6-14zM166 43q7-6 15-2t5 11-14 5-9-8 3-6z'/%3E%3Cpath d='M96 122q14-26 44-24t42-10 40-2' stroke='%2391b0b2' stroke-width='5' opacity='.6'/%3E%3Cpath d='M112 78l5-11 5 11zM126 84l5-11 5 11zM118 92l5-11 5 11z' stroke='%238fa070'/%3E%3C/svg%3E") right bottom / auto 100% no-repeat, linear-gradient(175deg, #e9e1c4, #d9cda4); box-shadow: inset 0 0 0 1px #a7966a; }
  .route { flex: none; display: flex; align-items: flex-start; }
  .stop { display: grid; justify-items: center; gap: 0.1rem; width: 4.1rem; padding: 0.25rem 0.1rem; border: 0; background: none; color: inherit; font-weight: 600; min-height: 0; line-height: 1.15; }
  .stop svg { box-sizing: content-box; padding: 6px; border-radius: 50%; fill: #6b5b38; background: #f5efd9; box-shadow: 0 0 0 1.500px #8d7a4e; }
  button.stop:hover:not(:disabled) svg { background: #fff; }
  .stop.done svg { fill: #fff; background: #4f8f58; box-shadow: 0 0 0 1.500px #2f6038; }
  .stop.now svg { fill: #fff; background: #b8323e; box-shadow: 0 0 0 1.500px #7c1f2a, 0 0 0 5px rgba(184, 50, 62, 0.28); }
  .trail { flex: none; width: 1.300rem; margin: 1.300rem -0.55rem 0; border-top: 3px dashed #b8323e; opacity: 0.55; }
  .trail.gone { border-top-style: solid; border-color: #4f8f58; opacity: 1; }
  .map .say { flex: 1 1 21rem; }
  .map :global(.info-c) { --muted: var(--m0); --bad: var(--b0); color: var(--text); }
  .end { color: #5a4b2a; }
  .map .do { color: #2f2a1c; background: #f5efd9; border-color: #8d7a4e; }
  .map .do.hot { background: #f0cf7e; border-color: #8a5a12; }
  .map .do:disabled { opacity: 0.6; }
  @media (max-width: 620px) {
    .orders { gap: 0.3rem; }
    .order { grid-template-columns: minmax(0, 1fr); padding: 0.4rem 0.35rem; justify-items: center; text-align: center; }
    .part { flex-wrap: wrap; }
    .part > .say { flex: 1 1 60%; }
    .btns { flex: 1 1 100%; display: grid; grid-template-columns: repeat(auto-fit, minmax(8.5rem, 1fr)); }
    .map { background-size: 165px auto, auto; background-position: right -8px bottom, 0 0; }
    .map .route { flex: 1 1 100%; justify-content: center; }
    .map > .say { flex-basis: 100%; }
    .pens .pen { width: 19px; height: 23px; }
  }
</style>
