<script lang="ts">
  /**
   * v0.35.8: a Tidecaller in a fight: the water at the shore and when it turns, the Swell and what it will do then, the button that calls the tide, and what
   * the subclass has: the things on the beach, or the Moon and Spring Tide. Used by the fight screen and by the ring.
   */
  import type { ClassMech } from '../lib/classmech';
  import { callIn, callRefuse, calmPct, ebbPct, findHeal, findPct, finds, healPct, highPct, highTide, isHerd, isShoal, isSpring, isWalker, lowPct, lowTide, moon, moonPct, moonTop, pocketPct, pocketTop, pockets, spring, springLen, surgePct, swell, swellTop, takes, turnIn, wavePct, type Find } from '../lib/tides';
  import { __t, plural } from '../lib/i18n/index.svelte';
  import type { Skill } from '../lib/types';
  import FindIcon from './FindIcon.svelte';
  import Info from './Info.svelte';

  let { cm, turn, kit, why, busy = false, live = true, ondo, oncall, ontake }: {
    cm: ClassMech; /** the turn (the round in the ring) */ turn: number; /** The Sea Steps Back or Spring Tide, in no slot */ kit: Skill[]; /** why a skill cannot be used now, '' when it can */ why: (s: Skill) => string;
    busy?: boolean; /** is it your turn? */ live?: boolean; ondo: (s: Skill) => void; oncall: () => void; ontake: (id: Find) => void;
  } = $props();

  const st = $derived(spring(cm)), low = $derived(lowTide(cm)), high = $derived(highTide(cm)), left = $derived(turnIn(cm));
  const n = $derived(swell(cm)), top = $derived(swellTop(cm)), walk = $derived(isWalker(cm)), herd = $derived(isHerd(cm));
  const no = $derived(callRefuse(cm, turn)), wait = $derived(callIn(cm, turn));
  const act = $derived(kit.find((s) => isShoal(s) || isSpring(s)));
  const things = $derived(finds(cm)), may = $derived(takes(cm)), pk = $derived(Math.min(pockets(cm), pocketTop(cm)));
  const mo = $derived(moon(cm)), full = $derived(moonTop(cm)), part = $derived(full > 0 ? Math.min(1, mo / full) : 0);
  /** The lit part of the Moon: half of a circle, and half of an ellipse that bends the other way until it is half full. */
  const phase = $derived(`M96 9A11 11 0 0 1 96 31A${Math.max(0.01, 11 * Math.abs(1 - 2 * part))} 11 0 0 ${part < 0.5 ? 0 : 1} 96 9Z`);
  const swing = $derived(plural(left, 'turn', 'turns'));
  const title = $derived(st ? __t('Spring Tide') : low ? __t('Low tide') : __t('High tide'));
  const good = $derived(st ? __t('Everything you do fits the tide, and every turn a wave breaks over the foe.')
    : low ? __t('Attacks and physical skills hit {0}% harder.', [lowPct(cm)]) : __t('Spells hit {0}% harder, healing and shields are {1}% stronger, and foes hit you {2}% softer.', [highPct(cm), healPct(cm), calmPct(cm)]));
  /** What the Swell does when the water turns now. */
  const gain = $derived(n < 1 ? __t('no Swell yet, it only turns') : low ? __t('the Swell hits for {0}% of attack', [wavePct(cm)]) : __t('the Swell heals {0}% HP', [ebbPct(cm)]));
  const next = $derived(st ? __t('In {0} the water goes out.', [swing]) : low ? __t('In {0} the water comes in.', [swing]) : __t('In {0} the water goes out.', [swing]));
  const NAME: Record<Find, () => string> = {
    anchor: () => __t('An Anchor'), barrel: () => __t('A Barrel of Rum'), bell: () => __t("The Ship's Bell"), net: () => __t('An Old Net'),
    chest: () => __t('A Locked Chest'), boot: () => __t('One Boot'), bottle: () => __t('A Message in a Bottle'), powder: () => __t('Wet Gunpowder'),
  };
  const DOES: Record<Find, (p: number) => string> = {
    anchor: (p) => __t('{0}% of attack', [p]), barrel: (p) => __t('+{0}% HP', [p]), bell: () => __t('the foe forgets its next move'), net: (p) => __t('it hits {0}% softer, 2 turns', [p]),
    chest: (p) => __t('+{0}% mana', [p]), boot: (p) => __t('{0}% of attack, +2 Swell', [p]), bottle: () => __t('skills ready 2 turns sooner'), powder: (p) => __t('burns: {0}% a turn, 3 turns', [p]),
  };
  const KEYS = ['X', 'F', 'G', 'B'];
  const extra = $derived(findHeal(cm));
</script>

