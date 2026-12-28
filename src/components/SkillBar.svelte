<script lang="ts" module>
  import type { Skill } from '../lib/types';
  export interface Tile {
    skill: Skill;
    /** turns until it is ready */ wait: number; /** the same as a time, where no turns are counted */ clock?: string;
    /** why it cannot be used now, '' when it can */ why: string;
    /** v0.40.8: whom it goes to, when not to you */ to?: string;
    /** it would close a combo or meet the foe's move: its color and sign */ glow?: string; sign?: string;
  }
</script>

<script lang="ts">
  // v0.39.4: the skills of a fight as one row of pictures, a tap away. What each one does is under "Skills ▾".
  import { __t } from '../lib/i18n/index.svelte';
  import HScroll from './HScroll.svelte';
  import SkillIcon from './SkillIcon.svelte';
  import { screen } from '../lib/screen.svelte';
  import { prefs } from '../lib/prefs.svelte';
  /** v0.40.8: a word is never broken: what is too long for the tile is set smaller. 1 = as it is; about 9 letters fit. */
  const fit = (name: string) => Math.min(1, 8.7 / Math.max(1, ...name.split(/[\s-]+/).map((w) => w.length)));
  let { tiles, busy, keys = true, onuse }: { tiles: Tile[]; busy: boolean; /** 1 to 0 on the keyboard use them */ keys?: boolean; onuse: (s: Skill) => void } = $props();
</script>

{#snippet row()}
<div class="sbar" role="group" aria-label={__t('Your skills')}>
  {#each tiles as t, i (t.skill.id)}
    {@const name = __t(t.skill.name)}
    <button class="tile" data-k={t.skill.id} class:off={!!t.why} class:lit={!!t.glow && !t.why} style:--c={t.glow} aria-disabled={busy || !!t.why} onclick={() => { if (!busy && !t.why) onuse(t.skill); }}
      title="{name}{t.why ? ` (${t.why})` : ''}. {__t(t.skill.description)}" aria-label={(t.why ? `${name}, ${t.why}` : name) + (t.to ? ` → ${t.to}` : '')}>
      <span class="pic">
        <SkillIcon skill={t.skill} size={screen.phone ? 42 : 46} dim={!!t.why} />
        {#if t.wait > 0}<b class="wait" class:clock={!!t.clock}>{t.clock ?? t.wait}</b>{/if}
        {#if t.skill.mana}<i class="mana">{t.skill.mana}</i>{/if}
        {#if t.sign && !t.why}<i class="sign">{t.sign}</i>{/if}
        {#if keys && prefs.keys && i < 10}<i class="key">{(i + 1) % 10}</i>{/if}
      </span>
      <span class="name" class:one={!!t.to} style:--fit={t.to ? Math.min(1, 10 / name.length) : fit(name)}>{name}</span>
      {#if t.to}<span class="to">→ {t.to}</span>{/if}
    </button>
  {/each}
</div>
{/snippet}

<!-- Phones: one row that slides; the edge that hides more of them fades. -->
{#if screen.phone}<div class="slide"><HScroll>{@render row()}</HScroll></div>{:else}{@render row()}{/if}

<style>
  .sbar { display: flex; flex-wrap: wrap; gap: 0.35rem; }
  .tile { flex: 1 1 4.35rem; max-width: 5.4rem; min-width: 0; min-height: 0; display: grid; justify-items: center; align-content: start; gap: 0.2rem; padding: 0.35rem 0.2rem 0.3rem; border-radius: 10px; line-height: 1.12; }
  .tile[aria-disabled='true'] { opacity: 1; }   /* not `disabled`: the keyboard keeps its place when a skill needs its rest */
  .off .name { color: var(--muted); }
  .pic { position: relative; display: block; }
  .name { width: 100%; font-size: max(0.6rem, 0.78rem * var(--fit, 1)); text-align: center; overflow: hidden; display: -webkit-box; -webkit-box-orient: vertical; -webkit-line-clamp: 2; line-clamp: 2; hyphens: manual; }
  .one { white-space: nowrap; -webkit-line-clamp: 1; line-clamp: 1; }   /* whom it helps takes the second line */
  .to { max-width: 100%; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; font-size: 0.68rem; color: var(--good); }
  .lit { border-color: var(--c); box-shadow: 0 0 10px color-mix(in srgb, var(--c) 55%, transparent), inset 0 0 0 1px var(--c); }
  .wait { position: absolute; inset: 0; display: grid; place-items: center; font: 700 1.35rem/1 var(--font-title); color: #fff; text-shadow: 0 0 4px #000, 0 1px 3px #000; }
  .clock { font-size: 0.95rem; }
  .mana, .sign, .key { position: absolute; font-style: normal; line-height: 1; }
  .mana { right: -5px; bottom: -3px; min-width: 1.1rem; padding: 0.14rem 0.25rem; border-radius: 999px; font-size: 0.72rem; font-weight: 700; text-align: center; color: #d9ecff; background: #24527f; border: 1px solid #14304d; }
  .off .mana { background: #35414d; color: #a9b4be; }
  .sign { right: -8px; top: -7px; font-size: 1.05rem; }
  .key { left: -5px; top: -5px; padding: 0.14rem 0.28rem; border-radius: 5px; font-size: 0.7rem; color: var(--muted); background: var(--panel); border: 1px solid var(--line); }
  /* Phones: one row that slides, so the buttons below keep their place. A long name breaks at a syllable, over three lines at most. */
  @media (max-width: 860px) {
    .slide { margin: 0 -0.75rem; }
    .sbar { flex: none; flex-wrap: nowrap; padding: 0.35rem 0.75rem; }
    .tile { flex: 0 0 4.75rem; max-width: none; padding-inline: 0.12rem; }
    .key { display: none; }
    .name { font-size: calc(0.78rem / var(--fs-scale)); line-height: 1.13; hyphens: auto; overflow-wrap: anywhere; -webkit-line-clamp: 3; line-clamp: 3; }
    .one { -webkit-line-clamp: 1; line-clamp: 1; }
    .to { font-size: calc(0.72rem / var(--fs-scale)); letter-spacing: -0.02em; }
  }
  @media (max-width: 860px) and (max-height: 760px) { .sbar { padding-block: 0.4rem 0.1rem; } .tile { padding-block: 0.3rem 0.2rem; } }
</style>
