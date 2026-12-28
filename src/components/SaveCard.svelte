<script lang="ts">
  // v0.39.8: a guest hero lives in this browser only. It is said when there is something to lose: at level 5, before the
  // ship leaves the isle, and at level 10. Each can be put away for good; the red dot on Settings stays.
  import type { Snippet } from 'svelte';
  import { game } from '../lib/game.svelte';
  import { saveDue, saveStep } from '../lib/authlink';
  import { store } from '../lib/store';
  import { app } from '../lib/pwa.svelte';
  import { trade } from '../lib/trade.svelte';
  import SaveHero from './SaveHero.svelte';

  let { sail = false, line = false, onsave, children }: { /** at the harbour: the form is part of the card */ sail?: boolean; /** v0.43.0: on a PC, a line in the hero bar: it covers nothing */ line?: boolean; onsave?: () => void; /** what has this place when no card is due */ children?: Snippet } = $props();

  const c = $derived(game.me!.character);
  const key = $derived(`tv-save-${sail ? 'sail-' : ''}${c.id}`);
  const step = $derived(saveStep(game.session?.user));
  let put = $state(0);      // put away just now
  let form = $state(false);
  const due = $derived(sail ? (step === 'saved' ? 0 : 1) : saveDue(step, c.level, app.iosHint));
  const show = $derived(due > Math.max(put, Number(store.get(key)) || 0) && (sail || (game.me?.battle?.status !== 'active' && !trade.current && !trade.offers.length)));

  function later() { put = due; store.set(key, String(due)); }
</script>

{#if show}
  <div class="save" class:sail class:line role="status">
    <span class="txt">
      <strong>{step === 'password' ? 'Set your password' : 'Save your hero'}</strong>
      <span class="why">{#if step === 'password'}Without a password you cannot log in on another device.
      {:else if line}You play as a guest.
      {:else if app.iosHint}You play as a guest, and Safari forgets a guest who stays away for a week: {c.name} would be gone. An email and a password keep your hero.
      {:else}You play as a guest: if this browser is cleared or the device is lost, {c.name} is gone. An email and a password keep your hero.{/if}</span>
    </span>
    {#if !form}
      <span class="btns">
        <button class:primary={!line} onclick={() => (sail ? (form = true) : onsave?.())}>{step === 'password' ? 'Set password' : 'Save'}</button>
        <button class="link small" onclick={later}>Not now</button>
      </span>
    {:else}<div class="form stack"><SaveHero /></div>{/if}
  </div>
{:else}{@render children?.()}{/if}

<style>
  .save {
    display: flex; align-items: center; gap: 0.5rem 0.8rem; flex-wrap: wrap; justify-content: center; padding: 0.55rem 0.8rem;
    background: var(--panel); border: 1px solid var(--bad); border-radius: 8px; font-size: max(0.9rem, var(--fs-min));
  }
  .save:not(.sail, .line) {
    position: fixed; left: 50%; bottom: 0.8rem; transform: translateX(-50%); z-index: 20; /* as InstallHint: under open windows and the phone tab bar */
    width: max-content; max-width: min(560px, calc(100vw - 1.2rem)); box-shadow: 0 6px 24px rgba(0, 0, 0, 0.5);
  }
  /* One line. The reason stands there where there is room for all of it: the hero's own state beside it comes first. */
  @media (max-width: 1500px) { .line .why { display: none; } }
  .line { flex: none; max-width: 100%; height: 1.75rem; flex-wrap: nowrap; padding: 0 0.4rem 0 0.65rem; font-size: var(--fs-2); }
  .line .txt { flex: 0 1 auto; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .line .btns { flex: none; }
  .line .btns button { min-height: 0; padding: 0 0.6rem; line-height: 1.4rem; white-space: nowrap; }
  .txt { flex: 1 1 16rem; min-width: 0; }
  .btns { display: flex; gap: 0.5rem; align-items: center; }
  .form { flex: 1 1 100%; }
  @media (max-width: 860px) {
    .save:not(.sail, .line) { bottom: calc(4.9rem + env(safe-area-inset-bottom)); width: calc(100vw - 1.2rem); padding: 0.4rem 0.7rem; }
    .save:not(.sail) .why { display: none; }   /* one line: it lies over the sheet; Settings says the rest */
    .save:not(.sail) .txt { flex-basis: 8rem; }
  }
</style>
