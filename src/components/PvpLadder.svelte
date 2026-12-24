<script lang="ts">
  import { holdFocus } from '../lib/modal';
  import Info from './Info.svelte';
  import ArtSlot from './ArtSlot.svelte';
  // v0.15.0: the duel ladder: the best twenty by duel rating.
  import { game } from '../lib/game.svelte';
  import { lookAt } from '../lib/herolook.svelte';
  import { className } from '../lib/types';
  import { pvp } from '../lib/pvp.svelte';
  const l = $derived(pvp.ladder);
  const close = () => (pvp.ladderOpen = false);
</script>

<div class="backdrop" role="presentation" onclick={close}>
  <div class="panel stack modal" role="dialog" aria-label="Duel ladder" tabindex="-1" {@attach holdFocus} onclick={(e) => e.stopPropagation()} onkeydown={(e) => e.key === 'Escape' && close()}>
    <ArtSlot slot="scene-pvp-ladder" />
    <div class="spread">
      <h2>🏆 Duel ladder<Info>Every hero starts at 1000. A live one-on-one fight moves rating from the loser to the winner: more for beating a stronger duellist, less each time you fight the same hero again within a day. Party fights do not count.</Info></h2>
      <button class="x" onclick={close} aria-label="Close">✕</button>
    </div>
    {#if !l}
      <p class="muted">Loading…</p>
    {:else}
      {#if l.me}<p>Your rating: <strong>{l.me.rating}</strong> <span class="muted small">· {l.me.wins} won, {l.me.losses} lost (all fights)</span></p>{/if}
      {#if !l.top.length}
        <p class="muted">Nobody has fought a live duel yet. Be the first: challenge a hero under “Here now”.</p>
      {:else}
        <ol class="top">
          {#each l.top as h, i (h.name)}
            <li class:me={h.name === game.me?.character.name}>
              <span class="rank">{i + 1}</span>
              <span class="nm"><button class="hname" title="See the hero" onclick={() => lookAt(h.name)}><strong>{h.name}</strong></button> <span class="muted small">{className(h.class)} {h.level}</span></span>
              <span class="muted small">{h.wins}W {h.losses}L</span>
              <strong class="rt">{h.rating}</strong>
            </li>
          {/each}
        </ol>
      {/if}
    {/if}
  </div>
</div>

<style>
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.65); display: grid; place-items: center; z-index: 64; padding: 1rem; }
  .modal { max-width: 460px; width: 100%; max-height: 88vh; overflow: auto; }
  .x { background: transparent; border: none; font-size: 1.1rem; }
  .top { list-style: none; margin: 0; padding: 0; display: grid; gap: 0.15rem; }
  .top li { display: grid; grid-template-columns: 1.8rem 1fr auto 3rem; gap: 0.5rem; align-items: baseline; padding: 0.3rem 0.4rem; border-radius: 6px; }
  .top li:nth-child(odd) { background: rgba(255, 255, 255, 0.03); }
  .top li.me { outline: 1px solid var(--accent); }
  .rank { color: var(--muted); text-align: right; }
  .rt { text-align: right; color: var(--accent); }
  .nm { min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
</style>
