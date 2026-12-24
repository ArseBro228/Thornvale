<script lang="ts">
  // v0.34.2: the classes side by side, with your own hero in each one's gear, before you walk to a trainer.
  // Until now a new hero had to walk from trainer to trainer to compare them. Choosing here only leads to the
  // trainer; the class itself still comes with the initiation.
  import { holdFocus } from '../lib/modal';
  import { act, game } from '../lib/game.svelte';
  import { TRAINERS, city } from '../lib/city.svelte';
  import { CLASSES, type ClassId } from '../lib/types';
  import { ATTR, CLASS_INFO, CLASS_ORDER, FIRST_CLASSES, FIRST_WAY } from '../lib/classinfo';
  import { goTo, secondsTo } from '../lib/nextstep.svelte';
  import { heroArt } from '../lib/art';
  import { __t, fmtDur, trData } from '../lib/i18n/index.svelte';

  let { onclose }: { onclose: () => void } = $props();

  const c = $derived(game.me!.character);
  let pick = $state<ClassId | null>(null);
  // svelte-ignore state_referenced_locally
  let look = $state<'m' | 'f'>((game.me?.character.portrait as 'm' | 'f' | null) ?? 'm');
  const target = $derived(pick ? { zone: 'hearthmoor', spot: `hm_${pick}` } : null);
  const secs = $derived(target ? secondsTo(target) : null);
  const blocked = $derived(game.busy || !!c.action || !!c.auto_monster || !!game.me?.battle);
  const firstSkill = (cls: ClassId) =>
    game.skills.filter((s) => s.class === cls && s.scope === 'class').sort((a, b) => a.min_level - b.min_level || a.sort - b.sort)[0];
  const paths = (cls: ClassId) => game.roles.filter((r) => r.class === cls).sort((a, b) => a.sort - b.sort).map((r) => trData(r.name)).join(', ');
  const trial = $derived(pick ? city.town?.initiations.find((i) => i.npc === pick) : undefined);

  async function go() {
    if (!target) return;
    if (look !== c.portrait) await act('set_portrait', { p_look: look });
    onclose();
    goTo(target);
  }
</script>

{#snippet card(cls: ClassId, way?: string)}
  {@const k = CLASSES[cls]}
  {@const url = heroArt(c.race, cls, look)}
  {@const sk = firstSkill(cls)}
  <button class="cls" class:on={pick === cls} aria-pressed={pick === cls} onclick={() => (pick = cls)}>
    {#if url}<img src={url} alt="" width="88" height="88" decoding="async" />{:else}<span class="ph" aria-hidden="true">{CLASS_INFO[cls].icon}</span>{/if}
    <span class="b">
      <span class="n"><strong>{CLASS_INFO[cls].icon} {k.name}</strong><span class="tag">{ATTR[k.primary] ?? ''}</span></span>
      {#if way}<span class="small way">{way}</span>{/if}
      <span class="small">{k.blurb}</span>
      <span class="small muted">⚔ {CLASS_INFO[cls].gear}</span>
      {#if sk}<span class="small muted">✦ {__t(sk.name)}: {__t(sk.description)}</span>{/if}
    </span>
  </button>
{/snippet}

<div class="backdrop" role="presentation" onclick={onclose}>
  <div class="panel sheet" role="dialog" aria-modal="true" aria-labelledby="cc-title" tabindex="-1" {@attach holdFocus} onclick={(e) => e.stopPropagation()} onkeydown={(e) => e.key === 'Escape' && onclose()}>
    <div class="spread top">
      <h2 id="cc-title">Choose your class</h2>
      <span class="row">
        <button class="small" onclick={() => (look = look === 'm' ? 'f' : 'm')} title="The other portrait">🔄 Portrait</button>
        <button onclick={onclose} aria-label="Close">✕</button>
      </span>
    </div>
    <div class="grid">
      <h3 class="part">Good for a first hero <span class="small muted">One for each way to fight, and none has a rule of its own to learn first.</span></h3>
      {#each FIRST_CLASSES as cls (cls)}{@render card(cls, FIRST_WAY[cls])}{/each}
      <h3 class="part">More unusual <span class="small muted">Most fight by a rule of their own. You can take any of them right now too.</span></h3>
      {#each CLASS_ORDER.filter((x) => !FIRST_CLASSES.includes(x)) as cls (cls)}{@render card(cls)}{/each}
    </div>
    <div class="foot">
      {#if pick}
        <p class="small">
          {#if paths(pick)}At level 10 you choose a path: {paths(pick)}.{' '}{/if}{#if trial}First comes the initiation, {trial.title}: {trial.need} easy fights in Mossy Hollow.{/if}
        </p>
      {:else}
        <p class="small muted">Tap a class. You can change it later, but that costs a lot of gold.</p>
      {/if}
      <button class="primary" disabled={!pick || blocked} onclick={go}>
        {#if !pick}Pick a class{:else}🚶 Go to {TRAINERS[pick].name}{secs ? ` · ${fmtDur(secs)}` : ''}{/if}
      </button>
    </div>
  </div>
</div>

<style>
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.66); display: grid; place-items: center; z-index: 60; padding: 1rem; }
  .sheet { width: min(980px, 100%); max-height: 92vh; display: flex; flex-direction: column; gap: 0.6rem; padding: 0.9rem 1rem; }
  .top h2 { margin: 0; }
  .grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(min(400px, 100%), 1fr)); grid-auto-rows: max-content; gap: 0.5rem; overflow-y: auto; min-height: 0; }
  .part { grid-column: 1 / -1; margin: 0.3rem 0 0; display: grid; gap: 0.1rem; }
  .part .small { font-weight: normal; font-family: var(--font-body); text-transform: none; letter-spacing: 0; }
  .way { color: var(--good); }
  .cls { display: grid; grid-template-columns: auto minmax(0, 1fr); gap: 0.7rem; align-items: start; text-align: left; padding: 0.55rem; border: 1px solid var(--line); border-radius: 10px; background: var(--panel-2); color: inherit; font-weight: normal; }
  .cls.on { border-color: var(--accent); box-shadow: 0 0 0 1px var(--accent) inset; background: var(--chosen); }
  .cls img, .ph { width: 88px; height: 88px; border-radius: 8px; border: 1px solid color-mix(in srgb, var(--accent) 40%, transparent); object-fit: cover; }
  .ph { display: grid; place-items: center; font-size: 2.4rem; }
  .b { display: grid; gap: 0.2rem; min-width: 0; overflow-wrap: anywhere; line-height: 1.35; }
  .n { display: flex; flex-wrap: wrap; align-items: center; gap: 0.2rem 0.5rem; font-size: 1.05rem; }
  .tag { font-size: max(0.78rem, var(--fs-min)); border: 1px solid var(--line); border-radius: 999px; padding: 0 0.5rem; color: var(--muted); }
  .foot { display: grid; gap: 0.45rem; border-top: 1px solid var(--line); padding-top: 0.6rem; }
  .foot p { margin: 0; }
  .foot button { width: 100%; }
  @media (max-width: 560px) {
    .backdrop { padding: 0; place-items: end stretch; }
    .sheet { max-height: 94vh; border-radius: 14px 14px 0 0; }
    .cls img, .ph { width: 72px; height: 72px; }
    .cls:not(.on) .muted { display: none; } /* one tap shows the gear and the first skill */
  }
</style>
