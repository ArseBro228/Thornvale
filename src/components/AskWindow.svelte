<script lang="ts">
  // v0.30.0: the game's own Yes/No, notice and number windows (see lib/ask.svelte.ts).
  import { holdFocus } from '../lib/modal';
  import { asks, type Ask } from '../lib/ask.svelte';

  const top = $derived(asks.list.at(-1) ?? null);
  let input = $state<HTMLInputElement | null>(null);
  let yes = $state<HTMLButtonElement | null>(null);
  let nay = $state<HTMLButtonElement | null>(null);

  $effect(() => {
    if (!top) return;
    // Focus the answer so Enter and Escape work at once. v0.40.3: where something is lost for good that answer is No.
    queueMicrotask(() => (top.kind === 'prompt' ? input?.select() : (top.danger ? nay : yes)?.focus()));
  });

  const no = (a: Ask) => a.done(a.kind === 'confirm' ? false : null);
  const ok = (a: Ask) => a.done(a.kind === 'confirm' ? true : a.kind === 'prompt' ? a.value : null);
  function key(e: KeyboardEvent, a: Ask) {
    // Stop here: windows under this one close on Escape from the page too.
    if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); no(a); }
    else if (e.key === 'Enter' && a.kind === 'prompt') { e.preventDefault(); e.stopPropagation(); ok(a); }
  }
</script>

{#if top}
  {@const a = top}
  <div class="ask-back" role="presentation" onclick={() => no(a)}>
    <div class="panel ask" role="dialog" aria-modal="true" aria-label="Question" tabindex="-1" {@attach holdFocus}
      onclick={(e) => e.stopPropagation()} onkeydown={(e) => key(e, a)}>
      <p class="txt">{a.text}</p>
      {#if a.kind === 'prompt'}
        <input bind:this={input} bind:value={a.value} inputmode={a.letters ? 'text' : 'numeric'} autocomplete="off" autocapitalize="off" spellcheck="false" />
      {/if}
      <div class="row">
        {#if a.kind === 'alert'}
          <button class="primary" bind:this={yes} onclick={() => ok(a)}>OK</button>
        {:else}
          <button bind:this={nay} onclick={() => no(a)}>{a.kind === 'confirm' ? 'No' : 'Cancel'}</button>
          <button class={a.danger ? 'danger' : 'primary'} bind:this={yes} onclick={() => ok(a)}>{#if a.yes}{a.yes}{:else}{a.kind === 'confirm' ? 'Yes' : 'OK'}{/if}</button>
        {/if}
      </div>
    </div>
  </div>
{/if}

<style>
  .ask-back { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.6); display: grid; place-items: center; z-index: 300; padding: 1rem; }
  .ask { width: min(26rem, 100%); max-height: 85dvh; overflow-y: auto; display: flex; flex-direction: column; gap: 0.8rem; }
  .txt { margin: 0; white-space: pre-line; overflow-wrap: anywhere; line-height: 1.45; }
  input { width: 100%; box-sizing: border-box; }
  .row { display: flex; justify-content: flex-end; gap: 0.5rem; flex-wrap: wrap; }
  .row button { min-width: 5.5rem; }
  .danger { border-color: var(--bad); color: var(--bad-text); }
</style>
