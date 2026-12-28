<script lang="ts">
  import { holdFocus } from '../lib/modal';
  import { confirm as askConfirm } from '../lib/ask.svelte';
  // v0.20.0: choose a kingdom or the neutral Free City of Ashcross. Shown once to every hero after the race
  // picker; the Hero tab opens it again (mode 'change') to change sides for gold.
  import { onMount } from 'svelte';
  import { game, ISLE_REGIONS, onIsle } from '../lib/game.svelte';
  import { sides, loadSides, openSides, chooseSide, changeSide, sideChangeCost, sideName, type Side } from '../lib/sides.svelte';
  import { kingdom, loadKingdom } from '../lib/kingdom.svelte';
  import { loadRaces, raceName } from '../lib/races.svelte';
  import { fmtDur, trData, __t } from '../lib/i18n/index.svelte';
  import { myQuests, TRAINERS, type Quest } from '../lib/city.svelte';
  import { POST_LEVEL } from '../lib/types';
  import SaveCard from './SaveCard.svelte';
  import ArtIcon from './ArtIcon.svelte';
  import ArtSlot from './ArtSlot.svelte';

  let { mode = 'first', onclose }: { mode?: 'first' | 'change'; onclose?: () => void } = $props();

  const me = $derived(game.me?.character);
  let pick = $state<string | null>(null);
  const chosen = $derived(sides.list.find((s) => s.id === pick) ?? null);
  // v0.33.6: heroes of a fallen kingdom choose again once for free; player kingdoms take 15 heroes per land.
  const free = $derived(!!kingdom.data?.exile);
  const cost = $derived(free && mode === 'change' ? 0 : sideChangeCost(me?.level ?? 1));
  const crownOf = (s: Side) => (s.kind === 'crown' ? kingdom.data?.kingdoms.find((k) => k.id === s.id) ?? null : null);
  const full = (s: Side) => { const k = crownOf(s); return !!k && (k.citizens ?? 0) >= (k.citizens_max ?? Infinity); };
  const borderFee = $derived(game.me?.border_fee ?? Math.max(600, 100 * (me?.level ?? 1)));

  onMount(() => { void loadSides().then(loadKingdom); void loadRaces(); });

  /** v0.40.0: what the ship does with the quests of the isle: the finished ones are paid, the others stay behind. */
  function goodbye(): string {
    const isle = myQuests().filter((q) => q.id !== 'story_banner' && !(q.npc in TRAINERS) && q.npc !== 'steward' && (q.npc !== 'board' || isleDeed(q)));
    const names = (list: Quest[]) => list.map((q) => q.title).join(', ');
    const paid = names(isle.filter((q) => q.status === 'ready' && q.npc !== 'board')), left = names(isle.filter((q) => q.status === 'active'));
    return (paid ? ' ' + __t('Your finished quests are paid as you leave: {0}.', [paid]) : '') + (left ? ' ' + __t('These stay behind unfinished: {0}.', [left]) : '');
  }
  const isleDeed = (q: Quest) => ISLE_REGIONS.has((q.kind === 'land' ? q.target : game.zones.find((z) => z.id === (q.kind === 'zone' ? q.target : game.monsters.find((m) => m.id === q.target)?.zone_id))?.region) ?? '');
  /** Minutes of road, one way, over the whole story of the steward: on the post as far as it goes, then on foot (tests/db/work_close_by.test.mjs counts them on the map). */
  const STORY_ROAD: Record<string, number> = { sunreach: 512, duskmere: 545, kaldmark: 423, sylvarran: 608, valdremar: 619, varnholt: 506, ashcross: 0 };

  async function confirm() {
    if (!chosen) return;
    if (mode === 'first') {
      if (onIsle() && !await askConfirm(__t('Sail for {0}? You cannot come back to Hearthmoor Isle.', [trData(chosen.capital)]) + goodbye(), { yes: 'Set sail', danger: true })) return;
      await chooseSide(chosen.id);
      if (game.me?.character.side) onclose?.();
    } else {
      await changeSide(chosen.id);
      if (game.me?.character.side === chosen.id) onclose?.();
    }
  }
</script>

