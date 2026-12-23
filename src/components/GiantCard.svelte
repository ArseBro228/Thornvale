<script lang="ts">
  // v0.38.2: what a giant is about to do, and what the party can do about it.
  import { __t } from '../lib/i18n/index.svelte';
  import { blowShare, GIANT, giantView, type GiantState } from '../lib/giants';
  import { TRICKS } from '../lib/giantwords';
  import type { PartyHero } from '../lib/types';
  import Info from './Info.svelte';

  let { gi, turn, hp, max, last, heroes, me }: { gi: GiantState; turn: number; hp: number; max: number; last: boolean; heroes: PartyHero[]; me: string } = $props();

  const up = $derived(heroes.filter((h) => h.status === 'active'));
  const v = $derived(giantView(gi, turn, hp, max, last, up.length));
  const nameOf = (id: string) => (id === me ? __t('you') : heroes.find((h) => h.character_id === id)?.name ?? '');
  const under = $derived(v.blow ? up.filter((h) => h.guarding || h.character_id === v.blow!.id).length : 0);
  /** v0.38.6: who shelters the light in this turn. */
  const shelter = $derived(up.filter((h) => h.guarding));
  const pct = (x: number) => Math.round(x * 100);
  const iGuard = $derived(!!heroes.find((h) => h.character_id === me)?.guarding);
</script>

