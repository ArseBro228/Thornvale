<script lang="ts">
  // v0.29.5: the hero's painted portrait (race + class + look). With `pick`, only the two looks are offered so the player can choose or change; without a picture yet nothing is drawn.
  import { act, game } from '../lib/game.svelte';
  import { heroArt } from '../lib/art';
  import { faceHidden } from '../lib/gearslots';
  import type { Character } from '../lib/types';

  let { c, size = 72, pick = false }: { c: Character; size?: number; pick?: boolean } = $props();
  const url = $derived(heroArt(c.race, c.class, c.portrait, faceHidden(game.me?.inventory ?? [])));
  // v0.42.4: a look is chosen, but what the hero wears over the face hides it: say so, or the choice seems to do nothing
  const covered = $derived(!!c.portrait && url !== heroArt(c.race, c.class, c.portrait));
  // one picture for both looks (hero-any-<class>) leaves nothing to choose
  const looks = $derived((['m', 'f'] as const).map((l) => ({ l, url: heroArt(c.race, c.class, l) })).filter((x, i, all) => x.url && (i === 0 || x.url !== all[0].url)));
  let busy = $state(false);
  async function choose(l: 'm' | 'f') {
    if (busy || l === c.portrait) return;
    busy = true;
    try { await act('set_portrait', { p_look: l }); } finally { busy = false; }
  }
</script>

{#if url && !pick}
  <img class="pf" src={url} alt="" width={size} height={size} style="--s:{size}px" />
{:else if pick && looks.length > 1}
  <div class="pick">
    <div class="opts" role="group" aria-label={url ? 'Change portrait' : 'Choose your portrait'}>
      <span class="small muted">{url ? 'Portrait' : 'Choose your portrait'}</span>
      {#each looks as o (o.l)}
        <button class="opt" class:on={o.l === c.portrait} disabled={busy} onclick={() => choose(o.l)} title={o.l === 'm' ? 'Man' : 'Woman'} aria-pressed={o.l === c.portrait}>
          <img src={o.url} alt={o.l === 'm' ? 'Man' : 'Woman'} width="40" height="40" />
        </button>
      {/each}
    </div>
    {#if covered}<span class="small muted">Your headgear covers your face. Take it off to show the portrait you chose.</span>{/if}
  </div>
{/if}

<style>
  .pf { width: var(--s); height: var(--s); flex: none; border-radius: 0.5rem; border: 1px solid color-mix(in srgb, var(--accent) 45%, transparent); object-fit: cover; display: block; }
  .pick { display: flex; align-items: center; gap: 0.3rem 0.6rem; flex-wrap: wrap; }
  .opts { display: flex; align-items: center; gap: 0.35rem; flex-wrap: wrap; }
  .opt { padding: 0; border-radius: 0.4rem; border: 2px solid transparent; background: none; line-height: 0; min-height: 0; }
  .opt.on { border-color: var(--accent); }
  .opt img { width: 40px; height: 40px; border-radius: 0.3rem; object-fit: cover; display: block; }
</style>
