<script lang="ts">
  // Under the class card in its sheet on a phone: what each button of the card does. On a PC the button says it itself when the mouse rests on it.
  import { mixOf } from '../lib/boiler';
  import { __t } from '../lib/i18n/index.svelte';
  import type { Skill } from '../lib/types';
  let { kit, known = [] }: { /** the skills in no slot */ kit: Skill[]; /** a mixture nobody has found yet keeps its secret */ known?: string[] } = $props();
  const list = $derived(kit.filter((s) => { const m = mixOf(s); return !m || known.includes(m); }));
</script>

{#if list.length}
  <section class="kw">
    <h3>What each button does</h3>
    <dl>{#each list as s (s.id)}<dt>{__t(s.name)}</dt><dd class="muted">{__t(s.description)}</dd>{/each}</dl>
  </section>
{/if}

<style>
  .kw { margin-top: var(--s-4); }
  h3 { margin: 0 0 var(--s-1); font-size: 1rem; }
  dl { margin: 0; display: grid; gap: 0.1rem; font-size: 0.92rem; }
  dt { font-weight: 600; margin-top: var(--s-2); }
  dd { margin: 0; }
</style>
