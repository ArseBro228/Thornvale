<script lang="ts">
  import { __t } from '../lib/i18n/index.svelte';
  import { PATCH_NOTES } from '../lib/patchnotes';

  let { onclose, all = false }: { onclose: () => void; all?: boolean } = $props();
  const seen = localStorage.getItem('tv-seen-version');
  // v0.21.5: a first-time player sees a welcome and only the newest update, not the ~200 before it.
  const first = $derived(!all && !seen);
  let showAll = $state(false);
  const unseen = $derived(all || !seen ? PATCH_NOTES : PATCH_NOTES.filter((n) => newer(n.version, seen)));
  /** A long list starts with the newest few; the rest open on request. */
  const FEW = 3;
  const notes = $derived(first && !showAll ? PATCH_NOTES.slice(0, 1) : showAll || unseen.length <= FEW + 1 ? unseen : unseen.slice(0, FEW));
  const hiddenCount = $derived((first ? PATCH_NOTES.length : unseen.length) - notes.length);

  function newer(a: string, b: string) {
    const pa = a.split('.').map(Number);
    const pb = b.split('.').map(Number);
    for (let i = 0; i < 3; i++) if ((pa[i] ?? 0) !== (pb[i] ?? 0)) return (pa[i] ?? 0) > (pb[i] ?? 0);
    return false;
  }

  function close() {
    localStorage.setItem('tv-seen-version', PATCH_NOTES[0].version);
    onclose();
  }
</script>

<div class="backdrop" role="presentation" onclick={close}>
  <div class="panel modal" role="dialog" aria-label="What's new" tabindex="-1" onclick={(e) => e.stopPropagation()} onkeydown={(e) => e.key === 'Escape' && close()}>
    <div class="head spread">
      <h1>{first ? __t('Welcome to Thornvale') : __t("What's new")}</h1>
      <span class="row">
        <!-- v0.22.21: one button only (the ✕ beside it is gone): Skip all, or Close when there is a single note. -->
        <button class="primary small" onclick={close}>{first ? __t('Start playing') : notes.length > 1 ? __t('Skip all') : __t('Close')}</button>
      </span>
    </div>
    <div class="body stack">
      {#if first}
        <p class="small">The game is updated often, and every update comes with notes like the one below. You don't need any of them to start: the story on Hearthmoor Isle teaches you the game step by step. The newest notes open here after each update, and all of them are in Settings.</p>
      {/if}
      {#each notes as n (n.version)}
        <section>
          <h2>v{n.version}: {n.title}</h2>
          <p class="muted small">{n.date}</p>
          <ul>
            {#each n.changes as ch, i (i)}<li>{__t(ch)}</li>{/each}
          </ul>
        </section>
      {/each}
      {#if hiddenCount > 0}
        <button class="link small" onclick={() => (showAll = true)}>{__t('Show {0} older updates', [hiddenCount])}</button>
      {/if}
      <button class="primary" onclick={close}>{first ? __t('Start playing') : __t('Onward')}</button>
    </div>
  </div>
</div>

<style>
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.65); display: grid; place-items: center; z-index: 20; padding: 1rem; }
  .modal { max-width: 520px; width: 100%; max-height: 85vh; overflow: auto; padding-top: 0; }
  .head { position: sticky; top: 0; background: var(--panel); padding: 0.75rem 0 0.5rem; border-bottom: 1px solid var(--line); z-index: 1; gap: 0.5rem; }
  .head h1 { margin: 0; font-size: 1.4rem; }
  .head .row { display: flex; gap: 0.4rem; align-items: center; }
  .body { padding-top: 0.6rem; }
  ul { padding-left: 1.2rem; margin: 0.3rem 0 0; }
</style>
