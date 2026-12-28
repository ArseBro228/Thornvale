<script lang="ts">
  /**
   * v0.39.4: the scene of a fight. The painted land behind, your hero in the gear you wear on the left, the monster (or
   * the other hero of a duel) on the right, as far away as the steps between you. What a turn did is shown here: blows
   * shake whoever takes them and numbers fly up. It only draws; every rule and button stays in the fight's own window.
   */
  import { untrack } from 'svelte';
  import { artUrl } from '../lib/art';
  import { __t } from '../lib/i18n/index.svelte';
  import { ranks } from '../lib/mates';
  import { heroX, stepX, type Beast } from '../lib/stage';

  export interface Actor { key: string; name: string; url: string | null; out?: boolean }
  /** v0.39.5: one blow to show, for a fight that is not told by the two health bars (the world boss, whom everybody strikes). `by`: the friend who struck. */
  export interface Blow { n: number; foe?: number; hero?: number; heal?: number; crit?: boolean; by?: string }
  export interface Flank extends Actor { beast: Beast | null; hp: number; max: number; /** v0.41.4: the round it last struck in, 0 = not in the last one */ struck?: number; onpick?: () => void; hint?: string }

  let {
    scene, night = false, hero, heroHp, friends = [], behind = [], more = 0, pets = [], foe, beast = null, foeHp, foeKey, crits = 0, flank = [], dist = null, reach = 1, foeReach = 1,
    intent = '', danger = false, guarding = false, stunned = false, status = 'active', caption = '', painted = null, blow = null,
  }: {
    scene: string; night?: boolean;
    hero: Actor; heroHp: number; friends?: Actor[]; /** v0.40.8: the rest of a big party, in dim ranks behind them */ behind?: Actor[]; /** heroes of the party who are not drawn */ more?: number; pets?: { icon: string; name: string; down: boolean; /** its picture (petArt), '' for none */ art?: string }[];
    foe: Actor; /** a monster; without it the foe is drawn as a hero */ beast?: Beast | null; foeHp: number; /** changes when somebody else stands in front */ foeKey: string; crits?: number;
    flank?: Flank[]; /** steps between you, null when the fight has none */ dist?: number | null; reach?: number; foeReach?: number;
    intent?: string; danger?: boolean; guarding?: boolean; stunned?: boolean; status?: 'active' | 'won' | 'lost' | 'fled'; /** where you stand, in words */ caption?: string;
    /** the foe is part of the painting: how far to the right it sits, in % */ painted?: number | null; blow?: Blow | null;
  } = $props();

  const hx = $derived(painted === null ? heroX(dist) : 27), foeX = $derived(painted ?? stepX(dist ?? 0, dist));
  const fmt = (n: number) => (n >= 1e6 ? `${(n / 1e6).toFixed(1)}M` : n >= 1e4 ? `${(n / 1e3).toFixed(1)}k` : String(Math.round(n)));

  // What the last turn did. Your part comes first, the answer a moment later.
  type Pop = { id: number; at: 'hero' | 'foe'; d: number; crit: boolean; small?: boolean };
  let pops = $state<Pop[]>([]);
  let hit = $state<{ hero: number; foe: number }>({ hero: 0, foe: 0 });
  let seq = 0;
  let was: { hero: number; foe: number; key: string; crits: number } | null = null;
  const timers = new Set<ReturnType<typeof setTimeout>>();
  const later = (ms: number, f: () => void) => { const t = setTimeout(() => { timers.delete(t); f(); }, ms); timers.add(t); };
  $effect(() => () => { for (const t of timers) clearTimeout(t); });
  function show(at: Pop['at'], d: number, crit: boolean, small = false) {
    const id = ++seq;
    pops = [...pops.slice(-5), { id, at, d, crit, small }];
    if (d < 0 && !small) hit = { ...hit, [at]: id };
    later(1300, () => (pops = pops.filter((p) => p.id !== id)));
  }
  $effect(() => {
    const now = { hero: heroHp, foe: foeHp, key: foeKey, crits };
    untrack(() => {
      const old = was; was = now;
      if (!old || painted !== null || old.key !== now.key) return;
      const f = now.foe - old.foe, h = now.hero - old.hero;
      if (f) show('foe', f, now.crits > old.crits);
      if (h) later(f ? 420 : 0, () => show('hero', h, false));
    });
  });
  // The blows on a painted foe are told one by one: your own, and smaller those of the others.
  let struck = $state<{ by: string; id: number } | null>(null);
  let told = 0;
  $effect(() => {
    const b = blow;
    if (!b || b.n === told) return;
    told = b.n;
    untrack(() => {
      if (b.foe) show('foe', -b.foe, !!b.crit, !!b.by);
      if (b.by) struck = { by: b.by, id: seq };
      if (b.hero) later(420, () => show('hero', -b.hero!, false));
      if (b.heal) later(b.hero ? 840 : 420, () => show('hero', b.heal!, false));
    });
  });
