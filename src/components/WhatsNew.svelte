<script lang="ts">
  import { holdFocus } from '../lib/modal';
  import { store } from '../lib/store';
  import { __t } from '../lib/i18n/index.svelte';
  import { OLDER, PATCH_NOTES } from 'virtual:patchnotes';   // written in lib/patchnotes.ts
  import type { PatchNote } from '../lib/patchnotes';

  let { onclose, all = false }: { onclose: () => void; all?: boolean } = $props();
  const seen = store.get('tv-seen-version');
  let showAll = $state(false);
  const isNew = (version: string) => all || !seen || newer(version, seen);
  /** v0.40.1: the older notes are a file of their own, fetched by the button. */
  let older = $state.raw<PatchNote[]>([]);
  let failed = $state(false), busy = $state(false);
  const have = $derived([...PATCH_NOTES, ...older].filter((n) => isNew(n.version)));
  const away = OLDER.filter(isNew).length;
  const total = $derived(have.length + (older.length ? 0 : away));
  /** A long list starts with the newest few; the rest open on request. */
  const FEW = 3;
  const notes = $derived(showAll || total <= FEW + 1 ? have : have.slice(0, FEW));
  const hiddenCount = $derived(total - notes.length);

  async function showOlder() {
    failed = false;
    busy = true;
    try {
      if (away && !older.length) older = (await import('virtual:patchnotes-older')).OLDER_NOTES;
      showAll = true;
    } catch { failed = true; }
    busy = false;
  }

  function newer(a: string, b: string) {
    const pa = a.split('.').map(Number);
    const pb = b.split('.').map(Number);
    for (let i = 0; i < 3; i++) if ((pa[i] ?? 0) !== (pb[i] ?? 0)) return (pa[i] ?? 0) > (pb[i] ?? 0);
    return false;
  }

  function close() {
    store.set('tv-seen-version', PATCH_NOTES[0].version);
    onclose();
  }
</script>

<div class="backdrop" role="presentation" onclick={close}>
  <div class="panel modal" role="dialog" aria-label="What's new" tabindex="-1" {@attach holdFocus} onclick={(e) => e.stopPropagation()} onkeydown={(e) => e.key === 'Escape' && close()}>
    <div class="head spread">
      <h1>{__t("What's new")}</h1>
      <span class="row">
        <!-- v0.22.21: one button only (the ✕ beside it is gone): Skip all, or Close when there is a single note. -->
        <button class="primary small" onclick={close}>{notes.length > 1 ? __t('Skip all') : __t('Close')}</button>
      </span>
    </div>
    <div class="body stack">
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
        {#if failed}<p class="small" role="alert">{__t('This part of the game could not be loaded.')}</p>{/if}
        <button class="link small" disabled={busy} onclick={() => void showOlder()}>{__t('Show {0} older updates', [hiddenCount])}</button>
      {/if}
      <button class="primary" onclick={close}>{__t('Onward')}</button>
    </div>
  </div>
</div>

<style>
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.65); display: grid; place-items: center; z-index: 24; padding: 1rem; }
  .modal { max-width: 520px; width: 100%; max-height: 85vh; overflow: auto; padding-top: 0; }
  .head { position: sticky; top: 0; background: var(--panel); padding: 0.75rem 0 0.5rem; border-bottom: 1px solid var(--line); z-index: 1; gap: 0.5rem; }
  .head h1 { margin: 0; font-size: 1.4rem; }
  .head .row { display: flex; gap: 0.4rem; align-items: center; }
  .body { padding-top: 0.6rem; }
  ul { padding-left: 1.2rem; margin: 0.3rem 0 0; }
</style>
