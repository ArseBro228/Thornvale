<script lang="ts">
  // v0.38.0: the shapes a piece can be made in: a picture, a name, what each gives and what it takes.
  import { pictureOf } from '../lib/forgeart';
  import { __t } from '../lib/i18n/index.svelte';
  import { plainName, shapedId, shapeLines, shapeName, type Shape } from '../lib/shapes';
  import type { ItemTemplate } from '../lib/types';
  import ForgeArt from './ForgeArt.svelte';
  let { t, list, value, onpick, body, trim = null, wood, skill = Infinity, prof = '' }: {
    /** The pattern. */ t: ItemTemplate; list: Shape[]; value: string; onpick: (id: string) => void; body: string; trim?: string | null; wood: string; /** The hero's skill, to say which ones are still closed. */ skill?: number; prof?: string;
  } = $props();
</script>

<div class="shapes" role="group" aria-label="Shape">
  <button class:on={!value} aria-pressed={!value} onclick={() => onpick('')}>
    <ForgeArt picture={pictureOf(t)} {body} temper={trim} {wood} size={46} anvil={false} />
    <span class="n">{plainName(t)}</span><span class="s muted">The plain shape: nothing more, nothing less.</span>
  </button>
  {#each list as s (s.id)}{@const x = shapeLines(s, t)}
    <button class:on={value === s.id} class:dim={skill < s.need} aria-pressed={value === s.id} onclick={() => onpick(s.id)}>
      <ForgeArt picture={pictureOf({ ...t, id: shapedId(t.id, s) })} {body} temper={trim} {wood} size={46} anvil={false} />
      <span class="n">{shapeName(s)}</span>
        {#each x.plus as p (p)}<span class="s good">{p}</span>{/each}{#each x.minus as m (m)}<span class="s bad">{m}</span>{/each}
        {#if skill < s.need}<span class="s muted">{__t('opens at {0} {1}', [prof, s.need])}</span>{/if}
    </button>
  {/each}
</div>

<style>
  .shapes { display: grid; grid-template-columns: repeat(auto-fill, minmax(10.4rem, 1fr)); gap: 0.35rem; }
  button {
    display: grid; grid-template-columns: auto minmax(0, 1fr); align-content: start; align-items: center; gap: 0 0.4rem; padding: 0.35rem 0.5rem 0.45rem 0.35rem; text-align: left; line-height: 1.25; white-space: normal;
    background: var(--panel-2); border: 1px solid var(--line); border-radius: 8px;
  }
  button.on { border-color: var(--accent); background: color-mix(in srgb, var(--accent) 16%, var(--panel-2)); box-shadow: 0 0 0 1px var(--accent); }
  button.dim:not(.on) :global(svg), button.dim:not(.on) .n { opacity: 0.55; }
  .n { font-weight: 600; font-size: 0.92em; overflow-wrap: anywhere; }
  .s { grid-column: 1 / -1; padding-left: 0.15rem; font-size: 0.8em; overflow-wrap: anywhere; }
  /* v0.39.3: phones: one under the other, a bigger drawing, the plus and the minus beside it. */
  @media (max-width: 860px) {
    .shapes { grid-template-columns: minmax(0, 1fr); gap: 0.45rem; }
    button { grid-template-columns: 58px minmax(0, 1fr); gap: 0 0.7rem; align-content: center; padding: 0.4rem 0.6rem; }
    button :global(svg) { grid-area: 1 / 1 / 9 / 2; width: 58px; height: 58px; }
    .n { grid-column: 2; font-size: 1rem; }
    .s { grid-column: 2; padding: 0; font-size: 0.87rem; }
  }
  .good { color: var(--good); } .bad { color: var(--bad); }
</style>