<div class="backdrop">
  <div class="panel sheet" role="dialog" aria-modal="true" aria-labelledby="side-title" tabindex="-1" data-stays={onclose ? undefined : true} {@attach holdFocus} onkeydown={(e) => e.key === 'Escape' && onclose?.()}>
    <ArtSlot slot="side-picker" />
    <div class="spread">
      <h2 id="side-title">{mode === 'first' ? 'Choose your side' : 'Change sides'}</h2>
      {#if mode === 'change' || onclose}<button onclick={() => onclose?.()} aria-label="Close">✕</button>{/if}
    </div>
    {#if mode === 'first'}
      <p class="small">Six kingdoms fight over the ruins of the Empire of Vael, and the Free City of Ashcross stands between them, bound to no crown.
        Swear to a kingdom for its protection and its perks, or stay free in Ashcross. Your guild, your enemies and your home capital follow from this choice.
        You can change sides later, but it costs {cost.toLocaleString()} gold at your level and then waits 7 days.</p>
    {:else}
      <p class="small">You belong to <strong>{sideName(me?.side)}</strong>. {#if free}Your kingdom has fallen, so this change is <strong>free</strong>. It works only in a city,{:else}Changing sides costs <strong>{cost.toLocaleString()} gold</strong> (500 per level), works only in a city,{/if} and you must then wait 7 days before changing again. You leave a kingdom guild of another side.</p>
    {/if}
    {#if !sides.loaded}
      <p class="muted">Loading…</p>
    {:else}
      <div class="grid">
        {#each openSides() as s (s.id)}
          {@const k = crownOf(s)}
          <button class="side" class:on={pick === s.id} class:mine={me?.side === s.id} disabled={(mode === 'change' && me?.side === s.id) || full(s)}
            onclick={() => (pick = s.id)} aria-pressed={pick === s.id} style="--c:{s.color}">
            <span class="head"><ArtIcon art={`crest-${s.id}`} size={56} round><span class="crest">{s.crest}</span></ArtIcon><strong>{trData(s.name)}</strong>
              {#if s.kind === 'neutral'}<span class="tag">neutral</span>{/if}
              {#if s.kind === 'crown'}<span class="tag">player kingdom</span>{/if}
              {#if s.home_race && s.home_race === me?.race}<span class="tag kin" title="Home of your race">your people</span>{/if}</span>
            {#if k}
              <span class="small muted">Ruled by {k.guild_name} [{k.tag}] · heroes {k.citizens}/{k.citizens_max} {#if full(s)}· full{" "}{/if}{#if k.level}· its capital's land is level {k.level}{/if}</span>
            {:else}
              <span class="small muted">{trData(s.dir)}</span>
              <span class="small">{trData(s.blurb)}</span>
            {/if}
            <span class="small good">＋ {trData(s.advantage)}</span>
            <span class="small bad">－ {trData(s.drawback)}</span>
            {#if s.suits}<span class="small muted">Suits: {trData(s.suits)}</span>{/if}
          </button>
        {/each}
      </div>
      {#if chosen}
        <div class="lore small" style="--c:{chosen.color}">
          {#if chosen.kind === 'crown'}<p>A kingdom of players: it lives as long as its guilds hold their lands. If it falls, its heroes choose a new side once for free.</p>{:else}<p>{trData(chosen.lore)}</p>{/if}
          <p class="muted">Capital: {trData(chosen.capital)} {#if chosen.towns}· towns: {trData(chosen.towns)}{/if} {#if chosen.home_race}· home of the {raceName(chosen.home_race)}{/if}</p>
          {#if chosen.later}<p class="muted">⏳ {trData(chosen.later)}</p>{/if}
          {#if mode === 'first' && chosen.id in STORY_ROAD}
            <p class="muted">🚶 {STORY_ROAD[chosen.id] ? __t("The steward's tasks lead far into the land: about {0} of road for all of them together. The crown's post carries you for free up to level {1}, and a horse of your own makes the rest shorter.", [fmtDur(STORY_ROAD[chosen.id] * 60), POST_LEVEL]) : __t("The steward's tasks all lie close to the city.")}</p>
          {/if}
          {#if mode === 'first' && onIsle()}
            <p class="muted">⛵ The ship sails at once and lands you at the docks of {trData(chosen.capital)}. No ship comes back to the isle. The lands of the other crowns ask a border writ of {borderFee.toLocaleString()} gold at your level for each 24 hours you spend in them.</p>
          {/if}
        </div>
      {/if}
      <!-- Under the banners: above them it pushed every one of them off a phone's screen. -->
      {#if mode === 'first' && onIsle()}<SaveCard sail />{/if}
      <!-- v0.34.2: always in view, or a tap on a side seems to do nothing. -->
      <button class="primary go" disabled={!chosen || game.busy} onclick={confirm}>
        {#if !chosen}Pick a side
        {:else if mode === 'change' && free}Join {trData(chosen.name)} for free
        {:else if mode === 'change'}Join {trData(chosen.name)} for {cost.toLocaleString()} gold
        {:else if chosen.kind === 'neutral'}{onIsle() ? 'Sail to' : 'Stay free in'} {trData(chosen.name)}
        {:else}Swear to {trData(chosen.name)}{onIsle() ? ' and sail' : ''}{/if}
      </button>
    {/if}
  </div>
</div>

<style>
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.6); display: flex; align-items: flex-start; justify-content: center; z-index: 90; overflow-y: auto; padding: 4vh 0.75rem 0; }
  .sheet { width: min(960px, 100%); margin-bottom: 4vh; display: flex; flex-direction: column; gap: 0.75rem; }
  h2 { margin: 0; }
  .go { position: sticky; bottom: 0.75rem; z-index: 1; box-shadow: 0 0 0 0.75rem var(--panel); }
  .go:disabled { opacity: 1; background: var(--panel-2, var(--panel)); color: var(--muted); }
  .grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(260px, 1fr)); gap: 0.5rem; }
  .side { display: flex; flex-direction: column; gap: 0.3rem; text-align: left; padding: 0.6rem 0.75rem; border: 1px solid var(--line); border-left: 4px solid var(--c); border-radius: 8px; background: transparent; color: inherit; cursor: pointer; }
  .side.on { border-color: var(--c); box-shadow: 0 0 0 1px var(--c) inset; }
  .side.mine { opacity: 0.55; }
  .head { display: flex; align-items: center; gap: 0.4rem; flex-wrap: wrap; }
  .crest { font-size: 1.2em; }
  .tag { font-size: 0.75em; border: 1px solid var(--line); border-radius: 999px; padding: 0 0.45rem; }
  .tag.kin { border-color: var(--good, #7fbf7f); color: var(--good, #7fbf7f); }
  .good { color: var(--good, #7fbf7f); }
  .bad { color: var(--bad, #d98a7a); }
  .lore { border-left: 3px solid var(--c); padding-left: 0.75rem; }
  .lore p { margin: 0.2rem 0; }
</style>
