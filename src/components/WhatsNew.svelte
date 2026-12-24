<script lang="ts">
  import Window from './Window.svelte';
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

<Window title={__t("What's new")} onclose={close} width={560} z={24}>
      {#each notes as n (n.version)}
        <section>
          <h3 class="vh">v{n.version}: {n.title}</h3>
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
  {#snippet foot()}<button class="primary" onclick={close}>{all ? __t('Close') : __t('Onward')}</button>{/snippet}
</Window>

<style>
  .vh { margin: 0; font-size: 1.05rem; color: var(--text); letter-spacing: 0.02em; text-transform: none; }
  section + section { border-top: 1px solid var(--line); padding-top: 0.75rem; }
  ul { padding-left: 1.2rem; margin: 0.3rem 0 0; }
</style>