</script>

<div class="stage" class:night class:painted={painted !== null} role="img" aria-label={dist === null ? __t('{0} against {1}', [hero.name, foe.name]) : __t('{0} against {1}, {2} apart', [hero.name, foe.name, dist])}>
  {#if artUrl(scene)}<img class="land" src={artUrl(scene)} alt="" />{/if}
  <div class="veil"></div>

  {#if dist !== null}
    <div class="floor" aria-hidden="true">
      {#each { length: Math.max(0, dist - 1) } as _, i}
        {@const s = i + 1}
        <i style:left="{stepX(s, dist)}%" class:mine={s <= reach} class:theirs={s >= dist - foeReach}></i>
      {/each}
    </div>
  {/if}

  {#each ranks(behind.length, hx) as r, i (behind[i].key)}
    {@const f = behind[i]}
    <div class="rank" class:down={f.out} style:left="{r.left}%" style:bottom="{r.bottom}%" style:--tall={r.tall} style:--row={r.row}>{#if f.url}<img src={f.url} alt="" />{/if}</div>
  {/each}
  <div class="fig hero" class:down={hero.out || status === 'lost'} class:guarding style:left="{hx}%">
    {#key hit.hero}<div class="body" class:hurt={hit.hero > 0} class:strike={hit.foe > hit.hero}>
      {#if hero.url}<img src={hero.url} alt="" />{/if}
    </div>{/key}
  </div>
  {#each friends as f, i (f.key)}
    <div class="fig mate" class:down={f.out} style:left="{hx + [-9, -17, 9][i]}%" style:--back={i + 1}>
      {#key struck?.by === f.key ? struck.id : 0}<div class="body" class:strike={struck?.by === f.key}>{#if f.url}<img src={f.url} alt="" />{/if}</div>{/key}
    </div>
  {/each}
  {#if more > 0}<span class="more">+{more}</span>{/if}
  {#if pets.length}<div class="pets" aria-hidden="true">{#each pets.slice(0, 4) as p, i (i)}{@const pic = p.art ? artUrl(p.art) : null}<span class:down={p.down} class:pic={!!pic}>{#if pic}<img src={pic} alt="" />{:else}{p.icon}{/if}</span>{/each}</div>{/if}

  {#each flank as f, i (f.key)}
    <button class="fig flank" style:left="{Math.min(92, foeX + 16 + i * 9)}%" style:--tall={(f.beast?.tall ?? 0.8) * 0.62} style:--i={i} disabled={!f.onpick} onclick={() => f.onpick?.()} title={f.hint ?? f.name} aria-label={f.hint ?? f.name}>
      {#key f.struck}<span class="body" class:strike={!!f.struck}>{#if f.beast}<img src={f.beast.url} class:turn={f.beast.turn} alt="" />{/if}</span>{/key}
      <span class="mini"><i style:width="{Math.max(0, Math.min(100, (f.hp / Math.max(1, f.max)) * 100))}%"></i></span>
    </button>
  {/each}

  {#if painted !== null}
    {#key hit.foe}{#if hit.foe}<div class="flash" style:left="{foeX}%"></div>{/if}{/key}
  {:else}
  <div class="fig foe" class:down={foe.out || status === 'won'} class:stunned class:rival={!beast} style:left="{foeX}%" style:--tall={beast?.tall ?? 0.94}>
    {#key hit.foe}<div class="body" class:hurt={hit.foe > 0} class:strike={hit.hero > hit.foe}>
      {#key foeKey}
        {#if beast}<img src={beast.url} class:turn={beast.turn} class:flies={beast.flies} alt="" />
        {:else if foe.url}<img src={foe.url} class="turn" alt="" />{/if}
      {/key}
    </div>{/key}
  </div>
  {/if}
  <div class="mist"></div>
  <!-- v0.40.8: in the corner of the picture and not over the head of the foe, where a tall one pushed it out of sight. -->
  {#if intent && status === 'active' && painted === null}<span class="intent" class:danger>{danger ? '⚠ ' : ''}{intent}</span>{/if}
  {#each pops as p (p.id)}
    <span class="pop" class:up={p.d > 0} class:crit={p.crit} class:small={p.small} style:left="{p.at === 'hero' ? hx : foeX}%">{p.d > 0 ? '+' : '−'}{fmt(Math.abs(p.d))}{p.crit ? '!' : ''}</span>
  {/each}
</div>
{#if caption}<p class="cap">{caption}</p>{/if}

<style>
  .stage { --h: clamp(150px, 26vh, 240px); position: relative; height: var(--h); overflow: hidden; border-radius: 10px; border: 1px solid var(--line); background: #15130f; isolation: isolate; --dusk: brightness(0.8) saturate(0.62) sepia(0.18) contrast(1.08); }
  .night { --dusk: brightness(0.64) saturate(0.5) sepia(0.2) contrast(1.1); }
  .land { position: absolute; inset: 0; width: 100%; height: 100%; object-fit: cover; object-position: 50% 45%; }
  /* The whole painting, with a foe in it who is far bigger than you. */
  .painted { --h: clamp(260px, 46vh, 430px); }
  .painted .land { object-position: 50% 30%; }
  .painted .hero { --tall: 0.7; }
  .painted .mate { --tall: 0.6; bottom: 17%; }
  .flash { position: absolute; top: 4%; width: 46%; height: 84%; transform: translateX(-50%); z-index: 2; pointer-events: none; opacity: 0; background: radial-gradient(closest-side, rgba(255, 196, 140, 0.55), rgba(208, 70, 40, 0.28) 55%, transparent); animation: flash 0.5s ease-out; }
  .veil { position: absolute; inset: 0; background: radial-gradient(120% 95% at 50% 45%, transparent 45%, rgba(12, 10, 8, 0.62)), linear-gradient(to bottom, rgba(12, 10, 8, 0.12) 40%, rgba(12, 10, 8, 0.6)); }
  .night .veil { background: radial-gradient(120% 95% at 50% 45%, rgba(14, 20, 40, 0.35) 30%, rgba(8, 9, 16, 0.8)), linear-gradient(to bottom, rgba(12, 16, 34, 0.45), rgba(10, 9, 10, 0.65)); }
  .mist { position: absolute; left: 0; right: 0; bottom: 0; height: 24%; pointer-events: none; background: linear-gradient(to top, rgba(18, 16, 13, 0.92), rgba(18, 16, 13, 0)); }

  .floor i { position: absolute; bottom: 14%; width: 5%; height: 5%; margin-left: -2.5%; border-radius: 50%; border: 1px solid rgba(233, 226, 212, 0.22); background: rgba(12, 10, 8, 0.3); z-index: 1; transition: background 0.25s; }
  .floor i.mine { border-color: rgba(201, 161, 74, 0.75); background: rgba(201, 161, 74, 0.3); }
  .floor i.theirs { border-color: rgba(208, 100, 79, 0.85); background: rgba(208, 100, 79, 0.4); }

  .fig { position: absolute; bottom: 14%; transform: translateX(-50%); transition: left 0.45s cubic-bezier(0.3, 0.8, 0.4, 1); z-index: 3; }
  .fig::before { content: ''; position: absolute; left: 12%; right: 12%; bottom: -2.5%; height: 9%; border-radius: 50%; background: radial-gradient(closest-side, rgba(0, 0, 0, 0.7), transparent); }
  .body { position: relative; display: block; }
  .body img { display: block; height: calc(var(--h) * var(--tall, 0.9) * 0.82); width: auto; max-width: none; filter: drop-shadow(0 2px 5px rgba(0, 0, 0, 0.55)); transition: filter 0.6s, opacity 0.6s, transform 0.6s; }
  .night .body img { filter: brightness(0.74) saturate(0.7) drop-shadow(0 2px 5px rgba(0, 0, 0, 0.6)); }
  .hero { --tall: 0.98; z-index: 4; }
  /* The drawings are cleaner and brighter than the paintings: they take on the scene's dusk, and more of it by night (this rule wins over the one for the night above). */
  .hero .body img, .mate .body img, .rival .body img { filter: var(--dusk) drop-shadow(0 2px 5px rgba(0, 0, 0, 0.6)); }
  .hero .body img, .mate .body img { margin: 0 -8%; }
  .mate { --tall: 0.8; z-index: 2; bottom: 18%; opacity: 0.92; }
  .turn { transform: scaleX(-1); }
  .flies { animation: hover 2.8s ease-in-out infinite; }
  .down .body img { opacity: 0.35; filter: grayscale(1) brightness(0.6); transform: translateY(12%) rotate(-7deg); }
  .foe.down .body img { opacity: 0; transform: translateY(18%) scale(0.94); }
  .foe.stunned .body img { filter: grayscale(0.5) brightness(0.8); }
  .hero.guarding .body img { filter: drop-shadow(0 0 7px rgba(150, 195, 245, 0.95)); }

  .rank { position: absolute; transform: translateX(-50%); z-index: 1; pointer-events: none; transition: opacity 0.8s; }
  .rank img { display: block; height: calc(var(--h) * var(--tall)); width: auto; max-width: none; filter: brightness(calc(0.5 - var(--row) * 0.07)) saturate(0.4) drop-shadow(0 0 1px rgba(233, 226, 212, 0.35)); }
  .rank.down { opacity: 0.16; }

  .flank { padding: 0; min-height: 0; border: 0; background: none; bottom: calc(20% + var(--i) * 3%); z-index: 2; }
  .flank:disabled { opacity: 1; }
  .flank .body img { filter: brightness(0.72) drop-shadow(0 2px 4px rgba(0, 0, 0, 0.5)); }
  .flank:hover:not(:disabled) .body img, .flank:focus-visible .body img { filter: brightness(1.05) drop-shadow(0 0 6px var(--accent)); }
  .mini { display: block; height: 4px; margin: 2px 10% 0; border-radius: 2px; background: rgba(0, 0, 0, 0.6); overflow: hidden; }
  .mini i { display: block; height: 100%; background: #dd6a52; }

  .cap { margin: 0.25rem 0 0; text-align: center; font-size: max(0.8rem, var(--fs-min)); line-height: 1.3; color: var(--muted); }
  .pets { position: absolute; left: 1.5%; bottom: 7%; z-index: 5; display: flex; flex-direction: column-reverse; gap: 3px; }
  .pets span { display: grid; place-items: center; width: 1.65rem; height: 1.65rem; font-size: 0.95rem; border-radius: 50%; background: rgba(20, 18, 15, 0.8); border: 1px solid rgba(122, 176, 98, 0.6); }
  .pets .pic { width: 2.2rem; height: 2.2rem; }
  .pets img { width: 100%; height: 100%; object-fit: cover; border-radius: 50%; }
  .pets .down { opacity: 0.4; filter: grayscale(1); }
  .more { position: absolute; left: 1.5%; top: 4%; z-index: 5; padding: 0.05rem 0.45rem; border-radius: 999px; font-size: max(0.75rem, var(--fs-min)); background: rgba(20, 18, 15, 0.75); border: 1px solid var(--line); }

  .intent { position: absolute; right: 3%; top: 4%; max-width: 70%; z-index: 8; font-size: max(0.8rem, var(--fs-min)); font-weight: 600; line-height: 1.25; text-align: center; padding: 0.12rem 0.6rem; border-radius: 999px; background: rgba(20, 18, 15, 0.86); border: 1px solid rgba(233, 226, 212, 0.35); color: var(--text); }
  .intent.danger { color: #ffd98a; border-color: #d8a040; background: rgba(58, 34, 12, 0.92); animation: warn 1.3s ease-in-out infinite; }

  .hurt { animation: shake 0.38s ease-out; }
  .hero .strike, .mate .strike { animation: lunge 0.34s ease-out; }
  .foe .strike { animation: lunge-left 0.34s ease-out; }
  /* One after the other, right behind the one in front. */
  .flank .strike { animation: leap 0.4s ease-out calc(0.6s + min(var(--i), 5) * 0.14s) backwards; }
  .pop { position: absolute; top: 57%; z-index: 7; transform: translateX(-50%); font: 700 1.45rem/1 var(--font-title); color: #ffb7a2; text-shadow: 0 0 3px #000, 0 1px 3px #000, 0 0 10px rgba(0, 0, 0, 0.8); pointer-events: none; animation: rise 1.25s ease-out forwards; }
  .pop.up { color: #b8f0a0; }
  .pop.small { font-size: 1.05rem; opacity: 0.85; top: 38%; }
  .painted .pop:not(.small) { top: 48%; }
  .pop.crit { color: #ffd873; font-size: 1.95rem; }

  @media (max-width: 860px) { .stage { --h: clamp(132px, 19vh, 175px); } .pets .pic { width: 1.8rem; height: 1.8rem; } .painted { --h: clamp(190px, 54vw, 330px); } .rank img { filter: brightness(calc(0.6 - var(--row) * 0.08)) saturate(0.45); } }

  @keyframes hover { 50% { translate: 0 -5%; } }
  @keyframes flash { 25% { opacity: 1; } }
  @keyframes warn { 50% { box-shadow: 0 0 10px rgba(216, 160, 64, 0.75); } }
  @keyframes shake { 0% { transform: none; filter: brightness(1.45); } 20% { transform: translateX(6px); } 45% { transform: translateX(-5px); } 70% { transform: translateX(3px); } 100% { transform: none; filter: none; } }
  @keyframes lunge { 40% { transform: translateX(16px); } }
  @keyframes lunge-left { 40% { transform: translateX(-16px); } }
  @keyframes leap { 45% { transform: translate(-26px, 5px) scale(1.06); } }
  @keyframes rise { 0% { opacity: 0; translate: 0 8px; scale: 0.7; } 15% { opacity: 1; scale: 1.12; } 30% { scale: 1; } 70% { opacity: 1; } 100% { opacity: 0; translate: 0 -34px; } }
  @media (prefers-reduced-motion: reduce) {
    .hurt, .strike, .flies, .flash, .intent.danger { animation: none !important; }
    .fig, .body img { transition: none; }
    .pop { animation-name: still; }
    @keyframes still { 0%, 80% { opacity: 1; } 100% { opacity: 0; } }
  }
</style>
