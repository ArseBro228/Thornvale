<script lang="ts">
  // v0.42.0: one line about something that goes on or waits, with what you can do about it at its end: the next step, what lies
  // on the ground, a job that is done. The edge says of what kind it is: accent = do this next, good = done, bad = something is
  // wrong, line = only to know. On a wide screen the words are cut with "…" (the pointer shows them all); on a phone they take
  // up to two lines. A button in `act` needs no class: it fits the line. Gold (`primary`) only if it is the one action of the screen.
  import type { Snippet } from 'svelte';
  import NavIcon from './NavIcon.svelte';
  let { tone = 'line', title = '', sub = '', role, whole = false, children, act, onclose }: {
    tone?: 'accent' | 'good' | 'bad' | 'line'; /** in bold */ title?: string; /** quiet, behind it */ sub?: string;
    /** 'status' when the line can come while you look (it is read out) */ role?: 'status' | 'alert';
    /** nothing is cut: where the line is too short the buttons go below the words (an empty screen) */ whole?: boolean;
    /** instead of `title` and `sub`: words with a value in bold, a link */ children?: Snippet; /** the buttons */ act?: Snippet; /** puts the line away */ onclose?: () => void } = $props();
  let all = $state<string>();
  const cut = (e: PointerEvent) => { const p = e.currentTarget as HTMLElement; all = p.scrollWidth > p.clientWidth || p.scrollHeight > p.clientHeight + 2 ? p.innerText : undefined; };
</script>

<div class="ol {tone}" class:whole {role}>
  <p title={all} onpointerenter={cut}>{#if title}<strong>{title}</strong>{/if}{#if sub}{' '}<span class="sub">{sub}</span>{/if}{@render children?.()}</p>
  {#if act}<div class="act">{@render act()}</div>{/if}
  {#if onclose}<button class="x" onclick={onclose} aria-label="Close"><NavIcon name="x" size={16} /></button>{/if}
</div>

<style>
  .ol { display: flex; align-items: center; gap: var(--s-2) var(--s-3); min-height: var(--h-3); padding: 3px 0.3rem 3px 0.65rem; border: 1px solid var(--line); border-left: 3px solid var(--edge); border-radius: var(--r-2); background: var(--panel-2); }
  .accent { --edge: var(--accent); }
  .good { --edge: var(--good); color: inherit; }
  .bad { --edge: var(--bad); color: inherit; }
  .line { --edge: var(--line); }
  p { flex: 1; min-width: 0; margin: 0; font-size: var(--fs-3); overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .sub { color: var(--muted); }
  .act { flex: none; display: flex; align-items: center; gap: var(--s-1); }
  .act :global(button:not(.link)) { min-height: 32px; padding: 0.15rem 0.75rem; font-size: var(--fs-2); }
  .x { flex: none; display: grid; place-items: center; width: 32px; min-height: 32px; padding: 0; border: 0; background: none; color: var(--muted); }
  .x:hover { color: var(--text); }
  @media (max-width: 860px) {
    p { display: -webkit-box; -webkit-box-orient: vertical; -webkit-line-clamp: 2; line-clamp: 2; white-space: normal; }
  }
  .whole { flex-wrap: wrap; padding-block: var(--s-1); }
  .whole p { flex: 1 1 14rem; display: block; white-space: normal; }
  .whole .act { margin-left: auto; }
  @media (pointer: coarse) { .act :global(button:not(.link)) { min-height: var(--h-3); } .x { width: var(--h-3); min-height: var(--h-3); } }
</style>
