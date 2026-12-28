<script lang="ts">
  import { DISCORD, legal } from '../lib/contact';
  import { i18n } from '../lib/i18n/index.svelte';
  import { store } from '../lib/store';
  import { door, logIn, playAsGuest, resendConfirmation, sendPasswordReset, signUp } from '../lib/login.svelte';
  import { isBusy } from '../lib/busy.svelte';
  import LangPicker from './LangPicker.svelte';
  import Backdrop from './Backdrop.svelte';
  import { tabKeys } from '../lib/tabkeys';

  // v0.34.2: somebody new gets one big button; a device that has played before opens on the log-in form.
  // v0.42.8: so does one that has something to say first (a link from a letter that no longer works).
  let mode = $state<'start' | 'login' | 'signup' | 'forgot'>(store.get('tv-known') || door.note ? 'login' : 'start');
  let login = $state('');
  let email = $state('');
  let password = $state('');
  let password2 = $state('');
  let showPw = $state(false);
  const busy = $derived(isBusy());
  let mismatch = $derived(mode === 'signup' && password2 !== '' && password !== password2);

  function go(m: typeof mode) {
    mode = m;
    door.unconfirmed = door.error = door.note = null;
    if (m === 'signup' || m === 'forgot') {
      if (login.includes('@') && !email) email = login;
    }
  }

  async function register() {
    await signUp(email, password);
    // A taken address: over to the log-in form, where both ways on are at hand.
    if (door.note) {
      mode = 'login';
      login = email.trim();
    }
  }
</script>

