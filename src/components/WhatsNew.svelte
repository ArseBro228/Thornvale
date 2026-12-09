<script lang="ts">
  import { __t } from '../lib/i18n/index.svelte';
  import { PATCH_NOTES } from '../lib/patchnotes';

  let { onclose, all = false }: { onclose: () => void; all?: boolean } = $props();
  const seen = localStorage.getItem('tv-seen-version');
  const notes = $derived(all || !seen ? PATCH_NOTES : PATCH_NOTES.filter((n) => newer(n.version, seen)));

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
  <div class="panel stack modal" role="dialog" aria-label="What's new" tabindex="-1" onclick={(e) => e.stopPropagation()} onkeydown={(e) => e.key === 'Escape' && close()}>
    <h1>What's new</h1>
    {#each notes as n (n.version)}
      <section>
        <h2>v{n.version}: {n.title}</h2>
        <p class="muted small">{n.date}</p>
        <ul>
          {#each n.changes as ch, i (i)}<li>{__t(ch)}</li>{/each}
        </ul>
      </section>
    {/each}
    <button class="primary" onclick={close}>Onward</button>
  </div>
</div>

<style>
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.65); display: grid; place-items: center; z-index: 20; padding: 1rem; }
  .modal { max-width: 520px; width: 100%; max-height: 85vh; overflow: auto; }
  ul { padding-left: 1.2rem; margin: 0.3rem 0 0; }
</style>
