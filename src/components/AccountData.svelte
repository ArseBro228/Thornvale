<script lang="ts">
  // v0.40.2: everything about the account itself, in one fold: the file with one's data, the e-mail address, deleting. In Settings,
  // and on the two screens where there are no Settings: no hero yet, and banned.
  import { legal } from '../lib/contact';
  import { changeEmail, checkEmail, deleteAccount, takeData } from '../lib/account';
  import { saveStep } from '../lib/authlink';
  import { game } from '../lib/game.svelte';
  import { i18n } from '../lib/i18n/index.svelte';
  import Fold from './Fold.svelte';

  const user = $derived(game.session?.user);
  const saved = $derived(saveStep(user) === 'saved' && !!user?.email);
  let asking = $state(false);
  let email = $state('');
</script>

<Fold id="account-data" title="Your account and data" plain>
  {#if saved}
    {#if user?.new_email && !asking}
      <p class="small">We sent letters to <strong data-noi18n>{user.new_email}</strong> and <span data-noi18n>{user.email}</span>. Open the link in each one you get. Until then your old address holds.</p>
      <div class="row">
        <button class="primary" disabled={game.busy} onclick={() => void checkEmail()}>I opened the links</button>
        <button disabled={game.busy} onclick={() => { email = user?.new_email ?? ''; asking = true; }}>Send them again</button>
      </div>
    {:else if asking}
      <form class="stack" onsubmit={async (e) => { e.preventDefault(); if (email && (await changeEmail(email))) { asking = false; email = ''; } }}>
        <input type="email" autocomplete="email" bind:value={email} placeholder="you@example.com" aria-label="New email" required />
        <div class="row">
          <button class="primary" type="submit" disabled={game.busy}>Save the new address</button>
          <button type="button" onclick={() => (asking = false)}>Cancel</button>
        </div>
      </form>
    {:else}
      <div><button onclick={() => (asking = true)}>Change email</button></div>
    {/if}
  {/if}
  <div><button disabled={game.busy} onclick={() => void takeData()}>Download my data</button></div>
  <p class="small muted">A file with everything the game keeps about you.</p>
  <div><button class="danger" disabled={game.busy} onclick={() => void deleteAccount()}>Delete my account</button></div>
  <p class="small links"><a href={legal('privacy', i18n.lang)} target="_blank" rel="noopener">Privacy</a> · <a href={legal('terms', i18n.lang)} target="_blank" rel="noopener">Terms</a></p>
</Fold>

<style>
  p { margin: 0; }
  div:not(.row) { padding-top: 0.5rem; }
  form input { width: 100%; }
  button { min-height: 2.75rem; }
  .danger { border-color: color-mix(in srgb, var(--bad) 60%, var(--line)); color: var(--bad-text); }
  .links { padding-top: 0.2rem; }
  .links a { padding: 0.5rem 0.2rem; }
</style>
