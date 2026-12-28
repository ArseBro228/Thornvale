<script lang="ts">
  import { createHero, game, signOut } from '../lib/game.svelte';
  import { CLASSES } from '../lib/types';
  import { CLASS_ORDER } from '../lib/classinfo';
  import LangPicker from './LangPicker.svelte';
  import Backdrop from './Backdrop.svelte';
  import Fold from './Fold.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { lazy } from '../lib/lazy';
  import { screen } from '../lib/screen.svelte';

  const AccountData = lazy('AccountData');

  let name = $state('');
  const w = $derived(game.world);
  const here = $derived(!w.of || w.have >= w.of);
  const valid = $derived(/^[A-Za-z][A-Za-z0-9_]{2,15}$/.test(name));
  /** Why the button is off: said as soon as something is typed that cannot be a name. */
  const wrong = $derived(!name || valid ? '' : /[^A-Za-z0-9_]/.test(name) ? __t('Only the letters A to Z, digits and _ can stand in a name.') : /^[^A-Za-z]/.test(name) ? __t('A name begins with a letter.') : __t('A name has at least 3 letters.'));
  const sent = $derived(game.busy && valid && !game.authError);
</script>

<Backdrop />
<main class="wrap">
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
    <label>
      <span class="q">What is your hero called?</span>
      <input {@attach (el) => { if (!screen.phone) el.focus(); }} bind:value={name} maxlength="16" autocomplete="off" autocapitalize="words" spellcheck="false" oninput={() => (game.authError = null)} aria-invalid={!!game.authError || !!wrong} aria-describedby="name-rule" />
      <span class="small" id="name-rule" class:bad={!!game.authError || !!wrong} class:muted={!game.authError && !wrong} role="status">{game.authError || wrong || __t('3 to 16 letters from A to Z. You also log in with this name.')}</span>
    </label>
    <button class="primary" type="submit" disabled={!valid || game.busy}>Enter Thornvale</button>
    {#if !here}
      <!-- v0.40.7: the name can be chosen while the world is still coming in. -->
      <div role="status">
        <p class="small {sent ? '' : 'muted'}">{sent ? __t('{0} is on the way. The game begins when the whole world is here: {1} of {2} parts.', [name, w.have, w.of]) : __t('The world is still coming in: {0} of {1} parts. You can choose a name meanwhile.', [w.have, w.of])}</p>
        <div class="bar thin"><div style="width:{(100 * w.have) / w.of}%; background: var(--accent)"></div></div>
      </div>
    {/if}
    <p class="small">
      Next you choose your race. Then you wake up as a castaway on Hearthmoor Isle: its story teaches you the game step by step,
      and you choose your class in its town. At level 6 a ship takes you to the kingdom you choose.
    </p>
    <Fold id="create-classes" title="The classes" plain>
      <div class="classes">
        {#each CLASS_ORDER.map((id) => CLASSES[id]) as c}
          <div class="cls">
            <strong>{c.name}</strong>
            <span class="muted small">{c.blurb}</span>
          </div>
        {/each}
      </div>
    </Fold>
    <div class="spread">
      <button class="link small" type="button" onclick={() => (game.guideOpen = true)}>How to play</button>
      <button class="link small" type="button" onclick={signOut}>Log out</button>
    </div>
  </form>
  <div class="panel own"><AccountData /></div>
</main>

<style>
  .wrap { position: relative; z-index: 1; max-width: 560px; margin: 6vh auto; padding: 1rem; }
  @media (max-aspect-ratio: 1/1) { .wrap { margin-top: calc(56.25vw - 2.5rem); } }
  form > button.primary { width: 100%; }
  .own { margin-top: 0.75rem; padding: 0.2rem 1rem; }
  .top h1 { margin: 0; text-wrap: balance; }
  @media (max-width: 480px) { .top h1 { font-size: 1.35rem; } }
  label { display: grid; gap: 0.4rem; }
  .q { font-weight: 600; }
  [role='status'] p { margin: 0 0 0.35rem; }
  input { width: 100%; }
  .classes { display: grid; gap: 0.5rem; }
  .cls { display: flex; flex-direction: column; gap: 0.2rem; padding: 0.5rem 0.75rem; border: 1px solid var(--line); border-radius: 8px; }
</style>