<div class="giant small" role="status">
  <div class="head"><strong>🦴 {__t('A giant')}</strong> <span class="muted wide">{__t('it fights as if at least three heroes had come')}</span>
    <Info label={__t('What a giant does')}>
      <p>{__t('Its health and its strikes are made for three heroes. Fewer may try, but it does not get any smaller.')}</p>
      {#each gi.tr as t (t)}<p><strong>{TRICKS[t].name}.</strong> {TRICKS[t].text}</p>{/each}
      <p><strong>{__t('Two must finish it.')}</strong> {__t('When only one hero strikes it in the turn it falls, it gets up once more with {0}% of its health.', [Math.round(GIANT.up * 100)])}</p>
    </Info></div>
  {#if v.held}
    {@const mine = v.held.id === me}
    <div class="now urgent">
      <p>✊ <strong>{mine ? __t('It holds you.') : __t('It holds {0}.', [nameOf(v.held.id)])}</strong>
        {mine ? __t('You can only Defend and use your belt. The others can tear you loose.') : __t('Hit it hard this turn to tear them loose.')}
        {__t('Each turn in its grip costs {0}% of a hero\'s health.', [Math.round(GIANT.crush * 100)])}{v.held.last ? ' ' + __t('This is the last turn of the grip.') : ''}</p>
      <div class="bar" role="progressbar" aria-valuemin="0" aria-valuemax={v.held.need} aria-valuenow={Math.min(v.held.done, v.held.need)} aria-label={__t('Damage that tears the hero loose')}>
        <i style:width="{Math.min(100, (v.held.done / v.held.need) * 100)}%"></i><span>{v.held.done.toLocaleString()} / {v.held.need.toLocaleString()}</span></div>
    </div>
  {/if}
  {#if v.blow}
    {@const mine = v.blow.id === me}
    <div class="now" class:urgent={v.blow.now}>
      {#if v.blow.now}
        <p>🦶 <strong>{mine ? __t('The great blow falls on you at the end of this turn.') : __t('The great blow falls on {0} at the end of this turn.', [nameOf(v.blow.id)])}</strong>
          {iGuard ? __t('You stand under it and take your share.') : __t('Defend, and you stand under it too and take a share.')}</p>
        <p class="share">{#each up as h (h.character_id)}<i class:in={h.guarding || h.character_id === v.blow.id} title={h.name}></i>{/each}
          <span>{__t('{0} of {1} stand under it: {2}% of their health each, half of that for whoever Defends.', [under, up.length, blowShare(under)])}</span></p>
      {:else}
        <p>🦶 <strong>{mine ? __t('It raises itself over you.') : __t('It raises itself over {0}.', [nameOf(v.blow.id)])}</strong>
          {__t('The great blow falls at the end of the NEXT turn. Get your health up now, and keep Defend for then: everybody who Defends shares the blow.')}</p>
      {/if}
    </div>
  {/if}
  {#if v.sweep}<div class="now urgent"><p>🌊 <strong>{__t('It sweeps the whole field at the end of this turn.')}</strong> {__t('Everybody loses about {0}% of their health. Defend to halve it.', [Math.round(GIANT.sweep * 100)])}</p></div>{/if}
  {#if v.snuff}
    {@const held = shelter.length >= v.snuff.need}
    <div class="now" class:urgent={!held}><p>🏮 <strong>{__t('It draws the light in.')}</strong>
      {held ? __t('The light is sheltered by {0}. The others may strike.', [shelter.map((h) => (h.character_id === me ? __t('you') : h.name)).join(', ')])
        : __t('{0} of {1} heroes shelter the light. Defend to stand over the flame, or everybody strikes {2}% weaker for two turns.', [shelter.length, v.snuff.need, pct(GIANT.dark)])}</p></div>
  {/if}
  {#each v.chains as pair (pair[0])}
    {@const two = pair.map((id) => up.find((h) => h.character_id === id))}
    {#if two[0] && two[1]}
      {@const holds = two.filter((h) => h!.guarding).length}
      {@const mine = pair.includes(me)}
      {@const other = two.find((h) => h!.character_id !== me)!}
      <div class="now" class:urgent={mine && holds !== 1}><p>⛓ <strong>{mine ? __t('You are chained to {0}.', [other.name]) : __t('{0} and {1} are chained together.', [two[0].name, two[1].name])}</strong>
        {#if holds === 1}{mine ? (iGuard ? __t('You hold, so {0} must not Defend.', [other.name]) : __t('{0} holds: strike, and do not Defend.', [other.name])) : __t('{0} holds, the other one strikes.', [two.find((h) => h!.guarding)!.name])}
        {:else if holds === 2}{__t('Both of them Defend: the chain drags both and takes {0}% of their health.', [pct(GIANT.chain)])}
        {:else}{__t('One of the two must Defend, and the other must not. If both do the same, both lose {0}% of their health.', [pct(GIANT.chain)])}{/if}</p></div>
    {/if}
  {/each}
  {#if v.ledge && v.ledge.need > 0}
    {@const held = shelter.length >= v.ledge.need}
    <div class="now" class:urgent={!held}><p>🪨 <strong>{__t('The ground is breaking.')}</strong>
      {held ? __t('{0} of you hold it together. The others may strike.', [shelter.length])
        : __t('{0} of {1} heroes hold it together. Defend to kneel down, or everybody on their feet loses {2}% of their health.', [shelter.length, v.ledge.need, pct(GIANT.ledge)])}</p></div>
  {/if}
  {#if v.stare}
    {@const mine = v.stare.id === me}
    <div class="now urgent"><p>👁 <strong>{__t('Its hungry eye is open.')}</strong> {__t('At the end of this turn it strikes whoever has hurt it the most in it, and the harder, the bigger their share is. Strike it evenly.')}</p>
      {#if v.stare.id}<p>{mine ? __t('Now it looks at you: {0}% of the damage is yours. That costs {1}% of your health, half of it if you Defend.', [pct(v.stare.share), pct(v.stare.hurt)])
        : __t('Now it looks at {0}: {1}% of the damage. That costs {2}% of their health, half of it if they Defend.', [nameOf(v.stare.id), pct(v.stare.share), pct(v.stare.hurt)])}</p>{/if}
    </div>
  {/if}
  {#if v.two}<div class="now"><p>⚔ <strong>{__t('Two must finish it.')}</strong> {__t('Strike it together in the turn it falls, or it gets up once more.')}</p></div>{/if}
</div>

<style>
  .giant { border: 1px solid #6d5a48; border-radius: 10px; padding: 0.45rem 0.6rem; display: grid; grid-template-columns: minmax(0, 1fr); gap: 0.4rem; background: rgba(168, 143, 122, 0.07); }
  .head { display: flex; flex-wrap: wrap; gap: 0.15rem 0.45rem; align-items: center; }
  @media (max-width: 720px) { .wide { display: none; } }
  .now { border-left: 3px solid var(--accent); padding-left: 0.55rem; }
  .now.urgent { border-color: #c4553f; }
  .now.urgent strong { color: #e58a74; }
  p { margin: 0; }
  .bar { position: relative; height: 1.15rem; margin-top: 0.3rem; border-radius: 6px; overflow: hidden; background: rgba(0, 0, 0, 0.35); }
  .bar i { position: absolute; inset: 0 auto 0 0; background: #7a9a4e; transition: width 0.3s; }
  .bar span { position: relative; display: block; text-align: center; font-size: 0.78rem; line-height: 1.15rem; }
  .share { display: flex; flex-wrap: wrap; gap: 0.2rem 0.3rem; align-items: center; margin-top: 0.25rem; }
  .share i { width: 0.8rem; height: 0.8rem; border-radius: 50%; border: 1.5px solid #c4a26a; }
  .share i.in { background: #c4a26a; }
  .share span { margin-left: 0.2rem; }
</style>
