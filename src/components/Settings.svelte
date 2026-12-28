<script lang="ts">
  import Window from './Window.svelte';
  import { DISCORD } from '../lib/contact';
  import { support } from '../lib/support.svelte';
  import Tabs from './Tabs.svelte';
  import { friends, setFriendNotices } from '../lib/friends.svelte';
  // v0.6.8: Settings menu (top-right gear button). Account, login and email moved here from the Hero tab.
  import { changePassword, game, leave } from '../lib/game.svelte';
  import { saveStep } from '../lib/authlink';
  import SaveHero from './SaveHero.svelte';
  import { lazy } from '../lib/lazy';
  import { prefs, savePrefs } from '../lib/prefs.svelte';
  import { LANGS, i18n, setLang } from '../lib/i18n/index.svelte';
  import { app, installApp } from '../lib/pwa.svelte';

  const AccountData = lazy('AccountData');

  let { onclose, onnews, start = 'display' }: { onclose: () => void; onnews: () => void; start?: 'display' | 'account' | 'app' } = $props();

  const c = $derived(game.me!.character);
  const step = $derived(saveStep(game.session?.user));
  const isGuest = $derived(step === 'guest' || step === 'letter');
  let password = $state('');
  let password2 = $state('');
  let changingPw = $state(false);
  const pwMismatch = $derived(password2 !== '' && password !== password2);

  $effect(() => {
    void prefs.flavor;
    void prefs.confirmSell;
    void prefs.confirmGood;
    void prefs.confirmDismantle;
    void prefs.chatHidden;
    void prefs.keys;
    void prefs.textSize;
    savePrefs();
  });
  // svelte-ignore state_referenced_locally
  let view = $state(start);
</script>

