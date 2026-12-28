<script lang="ts">
  import { changePassword, game } from '../lib/game.svelte';
  let password = $state('');
  let password2 = $state('');
  let mismatch = $derived(password2 !== '' && password !== password2);
</script>

<div class="wrap">
  <form
    class="panel stack"
    onsubmit={(e) => {
      e.preventDefault();
      if (password && !mismatch) void changePassword(password);
    }}
  >
    <h2>Set a new password</h2>
    <p class="small">You opened a password reset link. Choose a new password for your account.</p>
    <input type="password" autocomplete="new-password" placeholder="New password (8+ characters)" minlength="8" maxlength="72" bind:value={password} required />
    <input type="password" autocomplete="new-password" placeholder="New password again" bind:value={password2} required />
    {#if mismatch}<p class="small bad">The passwords don't match.</p>{/if}
    <button class="primary" type="submit" disabled={game.busy || mismatch}>Save password</button>
    <button class="link small" type="button" onclick={() => (game.passwordRecovery = false)}>Skip</button>
  </form>
</div>

<style>
  .wrap { max-width: 420px; margin: 8vh auto; padding: 1rem; }
  .bad { color: var(--bad-text); margin: 0; }
</style>
