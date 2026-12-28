<script lang="ts">
  /**
   * v0.35.3: the two souls of a Twinsoul in a fight: the Day on the left, the Night on the right, each with the health it has left. The one who
   * is out stands in the light, the one inside waits with its Rest or its Grudge. Used by the fight screen and by the ring.
   */
  import type { ClassMech } from '../lib/classmech';
  import { alonePct, dayPct, freshPct, giftPct, grudgeBlow, isAlone, isBoth, isProvoke, isRiven, isSide, nightPct, otherSoul, restPct, sideBlow, soulRefuse, soulTop, type Soul } from '../lib/soul';
  import { __t, plural } from '../lib/i18n/index.svelte';
  import type { Skill } from '../lib/types';
  import Info from './Info.svelte';
  import SoulMark from './SoulMark.svelte';

  let { cm, hp, max, turn, kit, why, busy = false, live = true, ondo, onswap }: {
    cm: ClassMech; /** health of the one who is out, and of a whole soul */ hp: number; max: number; /** the turn (the round in the ring) */ turn: number;
    /** Side by Side or Say That Again, in no slot */ kit: Skill[]; /** why a skill cannot be used now, '' when it can */ why: (s: Skill) => string;
    busy?: boolean; /** is it your turn? */ live?: boolean; ondo: (s: Skill) => void; onswap: () => void;
  } = $props();

  const alone = $derived(isAlone(cm)), both = $derived(isBoth(cm)), riven = $derived(isRiven(cm));
  const inn = $derived(otherSoul(cm.a));
  const n = $derived(cm.n ?? 0), top = $derived(soulTop(cm));
  const no = $derived(soulRefuse(cm, turn));
  const act = $derived(kit.find((s) => isSide(s) || isProvoke(s)));
  /** Something hurts the one inside, and waits there. */
  const sore = $derived(Object.values(cm.oa ?? {}).some((v) => (Array.isArray(v) ? v.length > 0 : !!v)));
  const life = (s: Soul) => Math.max(0, s === cm.a ? hp : (cm.oh ?? 0));
  const share = (s: Soul) => Math.max(0, Math.min(100, (100 * life(s)) / Math.max(1, max)));
  const NAME = { d: 'The Day', n: 'The Night' } as const;
  const where = (s: Soul) => (alone && s !== cm.a ? __t('has fallen') : both || s === cm.a ? __t('is out') : __t('inside'));
  /** What changing places would do now. */
  const gain = $derived.by(() => {
    if (no === 'done') return __t('you have changed places this turn');
    if (riven) return n > 0 ? __t('a blow of {0}% of attack', [grudgeBlow(cm)]) : __t('no Grudge, no blow');
    const out = n > 0 ? __t('its first blow +{0}%', [freshPct(cm, n)]) : __t('not rested yet');
    if (cm.k !== 'kindred') return out;
    return `${out} · ${cm.a === 'd' ? __t('leaves a shield of {0}% HP', [giftPct(cm)]) : __t('leaves {0}% mana', [giftPct(cm)])}`;
  });
</script>

