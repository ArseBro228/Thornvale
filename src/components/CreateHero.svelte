<script lang="ts">
  import { createHero, game, signOut } from '../lib/game.svelte';
  import { CLASSES } from '../lib/types';
  import LangPicker from './LangPicker.svelte';

  let name = $state('');
  const valid = $derived(/^[A-Za-z][A-Za-z0-9_]{2,15}$/.test(name));
</script>

<div class="wrap">
  <form
    class="panel stack"
    onsubmit={(e) => {
      e.preventDefault();
      if (valid) void createHero(name);
    }}
  >
    <div class="spread top">
      <h1>Create your hero</h1>
      <LangPicker />
    </div>
    <label class="stack">
      <span class="muted small">Name (3-16 letters, numbers or _). It is also your username for logging in.</span>
      <input bind:value={name} maxlength="16" autocomplete="off" />
      <span class="small en-note">Names must be written in English (Latin letters A-Z).</span>
    </label>
    <p class="small">
      Every hero starts as a <strong>castaway</strong>: the only one the sea gave back from the wreck of the Gull, on the
      shore of Hearthmoor Isle. The isle's story teaches you the game step by step, up to level 6, and then a ship takes
      you to the banner you choose. There is no way back. On the way, the trainers of Hearthmoor's class hall take
      recruits. Finish one's initiation quest to join their class:
    </p>
    <div class="classes">
      {#each Object.values(CLASSES) as c (c.name)}
        <div class="cls">
          <strong>{c.name}</strong>
          <span class="muted small">{c.blurb}</span>
        </div>
      {/each}
    </div>
    <p class="small muted">Next you choose your race.</p>
    <button class="primary" type="submit" disabled={!valid || game.busy}>Enter Thornvale</button>
    <div class="spread">
      <button class="link small" type="button" onclick={() => (game.guideOpen = true)}>How to play</button>
      <button class="link small" type="button" onclick={signOut}>Log out</button>
    </div>
  </form>
</div>

<style>
  .wrap { max-width: 560px; margin: 6vh auto; padding: 1rem; }
  .top h1 { margin: 0; }
  label.stack { display: block; }
  input { width: 100%; }
  .classes { display: grid; gap: 0.5rem; }
  .cls { display: flex; flex-direction: column; gap: 0.2rem; padding: 0.5rem 0.75rem; border: 1px solid var(--line); border-radius: 8px; }
</style>
