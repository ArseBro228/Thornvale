<script lang="ts">
  import { createHero, game, signOut } from '../lib/game.svelte';
  import { CLASSES, type ClassId } from '../lib/types';

  let name = $state('');
  let cls = $state<ClassId>('warden');
  const valid = $derived(/^[A-Za-z][A-Za-z0-9_]{2,15}$/.test(name));
</script>

<div class="wrap">
  <form
    class="panel stack"
    onsubmit={(e) => {
      e.preventDefault();
      if (valid) void createHero(name, cls);
    }}
  >
    <h1>Create your hero</h1>
    <label class="stack">
      <span class="muted small">Name (3-16 letters, numbers or _)</span>
      <input bind:value={name} maxlength="16" autocomplete="off" />
    </label>
    <div class="classes">
      {#each Object.entries(CLASSES) as [id, c] (id)}
        <button type="button" class="cls" class:chosen={cls === id} onclick={() => (cls = id as ClassId)}>
          <strong>{c.name}</strong>
          <span class="muted small">{c.blurb}</span>
        </button>
      {/each}
    </div>
    <button class="primary" type="submit" disabled={!valid || game.busy}>Enter Thornvale</button>
    <div class="spread">
      <button class="link small" type="button" onclick={() => (game.guideOpen = true)}>How to play</button>
      <button class="link small" type="button" onclick={signOut}>Sign out</button>
    </div>
  </form>
</div>

<style>
  .wrap { max-width: 560px; margin: 6vh auto; padding: 1rem; }
  label { display: block; }
  input { width: 100%; }
  .classes { display: grid; gap: 0.5rem; }
  .cls { display: flex; flex-direction: column; align-items: flex-start; text-align: left; gap: 0.2rem; padding: 0.75rem; }
  .cls.chosen { border-color: var(--accent); background: #2f2817; }
</style>
