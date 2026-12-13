<script lang="ts">
  // v0.20.2: who may buy a listing: the seller's guild, their kingdom or everyone. The fee grows with the reach.
  import { AH_SCOPES, SCOPE_ICON, SCOPE_LABEL, listingFee, type AhScope } from '../lib/city.svelte';
  import { game } from '../lib/game.svelte';
  import { guild, loadGuild } from '../lib/guild.svelte';
  import { loadSides, sideName, sideOf } from '../lib/sides.svelte';

  let { scope = $bindable(), price }: { scope: AhScope; price: number } = $props();

  $effect(() => {
    void loadSides();
    if (!guild.mine && !guild.missing) void loadGuild();
  });
  const c = $derived(game.me!.character);
  const side = $derived(sideOf(c.side));
  const hasGuild = $derived(!!guild.mine?.guild);
  const usable = (s: AhScope) => (s === 'guild' ? hasGuild : s === 'kingdom' ? !!c.side : true);
  const fee = (s: AhScope) => listingFee(Math.max(1, Math.floor(price || 0)), s, side?.fx);
  // Fall back to Everyone when the chosen reach is no longer open (left the guild).
  $effect(() => {
    if (!usable(scope)) scope = 'global';
  });
  const why = (s: AhScope) =>
    s === 'guild' ? (hasGuild ? `Only members of ${guild.mine?.guild?.name ?? 'your guild'} can see and buy it` : 'Join a guild first')
    : s === 'kingdom' ? (c.side ? `Only heroes of ${sideName(c.side)} can see and buy it` : 'Choose your side first')
    : 'Every hero can see and buy it';
</script>

<div class="scope" role="radiogroup" aria-label="Who may buy">
  <span class="small muted">Who may buy</span>
  <div class="opts">
    {#each AH_SCOPES as s (s)}
      <button type="button" class="opt" class:on={scope === s} role="radio" aria-checked={scope === s}
        disabled={!usable(s)} title={why(s)} onclick={() => (scope = s)}>
        <span class="ic" aria-hidden="true">{SCOPE_ICON[s]}</span>
        <span class="nm">{SCOPE_LABEL[s]}</span>
        <span class="fee small">fee {fee(s).toLocaleString()}g</span>
      </button>
    {/each}
  </div>
  <p class="small muted hint">{why(scope)}.</p>
</div>

<style>
  .scope { display: flex; flex-direction: column; gap: 0.3rem; }
  .opts { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 0.35rem; }
  .opt { display: flex; flex-direction: column; align-items: center; gap: 0.1rem; padding: 0.4rem 0.3rem; min-height: 56px; border-radius: 8px; }
  .opt.on { border-color: var(--accent); color: var(--accent); background: color-mix(in srgb, var(--accent) 12%, var(--panel-2)); }
  .opt:disabled { opacity: 0.45; }
  .ic { font-size: 1.05rem; line-height: 1; }
  .nm { font-size: 0.85rem; }
  .fee { opacity: 0.85; }
  .hint { margin: 0; }
</style>