<Window title="Settings" {onclose} width={480} at={view}>
  {#snippet tabs()}<Tabs label="Settings" value={view} onpick={(v) => (view = v as typeof view)}
      tabs={[{ id: 'display', label: 'Display' }, { id: 'account', label: 'Account', alert: step !== 'saved' }, { id: 'app', label: 'App' }]} />{/snippet}

    {#if view === 'display'}
    <section class="stack">
      <h3>🌐 Language</h3>
      <div class="row langs" data-noi18n>
        {#each LANGS as l (l.code)}
          <button class="chip" class:on={i18n.lang === l.code} aria-pressed={i18n.lang === l.code} title={l.name} onclick={() => i18n.lang !== l.code && setLang(l.code)}>{l.native}{l.published ? '' : ' (hidden)'}</button>
        {/each}
      </div>
      <p class="small muted">Anything not translated yet shows in English.</p>
    </section>

    <section class="stack">
      <div class="tsize">
        <span>Text size</span>
        <div class="seg" role="group" aria-label="Text size">
          <button class="chip" class:on={prefs.textSize === 'normal'} aria-pressed={prefs.textSize === 'normal'} onclick={() => (prefs.textSize = 'normal')} style="font-size: 0.9rem">Standard</button>
          <button class="chip" class:on={prefs.textSize === 'large'} aria-pressed={prefs.textSize === 'large'} onclick={() => (prefs.textSize = 'large')} style="font-size: 1.02rem">Bigger</button>
          <button class="chip" class:on={prefs.textSize === 'xlarge'} aria-pressed={prefs.textSize === 'xlarge'} onclick={() => (prefs.textSize = 'xlarge')} style="font-size: 1.15rem">Biggest</button>
        </div>
      </div>
      <label class="opt"><input type="checkbox" bind:checked={prefs.flavor} /> <span>Show flavor text on items</span></label>
      <label class="opt"><input type="checkbox" bind:checked={prefs.confirmGood} /> <span>Ask before selling a rare, upgraded or enchanted item</span></label>
      <label class="opt"><input type="checkbox" bind:checked={prefs.confirmSell} /> <span>Ask before selling a single item</span></label>
      <label class="opt"><input type="checkbox" bind:checked={prefs.confirmDismantle} /> <span>Ask before dismantling a single item</span></label>
      <label class="opt"><input type="checkbox" checked={friends.notices} onchange={(e) => setFriendNotices(e.currentTarget.checked)} /> <span>Tell me when a friend comes online</span></label>
      <label class="opt"><input type="checkbox" bind:checked={prefs.chatHidden} /> <span>Hide the chat panel on wide screens (the game uses the whole width; the 💬 button brings it back)</span></label>
      <label class="opt"><input type="checkbox" bind:checked={prefs.keys} /> <span>Single keys as shortcuts (P opens the pouch, A attacks). Switch them off if you talk to your device.</span></label>
    </section>

    {:else if view === 'account'}
    <section class="stack">
      {#if isGuest}
        <p class="small">
          You are playing as a guest. <strong>If you log out or clear your browser, this hero is lost.</strong> Save it with
          an email and password to log back in any time, on any device. Your hero, items and progress stay the same.
        </p>
        <SaveHero />
      {:else if step === 'password'}
        <SaveHero />
      {:else}
        <p class="small">
          Log in with your hero name <strong>{c.name}</strong> or your email <span class="muted">{game.session?.user.email}</span>,
          plus your password.
        </p>
        {#if changingPw}
          <form
            class="stack"
            onsubmit={async (e) => {
              e.preventDefault();
              if (password && !pwMismatch && (await changePassword(password))) {
                password = password2 = '';
                changingPw = false;
              }
            }}
          >
            <input type="password" autocomplete="new-password" minlength="8" maxlength="72" bind:value={password} placeholder="New password (8+ characters)" required />
            <input type="password" autocomplete="new-password" bind:value={password2} placeholder="New password again" required />
            {#if pwMismatch}<p class="small bad">The passwords don't match.</p>{/if}
            <div class="row">
              <button class="primary" type="submit" disabled={game.busy || pwMismatch}>Save password</button>
              <button type="button" onclick={() => (changingPw = false)}>Cancel</button>
            </div>
          </form>
        {:else}
          <button onclick={() => (changingPw = true)}>Change password</button>
        {/if}
      {/if}
    </section>
    <button
      class="danger"
      onclick={() => void leave()}>Log out</button>
    <section><AccountData /></section>
    {:else}
    <!-- v0.25.9: the game as an installed app. -->
    <section class="stack">
      {#if app.standalone}
        <p class="small">You are playing in the Thornvale app. New versions arrive on their own, like on the website.</p>
      {:else if app.installed}
        <p class="small">Thornvale is installed. Open it from your home screen or your apps.</p>
      {:else if app.canInstall}
        <p class="small">Install Thornvale as an app: it gets its own icon and window, starts faster and keeps more of the game on your device. It is still the same game and the same hero, and it updates itself.</p>
        <button class="primary" onclick={() => void installApp()}>Install the app</button>
      {:else if app.iosHint && step !== 'saved'}
        <!-- v0.40.9: an app on the iPhone's home screen has a storage of its own: a guest hero does not come along. -->
        <p class="small">On iPhone and iPad the icon on the home screen starts without the hero you play here. Save your hero first, then add the icon and log in from it.</p>
        <button class="primary" onclick={() => (view = 'account')}>Save your hero</button>
      {:else if app.iosHint}
        <p class="small">To play Thornvale as an app on iPhone or iPad, in Safari:</p>
        <ol class="small steps">
          <li>Tap the Share button (the square with an arrow).</li>
          <li>Choose Add to Home Screen, then Add.</li>
          <li>Open Thornvale from its new icon and log in there.</li>
        </ol>
      {:else}
        <p class="small muted">To install Thornvale as an app, open it in Chrome, Edge or Samsung Internet (on iPhone: Safari) and use the browser's menu: Install app, or Add to Home Screen.</p>
      {/if}
    </section>

    {/if}

  <div class="row last">
    <button class="small" onclick={() => { onclose(); game.guideOpen = true; }}>? Guide</button>
    <button class="small" onclick={() => { onclose(); onnews(); }}>What's new (v{__APP_VERSION__})</button>
    <button class="small" onclick={() => { onclose(); support.open = true; }}>Write to support</button>
    <a class="small" href={DISCORD} target="_blank" rel="noopener noreferrer">💬 Help and ideas: Discord</a>
  </div>
</Window>

<style>
  .last { padding-top: 0.8rem; border-top: 1px solid var(--line); }
  @media (pointer: coarse) { .last a { display: inline-flex; align-items: center; min-height: var(--h-2); } }
  h3 { margin: 0; }
  form.stack input { width: 100%; }
  .bad { color: var(--bad-text); margin: 0; }
  .opt { display: flex; gap: 0.6rem; align-items: flex-start; cursor: pointer; padding: 0.2rem 0; }
  .opt input { margin: 0.12rem 0 0; width: 18px; height: 18px; min-height: 0; padding: 0; flex: none; }
  .tsize { display: flex; flex-wrap: wrap; gap: 0.4rem 0.8rem; align-items: center; justify-content: space-between; }
  .seg { display: flex; flex-wrap: wrap; gap: 0.3rem; flex: 1 1 14rem; }
  .seg button { flex: 1 1 auto; padding: 0.35rem 0.3rem; }
  .steps { margin: 0; padding-left: 1.3rem; }
  .danger { border-color: color-mix(in srgb, var(--bad) 60%, var(--line)); color: var(--bad-text); }
  section + section, section + button, button + section { border-top: 1px solid var(--line); padding-top: 0.75rem; }
</style>
