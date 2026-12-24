<script lang="ts">
  // v0.39.8: shows a screen whose code is fetched when it is first opened (see lib/lazy.ts, which makes these). Once the file is
  // here it draws in the same tick. A crash inside it stays inside (Safe), and a file that does not come says so: before,
  // Guide, Skill tree, What's new and Admin just did not open, for a tab older than the release before.
  import { holdFocus } from '../lib/modal';
  import { whyMissing, type Entry } from '../lib/lazy';
  import { report } from '../lib/report';
  import Safe from './Safe.svelte';

  let { entry, rest }: { entry: Entry; rest: Record<string, unknown> } = $props();
  // svelte-ignore state_referenced_locally
  let C = $state.raw(entry.now);
  let why = $state<'' | 'new' | 'offline' | 'other'>('');
  const onclose = $derived(typeof rest.onclose === 'function' ? (rest.onclose as () => void) : undefined);
  const win = $derived(entry.window || rest.modal === true);
  // v0.40.1: a window that opened by itself has nothing to call when its file does not come: Close puts the notice away.
  let away = $state(false);
  const shut = () => (onclose ? onclose() : why && (away = true));

  async function fetchIt() {
    why = '';
    try {
      C = await entry.get();
    } catch (e) {
      why = await whyMissing();
      if (why === 'other') report('file', e, entry.name);
    }
  }
  // svelte-ignore state_referenced_locally
  if (!C) void fetchIt();
</script>

{#snippet wait()}
  {#if !why}
    <p class="muted lazyw" role="status" aria-busy="true">Loading…</p>
  {:else}
    <div role="alert">
      {#if why === 'new'}
        <p>A new version of Thornvale is out, and this part belongs to the old one. Reload the game to open it. Nothing of your hero is lost.</p>
      {:else if why === 'offline'}
        <p>No connection: this part of the game could not be loaded.</p>
      {:else}
        <p>This part of the game could not be loaded.</p>
      {/if}
      <div class="row">
        {#if why !== 'new'}<button class="primary" onclick={() => void fetchIt()}>Try again</button>{/if}
        <button class:primary={why === 'new'} onclick={() => location.reload()}>Reload the game</button>
        {#if onclose || win}<button onclick={shut}>Close</button>{/if}
      </div>
    </div>
  {/if}
{/snippet}

{#if C}
  <Safe what={entry.name} window={win} {onclose}><C {...rest} /></Safe>
{:else if win}
  {#if !away && (why || !entry.quiet)}<div class="lazyb" class:soon={!why} role="presentation" onclick={shut}>
    <div class="panel lazyp" role="dialog" aria-label={why ? 'Not loaded' : 'Loading…'} tabindex="-1" {@attach holdFocus} onclick={(e) => e.stopPropagation()} onkeydown={(e) => e.key === 'Escape' && shut()}>{@render wait()}</div>
  </div>{/if}
{:else}
  <div class="lazyi">{@render wait()}</div>
{/if}

<style>
  /* A file that is here in a blink shows nothing in between. */
  .lazyw { margin: 0; }
  .lazyw, .lazyb.soon { opacity: 0; animation: lz 0s 0.3s forwards; }
  @keyframes lz { to { opacity: 1; } }
  .lazyb { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.55); display: grid; place-items: center; z-index: 60; padding: 1rem; }
  .lazyp { width: min(26rem, 100%); }
  .lazyi { padding: 0.8rem 0.2rem; }
  .row { margin-top: 0.7rem; }
</style>
