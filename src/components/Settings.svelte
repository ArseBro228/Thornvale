<script lang="ts">
  import Tabs from './Tabs.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { friends, setFriendNotices } from '../lib/friends.svelte';
  // v0.6.8: Settings menu (top-right gear button). Account, login and email moved here from the Hero tab.
  import { changePassword, game, saveGuest, signOut } from '../lib/game.svelte';
  import { prefs, savePrefs } from '../lib/prefs.svelte';
  import { LANGS, i18n, setLang } from '../lib/i18n/index.svelte';
  import { app, installApp } from '../lib/pwa.svelte';

  let { onclose, onnews }: { onclose: () => void; onnews: () => void } = $props();

  const c = $derived(game.me!.character);
  const isGuest = $derived(Boolean(game.session?.user.is_anonymous));
  let email = $state('');
  let password = $state('');
  let password2 = $state('');
  let changingPw = $state(false);
  const pwMismatch = $derived(password2 !== '' && password !== password2);

  $effect(() => {
    void prefs.compactBag;
    void prefs.flavor;
    void prefs.confirmSell;
    void prefs.confirmDismantle;
    void prefs.chatHidden;
    void prefs.textSize;
    savePrefs();
  });
  let view = $state<'display' | 'account' | 'app'>('display');
</script>

<div class="backdrop" role="presentation" onclick={onclose}>
  <div class="panel stack modal" role="dialog" aria-label="Settings" tabindex="-1" onclick={(e) => e.stopPropagation()} onkeydown={(e) => e.key === 'Escape' && onclose()}>
    <div class="spread">
      <h2>Settings</h2>
      <button class="x" onclick={onclose} aria-label="Close">✕</button>
    </div>

    <Tabs label="Settings" value={view} onpick={(v) => (view = v as typeof view)}
      tabs={[{ id: 'display', label: 'Display' }, { id: 'account', label: 'Account', dot: isGuest }, { id: 'app', label: 'App' }]} />

    {#if view === 'display'}
    <section class="stack">
      <h3>🌐 Language</h3>
      <div class="row langs" data-noi18n>
        {#each LANGS as l (l.code)}
          <button class:primary={i18n.lang === l.code} aria-pressed={i18n.lang === l.code} title={l.name} onclick={() => i18n.lang !== l.code && setLang(l.code)}>{l.native}{l.published ? '' : ' (hidden)'}</button>
        {/each}
      </div>
      <p class="small muted">Anything not translated yet shows in English.</p>
    </section>

    <section class="stack">
      <div class="tsize">
        <span>Text size</span>
        <div class="seg" role="group" aria-label="Text size">
          <button class:on={prefs.textSize === 'normal'} onclick={() => (prefs.textSize = 'normal')} style="font-size: 0.9rem">Standard</button>
          <button class:on={prefs.textSize === 'large'} onclick={() => (prefs.textSize = 'large')} style="font-size: 1.02rem">Bigger</button>
          <button class:on={prefs.textSize === 'xlarge'} onclick={() => (prefs.textSize = 'xlarge')} style="font-size: 1.15rem">Biggest</button>
        </div>
      </div>
      <label class="opt"><input type="checkbox" bind:checked={prefs.compactBag} /> <span>Compact bag: one line per item, tap an item for details</span></label>
      <label class="opt"><input type="checkbox" bind:checked={prefs.flavor} /> <span>Show flavor text on items</span></label>
      <label class="opt"><input type="checkbox" bind:checked={prefs.confirmSell} /> <span>Ask before selling a single item</span></label>
      <label class="opt"><input type="checkbox" bind:checked={prefs.confirmDismantle} /> <span>Ask before dismantling a single item</span></label>
      <label class="opt"><input type="checkbox" checked={friends.notices} onchange={(e) => setFriendNotices(e.currentTarget.checked)} /> <span>Tell me when a friend comes online</span></label>
      <label class="opt"><input type="checkbox" bind:checked={prefs.chatHidden} /> <span>Hide the chat panel on wide screens (the game uses the whole width; the 💬 button brings it back)</span></label>
    </section>

    {:else if view === 'account'}
    <section class="stack">
      {#if isGuest}
        <p class="small">
          You are playing as a guest. <strong>If you log out or clear your browser, this hero is lost.</strong> Save it with
          an email and password to log back in any time, on any device. Your hero, items and progress stay the same.
        </p>
        <form
          class="stack"
          onsubmit={async (e) => {
            e.preventDefault();
            if (email && password && !pwMismatch && (await saveGuest(email, password))) password = password2 = '';
          }}
        >
          <input type="email" autocomplete="email" bind:value={email} placeholder="you@example.com" required />
          <input type="password" autocomplete="new-password" minlength="8" maxlength="72" bind:value={password} placeholder="Password (8+ characters)" required />
          <input type="password" autocomplete="new-password" bind:value={password2} placeholder="Password again" required />
          {#if pwMismatch}<p class="small bad">The passwords don't match.</p>{/if}
          <button class="primary" type="submit" disabled={game.busy || pwMismatch}>Save my hero</button>
        </form>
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
      onclick={async () => {
        if (!isGuest || await confirm('Log out of a guest hero? You will not be able to get back in. Save it with an email and password first.')) void signOut();
      }}>Log out</button>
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
      {:else if app.iosHint}
        <p class="small">To play Thornvale as an app on iPhone or iPad, in Safari:</p>
        <ol class="small steps">
          <li>Tap the Share button (the square with an arrow).</li>
          <li>Choose Add to Home Screen, then Add.</li>
          <li>Open Thornvale from its new icon.</li>
        </ol>
      {:else}
        <p class="small muted">To install Thornvale as an app, open it in Chrome, Edge or Samsung Internet (on iPhone: Safari) and use the browser's menu: Install app, or Add to Home Screen.</p>
      {/if}
    </section>

    {/if}

    <section class="row foot">
      <button onclick={() => { onclose(); game.guideOpen = true; }}>? Guide</button>
      <button onclick={() => { onclose(); onnews(); }}>What's new (v{__APP_VERSION__})</button>
    </section>
  </div>
</div>

<style>
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.65); display: grid; place-items: center; z-index: 25; padding: 1rem; }
  .modal { max-width: 460px; width: 100%; max-height: 88vh; overflow: auto; }
  h3 { margin: 0; }
  form.stack input { width: 100%; }
  .bad { color: var(--bad); margin: 0; }
  .opt { display: flex; gap: 0.6rem; align-items: flex-start; cursor: pointer; }
  .opt input { margin-top: 0.2rem; width: 18px; height: 18px; flex: none; }
  .x { min-width: 38px; }
  .tsize { display: flex; flex-wrap: wrap; gap: 0.4rem 0.8rem; align-items: center; justify-content: space-between; }
  .seg { display: flex; flex-wrap: wrap; gap: 0.3rem; flex: 1 1 14rem; }
  .seg button { flex: 1 1 auto; padding: 0.35rem 0.3rem; }
  .seg button.on { border-color: var(--accent); color: var(--accent); background: color-mix(in srgb, var(--accent) 12%, transparent); }
  .steps { margin: 0; padding-left: 1.3rem; }
  .danger { border-color: color-mix(in srgb, var(--bad) 60%, var(--line)); color: var(--bad); }
  section + section, section + button { border-top: 1px solid var(--line); padding-top: 0.75rem; }
</style>