{#snippet wrong()}{#if door.error}<p class="small bad" role="alert">{door.error}</p>{/if}{/snippet}

<Backdrop />
<main class="wrap">
  <div class="panel stack">
    <div class="spread top">
      <h1>Thornvale</h1>
      <LangPicker />
    </div>
    {#if mode === 'start'}<p>
      The Empire of Vael is forty years dead, and the thorns that killed it are growing again. Six crowns and a free
      city fight over its ruins. You wash up alone on Hearthmoor Isle, and every hero who answers the call fights in
      the same world.
    </p>{/if}

    {#if mode === 'start'}
      <button class="primary big" disabled={busy} onclick={playAsGuest}>▶ Play now</button>
      <p class="muted small">Free, and no account needed. Save your hero with an email and password at any time, in Settings: without that, a hero cannot be reached again after logging out or from another device.</p>
      <hr />
      <div class="row two">
        <button onclick={() => go('login')}>I have a hero: log in</button>
        <button onclick={() => go('signup')}>Create account</button>
      </div>
    {:else}
    <div class="tabs" role="tablist" aria-label="Log in or create an account" use:tabKeys>
      <button role="tab" aria-selected={mode === 'login'} class:active={mode === 'login'} onclick={() => go('login')}>Log in</button>
      <button role="tab" aria-selected={mode === 'signup'} class:active={mode === 'signup'} onclick={() => go('signup')}>Create account</button>
    </div>

    {#if door.unconfirmed}
      <div class="stack confirm">
        <h3>Confirm your email</h3>
        <p class="small">
          We sent a letter to <strong>{door.unconfirmed}</strong>. Press the <strong>Confirm my email</strong>
          button in it and you come back here, logged in. Check your spam folder too.
        </p>
        <p class="small muted">If you open the link too late, log in here and have the letter sent again.</p>
        <button class="primary" type="button" disabled={busy} onclick={() => door.unconfirmed && resendConfirmation(door.unconfirmed)}>
          Send the letter again
        </button>
        <button class="link small" type="button" onclick={() => go('login')}>Back to log in</button>
      </div>
    {:else if mode === 'login'}
      {#if door.note}<p class="small note" role="status">{door.note}</p>{/if}
      <form
        class="stack"
        onsubmit={(e) => {
          e.preventDefault();
          if (login && password) void logIn(login, password);
        }}
      >
        <label class="field small">
          Hero name or email
          <input autocomplete="username" bind:value={login} required placeholder="WardenSen or you@example.com" />
        </label>
        <label class="field small">
          Password
          <input type={showPw ? 'text' : 'password'} autocomplete="current-password" bind:value={password} required aria-invalid={!!door.error} />
        </label>
        {@render wrong()}
        <label class="row small muted"><input type="checkbox" bind:checked={showPw} /> Show password</label>
        <button class="primary" type="submit" disabled={busy}>Log in</button>
        <button class="link small" type="button" onclick={() => go('forgot')}>Forgot your password?</button>
      </form>
    {:else if mode === 'signup'}
      <form
        class="stack"
        onsubmit={(e) => {
          e.preventDefault();
          if (email && password && !mismatch) void register();
        }}
      >
        <label class="field small">
          Email
          <input type="email" autocomplete="email" bind:value={email} required placeholder="you@example.com" />
        </label>
        <label class="field small">
          Password (at least 8 characters)
          <input type={showPw ? 'text' : 'password'} autocomplete="new-password" minlength="8" maxlength="72" bind:value={password} required />
        </label>
        <label class="field small">
          Password again
          <input type={showPw ? 'text' : 'password'} autocomplete="new-password" bind:value={password2} required />
        </label>
        {#if mismatch}<p class="small bad">The passwords don't match.</p>{:else}{@render wrong()}{/if}
        <label class="row small muted"><input type="checkbox" bind:checked={showPw} /> Show password</label>
        <button class="primary" type="submit" disabled={busy || mismatch}>Create account</button>
        <p class="muted small">
          Next you name your hero. That name is also your username: you can log in with it or with your email. Your
          email is never shown to other players.
        </p>
      </form>
    {:else}
      <form
        class="stack"
        onsubmit={(e) => {
          e.preventDefault();
          if (email) void sendPasswordReset(email);
        }}
      >
        <p class="small">Enter your account's email and we'll send you a link to set a new password.</p>
        <input class="wide" type="email" autocomplete="email" bind:value={email} required placeholder="you@example.com" aria-label="Email" />
        {@render wrong()}
        <button class="primary" type="submit" disabled={busy}>Send reset link</button>
        <p class="muted small">No email arriving? Ask an admin in chat or on <a href={DISCORD} target="_blank" rel="noopener noreferrer">Discord</a>: they can set a new password for your hero.</p>
        <button class="link small" type="button" onclick={() => go('login')}>Back to log in</button>
      </form>
    {/if}

    <hr />
    <button class="link small" type="button" onclick={() => go('start')}>New here? Play now without an account</button>
    {/if}
    <p class="muted small">Questions or trouble? We are on <a href={DISCORD} target="_blank" rel="noopener noreferrer">Discord</a>.</p>
    <p class="muted small"><a href={legal('privacy', i18n.lang)} target="_blank" rel="noopener">Privacy</a> · <a href={legal('terms', i18n.lang)} target="_blank" rel="noopener">Terms</a></p>
  </div>
</main>

<style>
  .wrap { position: relative; z-index: 1; max-width: 480px; margin: 8vh auto; padding: 1rem; }
  /* v0.28.2: on phones the painted picture sits whole across the top; the form starts below it. */
  @media (max-aspect-ratio: 1/1) { .wrap { margin-top: calc(56.25vw - 2.5rem); } }
  .top h1 { margin: 0; }
  hr { border: none; border-top: 1px solid var(--line); width: 100%; }
  .big { width: 100%; font-size: 1.15rem; padding: 0.8rem; }
  .two button { flex: 1 1 10rem; }
  .tabs { display: flex; gap: 0.25rem; }
  .tabs button { flex: 1; }
  .tabs button.active { border-color: var(--accent); color: var(--accent); background: var(--chosen); }
  .field { display: flex; flex-direction: column; gap: 0.3rem; }
  .field input, .wide { width: 100%; }
  form > button { display: block; width: 100%; }
  form > button.link { width: auto; margin-left: auto; margin-right: auto; }
  .bad { color: var(--bad-text); margin: 0; }
  .note { margin-bottom: 0; padding: 0.6rem 0.8rem; border: 1px solid var(--accent); border-radius: 8px; }
  .confirm h3 { margin: 0; }
  .confirm > button { display: block; width: 100%; }
  .confirm > button.link { width: auto; margin-left: auto; margin-right: auto; }
</style>
