<script lang="ts">
  // v0.39.8: saving a guest hero, one thing at a time: the e-mail, its letter when the server sends one, then the password.
  // The password used to be asked for together with the e-mail and thrown away when a letter had to be opened first.
  // In Settings (Account) and at the harbour, before the ship leaves the isle.
  import { changePassword, checkLetter, game, saveGuest } from '../lib/game.svelte';
  import { saveStep } from '../lib/authlink';

  const user = $derived(game.session?.user);
  const step = $derived(saveStep(user));
  let email = $state('');
  let again = $state(false);
  let password = $state('');
  let password2 = $state('');
  const mismatch = $derived(password2 !== '' && password !== password2);

  async function mail(e: Event) {
    e.preventDefault();
    if (email && (await saveGuest(email))) again = false;
  }
  async function pass(e: Event) {
    e.preventDefault();
    if (password && !mismatch && (await changePassword(password))) password = password2 = '';
  }
</script>

{#if step === 'letter' && !again}
  <p class="small">We sent a letter to <strong data-noi18n>{user?.new_email}</strong>. Open the link in it, then set your password here. Look in the spam folder too.</p>
  <div class="row">
    <button class="primary" disabled={game.busy} onclick={() => void checkLetter()}>I opened the link</button>
    <button disabled={game.busy} onclick={() => { email = user?.new_email ?? ''; again = true; }}>Send it again</button>
  </div>
{:else if step === 'guest' || step === 'letter'}
  <form class="stack" onsubmit={mail}>
    <input type="email" autocomplete="email" bind:value={email} placeholder="you@example.com" aria-label="Your email" required />
    <button class="primary" type="submit" disabled={game.busy}>Save my hero</button>
    <p class="small muted">Next you choose a password.</p>
  </form>
{:else if step === 'password'}
  <form class="stack" onsubmit={pass}>
    <p class="small">Your email <span class="muted" data-noi18n>{user?.email}</span> is saved. <strong>Now set your password:</strong> without it you cannot log in on another device.</p>
    <input type="text" name="username" autocomplete="username" value={user?.email} readonly hidden />
    <input type="password" autocomplete="new-password" minlength="8" maxlength="72" bind:value={password} placeholder="Password (8+ characters)" aria-label="Password" required />
    <input type="password" autocomplete="new-password" bind:value={password2} placeholder="Password again" aria-label="Password again" required />
    {#if mismatch}<p class="small bad">The passwords don't match.</p>{/if}
    <button class="primary" type="submit" disabled={game.busy || mismatch}>Save password</button>
  </form>
{/if}

<style>
  form input { width: 100%; }
  p { margin: 0; }
  .bad { color: var(--bad-text); }
</style>
