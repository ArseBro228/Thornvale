<script lang="ts">
  // The class card of a fight as one line above the skills (phones): the meter, how it stands, and the one or two things that can be done now, each on
  // its own side. A tap on the line unfolds the whole card. It is always as high as this, whatever stands on it: no button moves under the finger.
  import { __t } from '../lib/i18n/index.svelte';
  import type { FightAction } from '../lib/types';
  import type { Line, LineGo } from '../lib/classline';
  import { topWindow } from '../lib/modal';
  import { shortcut } from '../lib/shortcuts';
  /** How long the longer half of a label is when it stands on two lines, in letters. */
  const half = (t: string) => { const w = t.split(' '); return Math.min(t.length, ...w.slice(1).map((_, i) => Math.max(w.slice(0, i + 1).join(' ').length, w.slice(i + 1).join(' ').length))); };
  let { line, open = false, busy = false, live = true, onopen, onact }:
    { line: Line; /** the whole card is unfolded */ open?: boolean; busy?: boolean; /** is it your turn? */ live?: boolean; onopen: () => void; onact: (a: FightAction) => void } = $props();
  let box = $state<HTMLElement>();
  // The second of two quick taps never lands on the next thing that stands there now.
  let last = 0;
  function press(a: LineGo) {
    if (busy || !live || performance.now() - last < 450) return;
    last = performance.now();
    if (a === 'open') onopen(); else onact(a);
  }
  function onKey(e: KeyboardEvent) {
    const a = shortcut(e) && topWindow()?.contains(box ?? null) ? line.keys[e.key.toUpperCase()] : undefined;
    if (a && live && !busy) { e.preventDefault(); press(a); }
  }
</script>

<svelte:window onkeydown={onKey} />

<div class="cline" class:late={line.late} style:--c={line.color} role="group" aria-label={line.name} bind:this={box}>
  <button class="more" aria-haspopup="dialog" aria-expanded={open} aria-label="{line.name}{line.count ? ` ${line.count}` : ''}{line.note ? `, ${line.note}` : ''}. {__t('Open the whole card')}" onclick={onopen}>
    <span class="sg" aria-hidden="true">{line.sign}</span>
    <span class="tx"><span class="nm"><b>{line.name}</b>{#if line.count}{' '}<span class="ct">{line.count}</span>{/if}</span>{#if line.note}<span class="nt">{line.note}</span>{/if}</span>
    <span class="caret" aria-hidden="true">▾</span>
    <i class="fill" style:transform="scaleX({line.full})"></i>
  </button>
  {#if live}
    {#each line.acts as a (a.id)}<button class="act" class:hot={a.hot} style:order={2 - a.side} style:--w={Math.max(4, half(a.label), (a.sub ?? '').length * 0.8)} aria-disabled={busy} onclick={() => press(a.go)}><strong>{a.label}</strong>{#if a.sub}<span>{a.sub}</span>{/if}</button>{/each}
  {/if}
</div>

<style>
  .cline { display: flex; gap: 0.35rem; height: calc(2.75rem / var(--fs-scale)); font-size: calc(1rem / var(--fs-scale)); }
  button { min-height: 0; margin: 0; }
  .more { position: relative; flex: 1 1 0; min-width: 0; display: flex; align-items: center; gap: 0.4rem; padding: 0 0.4rem; overflow: hidden; text-align: left; font-weight: 400; border-color: color-mix(in srgb, var(--c) 45%, var(--line)); background: color-mix(in srgb, var(--c) 9%, var(--panel-2)); }
  .sg { flex: none; width: 1.35rem; font-size: 1.2em; line-height: 1; text-align: center; color: var(--c); }
  .tx { flex: 1; min-width: 0; display: grid; grid-template-columns: minmax(0, 1fr); line-height: 1.2; }
  .nm b, .nt { min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .nm { display: flex; gap: 0.3em; font-size: 0.86em; color: var(--c); }
  .ct { flex: none; font-variant-numeric: tabular-nums; color: var(--text); font-weight: 700; }
  .nt { font-size: 0.76em; color: var(--muted); }
  .late .nt { color: var(--bad-text); }
  .caret { flex: none; font-size: 0.8em; color: var(--muted); }
  .fill { position: absolute; inset: auto 0 0; height: 3px; background: var(--c); transform-origin: left; transition: transform 0.25s; }
  .act { flex: none; box-sizing: border-box; width: calc(var(--w) * 0.52em + 0.9rem / var(--fs-scale)); max-width: 7rem; display: grid; align-content: center; justify-items: center; padding: 0 0.3rem; line-height: 1.1; font-weight: 400; text-align: center; hyphens: manual; }
  .act strong { max-width: 100%; line-height: 1.06; font-size: 0.8em; font-weight: 600; display: -webkit-box; -webkit-box-orient: vertical; -webkit-line-clamp: 2; line-clamp: 2; overflow: hidden; }
  .act span { font-size: 0.74em; color: var(--muted); width: 0; min-width: 100%; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .hot { border-color: var(--c); color: var(--c); }
  /* On the narrowest phones the word matters more than the arrow. */
  @media (max-width: 379px) { .caret { display: none; } }
  @media (prefers-reduced-motion: reduce) { .fill { transition: none; } }
</style>
