<script module lang="ts">
  /** A choice was made here: on the start page the picker is drawn anew with the new words, and the focus stays on it. */
  let chosen = false;
</script>

<script lang="ts">
  // v0.21.5: the language can be chosen before logging in or creating an account (same list as Settings).
  import { LANGS, i18n, setLang } from '../lib/i18n/index.svelte';

  let coming = $state(false);   // the words are on their way; what comes with them is drawn anew
  const shown = $derived(LANGS.filter((l) => l.published || l.code === i18n.lang));
</script>

{#if shown.length > 1}
  <label class="lang small" data-noi18n>
    <span aria-hidden="true">🌐</span>
    <span class="sr">Language</span>
    <select value={i18n.lang} onchange={(e) => { const v = (e.currentTarget as HTMLSelectElement).value; if (v !== i18n.lang) { chosen = coming = true; setLang(v); } }} {@attach (el: HTMLSelectElement) => { if (chosen) { chosen = false; el.focus(); } }}>
      {#each shown as l (l.code)}<option value={l.code}>{l.native}</option>{/each}
    </select>
    {#if coming}<span class="muted" role="status">…</span>{/if}
  </label>
{/if}

<style>
  .lang { display: inline-flex; align-items: center; gap: 0.35rem; }
  .lang select { padding: 0.2rem 0.4rem; }
  .sr { position: absolute; width: 1px; height: 1px; overflow: hidden; clip: rect(0 0 0 0); }
</style>