<div class="tides" class:high={high && !st} class:spring={!!st}>
  <div class="scene" aria-hidden="true">
    <svg viewBox="0 0 120 84">
      <defs><clipPath id="tide-sky"><rect x="0" y="0" width="120" height="84" rx="9" /></clipPath></defs>
      <g clip-path="url(#tide-sky)">
        <rect class="sky" width="120" height="84" />
        <g class="moon" class:full={herd && part >= 1}><circle class="disc" cx="96" cy="20" r="11" />{#if herd}<path class="lit" d={phase} />{:else}<path class="lit" d="M96 9A11 11 0 0 1 96 31A7 11 0 0 0 96 9Z" />{/if}</g>
        <path class="beach" d="M-2 86V58q30-3 58 6t66 16v6z" />
        <g class="post"><path d="M26 30v40" /><path d="M22 36h8M22 44h8M22 52h8M22 60h8" /></g>
        <g class="water"><path class="deep" d="M-24 30q8-6 16 0t16 0 16 0 16 0 16 0 16 0 16 0 16 0 16 0 16 0 16 0 16 0 16 0v90H-24z" /><path class="foam" d="M-24 30q8-6 16 0t16 0 16 0 16 0 16 0 16 0 16 0 16 0 16 0 16 0 16 0 16 0 16 0" /></g>
      </g>
    </svg>
  </div>
  <div class="mid">
    <div class="ttl"><strong>{title}</strong><Info label="The tide"><p>The tide turns by itself, and you can call it (key C) for no turn. At low tide your attacks and physical skills hit harder. At high tide your spells hit harder, healing and shields are stronger, and foes hit you softer.</p><p>Everything you do that fits the tide gathers Swell. When the water comes in, the Swell breaks over the foe. When it goes out, it heals you and washes off bleeding, burning and poison. Then you gather it anew.</p></Info></div>
    <div class="small next" class:soon={left <= 1}>{next}</div>
    <div class="coll"><span class="small">{__t('Swell')}</span><span class="drops" role="img" aria-label={__t('{0} of {1}', [n, top])}>{#each { length: top } as _, i}<svg viewBox="0 0 14 18" class:on={i < n}><path d="M7 1q6 8 6 11.500a6 5 0 0 1-12 0Q1 9 7 1z" /></svg>{/each}</span></div>
    {#if herd}<div class="small muted">{st ? __t('The Moon pulls') : mo >= full ? __t('The Moon is full') : __t('Moon: {0} of {1}', [mo, full])}{#if mo > 0}{' · '}{__t('+{0}% damage', [moonPct(cm)])}{/if}</div>
    {:else if walk && pk > 0}<div class="small muted">{plural(pk, 'thing from the beach', 'things from the beach')}{': '}{__t('+{0}% damage', [pocketPct(cm, pk)])}</div>{/if}
  </div>
  <div class="end">
    <div class="small">{good}</div>
    {#if live}
      <div class="btns">
        <button class="do" class:hot={!no && n >= top} disabled={busy || !!no} onclick={oncall} title={__t('Key C. Takes no turn, every {0} turns.', [4 - (cm.x?.['tide:call'] ?? 0)])}>
          <strong>{high && !st ? __t('Send it back') : __t('Call the tide')}</strong><span class="small">{no === 'spring' ? __t('both tides are here') : no === 'early' ? __t('ready in {0}', [wait]) : gain}</span>
        </button>
        {#if act}<button class="do" class:hot={isSpring(act) && !why(act)} disabled={busy || !!why(act)} onclick={() => ondo(act!)} title={__t(act.description)}>
          <strong>{__t(act.name)}</strong><span class="small">{why(act) || (isShoal(act) ? __t('three things lie there, take two') : __t('{0} of both tides, a wave of {1}% each', [plural(springLen(cm), 'turn', 'turns'), surgePct(cm)]))}</span>
        </button>{/if}
      </div>
    {/if}
  </div>
  {#if walk && things.length}
    <div class="shore">
      <div class="small"><strong>{__t('On the beach')}</strong> · {may > 1 ? __t('take {0} of them, for no turn', [may]) : __t('take one of them, for no turn')}{#if extra > 0}{' · '}{__t('each heals {0}% HP', [extra])}{/if}</div>
      <div class="things">
        {#each things as id, i (id)}
          <button class="thing" disabled={busy || !live} onclick={() => ontake(id)} title={i < KEYS.length ? __t('Key {0}', [KEYS[i]]) : undefined}><FindIcon {id} /><span class="tx"><strong>{NAME[id]()}</strong><span class="small">{DOES[id](findPct(cm, id))}</span></span></button>
        {/each}
      </div>
    </div>
  {/if}
</div>

<style>
  .tides { --w: #4fa8c9; --s: #d9bd86; display: grid; grid-template-columns: 132px minmax(0, 1fr) minmax(0, 1.1fr); gap: 0.4rem 0.8rem; align-items: center; padding: 0.55rem 0.6rem; border-radius: 10px;
    border: 1px solid color-mix(in srgb, var(--s) 35%, var(--line)); background: linear-gradient(100deg, color-mix(in srgb, var(--s) 15%, var(--panel-2)), var(--panel-2) 60%); transition: border-color 0.6s; }
  .tides.high { border-color: color-mix(in srgb, var(--w) 60%, transparent); background: linear-gradient(100deg, color-mix(in srgb, var(--w) 24%, var(--panel-2)), color-mix(in srgb, var(--w) 7%, var(--panel-2))); }
  .tides.spring { border-color: color-mix(in srgb, #cfe4ff 70%, transparent); background: linear-gradient(100deg, color-mix(in srgb, #7fb4ff 30%, var(--panel-2)), color-mix(in srgb, var(--w) 14%, var(--panel-2))); box-shadow: 0 0 16px color-mix(in srgb, #7fb4ff 35%, transparent); }
  .scene svg { display: block; width: 100%; }
  .sky { fill: color-mix(in srgb, #3d5a80 38%, #15181d); }
  .disc { fill: color-mix(in srgb, #dfe9ff 13%, transparent); }
  .lit { fill: #e9edf7; }
  .full .lit { filter: drop-shadow(0 0 6px #dfe9ff); }
  .beach { fill: color-mix(in srgb, var(--s) 72%, #3a3022); }
  .post { fill: none; stroke: #5d4630; stroke-width: 3; stroke-linecap: round; }
  .post path + path { stroke-width: 1.200; stroke: #a78a5f; }
  .water { transform: translateY(42px); transition: transform 1.1s cubic-bezier(0.4, 0, 0.3, 1); }
  .high .water { transform: translateY(16px); }
  .spring .water { transform: translateY(4px); }
  .deep { fill: color-mix(in srgb, var(--w) 72%, transparent); }
  .foam { fill: none; stroke: #e4f6fb; stroke-width: 2; stroke-linecap: round; }
  .deep, .foam { animation: roll 3.400s linear infinite; }
  .spring .deep, .spring .foam { animation-duration: 1.500s; }
  @keyframes roll { to { transform: translateX(-32px); } }
  .mid, .end { min-width: 0; display: grid; gap: 0.25rem; overflow-wrap: anywhere; }
  .ttl strong { color: color-mix(in srgb, var(--s) 75%, var(--text)); }
  .high .ttl strong, .spring .ttl strong { color: color-mix(in srgb, var(--w) 65%, var(--text)); }
  .soon { font-weight: 600; color: color-mix(in srgb, var(--w) 60%, var(--text)); }
  .coll { display: flex; align-items: center; gap: 0.45rem; }
  .drops { display: inline-flex; flex-wrap: wrap; gap: 3px; }
  .drops svg { width: 13px; height: 17px; overflow: visible; }
  .drops path { fill: color-mix(in srgb, var(--w) 14%, transparent); stroke: color-mix(in srgb, var(--w) 70%, #000); stroke-width: 1.200; transition: fill 0.3s; }
  .drops .on path { fill: var(--w); stroke: #d6f1fa; }
  .btns { display: grid; grid-template-columns: repeat(auto-fit, minmax(8rem, 1fr)); gap: 0.4rem; }
  .do { display: grid; gap: 0.1rem; justify-items: center; align-content: center; text-align: center; min-width: 0; overflow-wrap: anywhere; line-height: 1.25; }
  .do.hot { border-color: var(--w); background: linear-gradient(100deg, color-mix(in srgb, var(--w) 32%, var(--panel-2)), var(--panel-2)); }
  .shore { grid-column: 1 / -1; min-width: 0; display: grid; gap: 0.35rem; padding-top: 0.45rem; border-top: 1px dashed color-mix(in srgb, var(--s) 45%, transparent); }
  .things { display: grid; grid-template-columns: repeat(auto-fit, minmax(10.500rem, 1fr)); gap: 0.4rem; }
  .thing { display: flex; align-items: center; gap: 0.5rem; min-width: 0; text-align: left; padding: 0.35rem 0.5rem; border-color: color-mix(in srgb, var(--s) 45%, transparent); background: color-mix(in srgb, var(--s) 12%, var(--panel-2)); }
  .thing:hover:not(:disabled) { background: color-mix(in srgb, var(--s) 24%, var(--panel-2)); }
  .tx { display: grid; min-width: 0; line-height: 1.25; overflow-wrap: anywhere; }
  @media (max-width: 760px) {
    .tides { grid-template-columns: 96px minmax(0, 1fr); }
    .end { grid-column: 1 / -1; }
    .things { grid-template-columns: repeat(2, minmax(0, 1fr)); }
  }
  @media (prefers-reduced-motion: reduce) { .deep, .foam { animation: none; } .water { transition: none; } }
</style>
