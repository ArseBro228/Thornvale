<script lang="ts">
  // v0.20.2: who may buy a listing: the seller's guild, their kingdom or everyone. The fee grows with the reach.
  // v0.42.3: with `order` it asks who may sell to you (Wanted.svelte); there the fee is the same for everybody.
  import { __t } from '../lib/i18n/index.svelte';
  import { AH_SCOPES, SCOPE_ICON, SCOPE_LABEL, listingFee, type AhScope } from '../lib/city.svelte';
  import { game } from '../lib/game.svelte';
  import { guild, loadGuild } from '../lib/guild.svelte';
  import { loadSides, sideName, sideOf } from '../lib/sides.svelte';
  import Price from './Price.svelte';

  let { scope = $bindable(), price, order = false, haggle = 0 }: { scope: AhScope; price: number; order?: boolean; /** see listingFee() */ haggle?: number } = $props();
  const ask = $derived(order ? __t('Who may sell to you') : __t('Who may buy'));

  $effect(() => {
    void loadSides();
    if (!guild.mine) void loadGuild();
  });
  const c = $derived(game.me!.character);
  const side = $derived(sideOf(c.side));
  const hasGuild = $derived(!!guild.mine?.guild);
  const usable = (s: AhScope) => (s === 'guild' ? hasGuild : s === 'kingdom' ? !!c.side : true);
  const fee = (s: AhScope) => listingFee(Math.max(1, Math.floor(price || 0)), s, side?.fx, haggle);
  // Fall back to Everyone when the chosen reach is no longer open (left the guild).
  $effect(() => {
    if (!usable(scope)) scope = 'global';
  });
  const why = (s: AhScope) => (order ? whyOrder(s) :
    s === 'guild' ? (hasGuild ? `Only members of ${guild.mine?.guild?.name ?? 'your guild'} can see and buy it` : 'Join a guild first')
    : s === 'kingdom' ? (c.side ? `Only heroes of ${sideName(c.side)} can see and buy it` : 'Choose your side first')
    : 'Every hero can see and buy it');
  const whyOrder = (s: AhScope) =>
    s === 'guild' ? (hasGuild ? __t('Only your guild sees it') : 'Join a guild first')
    : s === 'kingdom' ? (c.side ? __t('Only heroes of your kingdom see it') : 'Choose your side first')
    : __t('Every hero sees it');
</script>

<div class="scope" role="radiogroup" aria-label={ask}>
  <span class="small muted">{ask}</span>
  <div class="opts">
    {#each AH_SCOPES as s (s)}
      <button type="button" class="opt" class:on={scope === s} role="radio" aria-checked={scope === s}
        disabled={!usable(s)} title={why(s)} onclick={() => (scope = s)}>
        <span class="ic" aria-hidden="true">{SCOPE_ICON[s]}</span>
        <span class="nm">{SCOPE_LABEL[s]}</span>
        {#if !order}<span class="fee small">fee <Price n={fee(s)} /></span>{/if}
      </button>
    {/each}
  </div>
  <p class="small muted hint">{why(scope)}.</p>
</div>

<style>
  .scope { display: flex; flex-direction: column; gap: 0.3rem; }
  .opts { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 0.35rem; }
  .opt { display: flex; flex-direction: column; align-items: center; gap: 0.1rem; padding: 0.4rem 0.3rem; min-height: var(--h-4); justify-content: center; border-radius: var(--r-2); }
  .opt.on { border-color: var(--accent); color: var(--accent); background: var(--chosen); }
  .opt:disabled { border-style: dashed; color: var(--muted); opacity: 1; }
  .ic { font-size: 1.05rem; line-height: 1; }
  .nm { font-size: var(--fs-2); }
  .hint { margin: 0; }
</style>