{#snippet soul(s: Soul)}
  {@const out = both || s === cm.a}
  {@const gone = alone && s !== cm.a}
  <div class="soul {s}" class:out class:gone>
    <span class="face"><SoulMark soul={s} size={out ? 46 : 36} dim={gone} /></span>
    <div class="txt">
      <div class="nm"><strong>{NAME[s]}</strong> <span class="small">{where(s)}</span></div>
      <div class="bar" role="img" aria-label={__t('{0} of {1} HP', [life(s).toLocaleString(), max.toLocaleString()])}><i style:width="{share(s)}%" class:low={share(s) < 30}></i><span>{life(s).toLocaleString()}</span></div>
      <div class="small muted">
        {#if gone}{__t('It will be there again after the fight.')}
        {:else}{s === 'd' ? __t('+{0}% damage', [dayPct(cm)]) : __t('−{0}% damage taken', [nightPct(cm)])}{#if cm.tm === s}{' '}<span class="hour" title={__t('In its own hour of the world it is twice as good')}>{__t('its hour')}</span>{/if}{/if}
      </div>
      {#if !alone && s === inn && !both}
        <div class="rest" class:full={n >= top} class:riven>
          <span class="small">{riven ? __t('Grudge') : __t('Rest')}</span>
          <span class="pips" role="img" aria-label={__t('{0} of {1}', [n, top])}>{#each { length: top } as _, i}<i class:on={i < n}></i>{/each}</span>
        </div>
        <div class="small muted">{__t('+{0}% HP a turn', [restPct(cm)])}{#if sore}{' · '}{__t('its wounds wait')}{/if}</div>
      {/if}
    </div>
  </div>
{/snippet}

<div class="souls" class:alone class:both>
  <div class="two">{@render soul('d')}{@render soul('n')}</div>
  <div class="mid">
    <div class="say">
      <strong>{alone ? __t('Alone') : both ? __t('Side by Side') : __t('Two souls')}</strong><Info label="Two souls"><p>The Day and the Night share your body. Each has a health bar of its own, and you only fall when both have fallen. Once a turn they can change places, and it takes no turn. Whoever is inside heals, and its bleeding, burning and poison wait with it.</p><p>A skill with a sun belongs to the Day, one with a moon to the Night. Press a skill of the one inside and they change places for it.</p><p>The one inside gathers Rest, and its first blow is 10% stronger for each. Inside a Riven it gathers Grudge instead, one more for every turn in which you are hit, and strikes with all of it when it comes out. At 6 it breaks out by itself, half again as hard, and the one it pushes in loses 5% of its health.</p></Info>
      <div class="small muted">
        {#if alone}{__t('+{0}% damage, and half of the skills', [alonePct(cm)])}
        {:else if both}{__t('Every skill is open, the damage is shared, and the other one adds {0}% of attack to each blow. {1} left.', [sideBlow(cm), plural(cm.sd ?? 0, 'turn', 'turns')])}
        {:else if (cm.f ?? 0) > 0}<span class="fresh">{__t('Rested: the next blow +{0}%', [freshPct(cm, cm.f ?? 0)])}</span>
        {:else if riven && n >= top}<span class="late">{__t('It will not wait any longer: it breaks out at the end of this turn.')}</span>
        {:else}{cm.a === 'd' ? __t('The Day is out. The Night is listening.') : __t('The Night is out. The Day is asleep, or says so.')}{/if}
      </div>
    </div>
    {#if live && !alone}
      <div class="btns">
        {#if !both || riven}
          <button class="do" class:hot={!no && n >= 3} disabled={busy || !!no} onclick={onswap} title={__t('Key C. Takes no turn, once a turn.')}>
            <strong>⇄ {inn === 'n' ? __t('Let the Night out') : __t('Let the Day out')}</strong>
            <span class="small">{gain}</span>
          </button>
        {/if}
        {#if act}
          <button class="do" disabled={busy || !!why(act)} onclick={() => ondo(act!)} title={__t(act.description)}>
            <strong>{__t(act.name)}</strong>
            <span class="small">{why(act) || (isProvoke(act) ? __t('+{0} Grudge for {1}% HP', [Number(act.fx?.provoke ?? 0), Math.round(100 * Number(act.fx?.hp_cost ?? 0))]) : __t('both of you, takes no turn'))}</span>
          </button>
        {/if}
      </div>
    {/if}
  </div>
</div>

<style>
  .souls { --d: #f2bd4d; --n: #8fb0ec; display: grid; gap: 0.5rem; padding: 0.55rem 0.6rem; border-radius: 10px; border: 1px solid var(--line);
    background: linear-gradient(100deg, color-mix(in srgb, var(--d) 15%, var(--panel-2)), var(--panel-2) 46%, var(--panel-2) 54%, color-mix(in srgb, var(--n) 17%, var(--panel-2))); }
  .both { border-color: color-mix(in srgb, var(--d) 50%, var(--n)); box-shadow: 0 0 14px color-mix(in srgb, var(--d) 30%, transparent); }
  .two { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 0.8rem; }
  .soul { --s: var(--d); display: flex; gap: 0.6rem; align-items: flex-start; min-width: 0; }
  .soul.n { --s: var(--n); flex-direction: row-reverse; text-align: right; }
  .face { flex: none; width: 50px; height: 50px; display: grid; place-items: center; border-radius: 50%; }
  .out .face { background: radial-gradient(circle, color-mix(in srgb, var(--s) 45%, transparent), transparent 70%); }
  .soul:not(.out) .face { opacity: 0.6; }
  .txt { flex: 1 1 auto; min-width: 0; display: grid; gap: 0.15rem; overflow-wrap: anywhere; }
  .nm strong { color: color-mix(in srgb, var(--s) 75%, var(--text)); }
  .bar { position: relative; height: 1.05rem; border-radius: 4px; overflow: hidden; background: color-mix(in srgb, var(--muted) 22%, transparent); }
  .bar i { position: absolute; inset: 0 auto 0 0; background: linear-gradient(180deg, color-mix(in srgb, var(--s) 70%, #fff), var(--s) 40%, color-mix(in srgb, var(--s) 65%, #000)); transition: width 0.3s; }
  .soul.n .bar i { inset: 0 0 0 auto; }
  .bar i.low { background: linear-gradient(180deg, #e98a7a, #c2453b 45%, #7d2722); }
  .soul:not(.out) .bar i { filter: saturate(0.6) brightness(0.8); }
  .bar span { position: relative; display: block; text-align: center; font-size: 0.78rem; line-height: 1.05rem; font-weight: 700; font-variant-numeric: tabular-nums; color: #fff; text-shadow: 0 0 3px #000, 0 1px 2px #000; }
  .gone { opacity: 0.55; }
  .hour { color: color-mix(in srgb, var(--s) 80%, var(--text)); font-weight: 600; white-space: nowrap; }
  .rest { display: flex; gap: 0.4rem; align-items: center; }
  .soul.n .rest { flex-direction: row-reverse; }
  .pips { display: inline-flex; gap: 3px; }
  .pips i { width: 11px; height: 11px; border-radius: 50%; border: 1px solid var(--s); }
  .pips i.on { background: var(--s); }
  .riven .pips i { border-radius: 2px; rotate: 45deg; width: 9px; height: 9px; margin: 0 1px; border-color: #d0544a; }
  .riven .pips i.on { background: #d0544a; }
  .riven.full .pips { animation: shake 0.9s infinite; }
  @keyframes shake { 0%, 100% { transform: none; } 20% { transform: translateX(-1.500px); } 40% { transform: translateX(1.500px); } 60% { transform: translateX(-1px); } }
  .mid { display: flex; gap: 0.6rem; align-items: center; min-width: 0; }
  .say { flex: 1 1 12rem; min-width: 0; }
  .fresh { color: var(--good); font-weight: 600; }
  .late { color: var(--bad-text); font-weight: 600; }
  .btns { flex: 0 1 auto; display: flex; gap: 0.4rem; min-width: 0; }
  .do { display: grid; gap: 0.1rem; justify-items: center; align-content: center; text-align: center; min-width: 0; overflow-wrap: anywhere; line-height: 1.25; }
  .do.hot { border-color: var(--d); background: linear-gradient(100deg, color-mix(in srgb, var(--d) 24%, var(--panel-2)), color-mix(in srgb, var(--n) 24%, var(--panel-2))); }
  @media (max-width: 620px) {
    .mid { flex-wrap: wrap; }
    .say { flex-basis: 100%; }
    .btns { flex: 1 1 100%; display: grid; grid-template-columns: repeat(auto-fit, minmax(8.5rem, 1fr)); }
    .two { gap: 0.5rem; }
    /* The sun and the moon stand beside the name and the bar; what follows takes the whole width. */
    .soul, .txt { display: block; }
    .txt > * + * { margin-top: 0.12rem; }
    .face { float: left; width: 34px; height: 38px; margin: 0 0.4rem 0 0; }
    .soul.n .face { float: right; margin: 0 0 0 0.4rem; }
    .face :global(svg) { width: 32px; height: 32px; }
    .soul:not(.out) .face :global(svg) { width: 27px; height: 27px; }
    .nm { white-space: nowrap; }
    .rest { clear: both; }
    .rest .small { white-space: nowrap; }
    .pips i { width: 9px; height: 9px; }
    .riven .pips i { width: 7px; height: 7px; }
  }
  @media (prefers-reduced-motion: reduce) { .riven.full .pips { animation: none; } }
</style>
