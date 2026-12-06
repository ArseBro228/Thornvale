<script lang="ts">
  import { game, playAsGuest, sendMagicLink } from '../lib/game.svelte';
  let email = $state('');
</script>

<div class="wrap">
  <div class="panel stack">
    <h1>Thornvale</h1>
    <p>
      The valley was quiet for a hundred years. Now the thorns are growing again, and every hero who answers the call
      fights in the same world.
    </p>
    <button class="primary" disabled={game.busy} onclick={playAsGuest}>Play now as a guest</button>
    <p class="muted small">You can save your guest hero with an email later, from the Hero tab.</p>
    <hr />
    <form
      class="row"
      onsubmit={(e) => {
        e.preventDefault();
        if (email) void sendMagicLink(email);
      }}
    >
      <input type="email" placeholder="you@example.com" bind:value={email} required style="flex:1" />
      <button type="submit">Email me a sign-in link</button>
    </form>
  </div>
</div>

<style>
  .wrap { max-width: 480px; margin: 8vh auto; padding: 1rem; }
  hr { border: none; border-top: 1px solid var(--line); }
</style>
