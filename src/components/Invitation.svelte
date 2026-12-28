<script lang="ts" module>
  // All invitations hang in one stack on the page, whoever shows them: one under the other, never on top of each other.
  let host: HTMLElement | null = null;
  function hang(node: HTMLElement) {
    // The stack stands there a moment before its first card: a place that comes together with its words is often not read out.
    const fresh = !host;
    if (!host) {
      host = document.createElement('div');
      host.className = 'invites';
      host.setAttribute('aria-live', 'assertive');
      document.body.append(host);
    }
    const t = setTimeout(() => host?.append(node), fresh ? 60 : 0);
    return () => {
      clearTimeout(t);
      node.remove();
      if (host && !host.childElementCount) { host.remove(); host = null; }
    };
  }
</script>

<script lang="ts">
  // v0.42.0: another hero asks you for something: to trade, to join a party, to fight. One card for all of them, at the upper
  // right under the hero bar (on a phone above the tab bar). It takes no focus and covers nothing in the middle. The line at its
  // foot is the time left: it runs for a minute, waits while the pointer or the keyboard is on the card, and then `ongone` is
  // called: take the card away and leave a line in the chat that says how to answer later (ownLine in lib/chat.svelte.ts).
  import type { Snippet } from 'svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import NavIcon, { type NavIconName } from './NavIcon.svelte';
  let { icon, art = null, secs = 60, yes = __t('Accept'), no = __t('No'), busy = false, onyes, onno, ongone, children }: {
    icon: NavIconName; /** a picture of who asks, instead of the icon */ art?: string | null; secs?: number; yes?: string; no?: string; busy?: boolean;
    onyes: () => void; onno: () => void; ongone: () => void; /** who asks for what: <strong>Brakk</strong> (level 12) wants to trade with you. */ children: Snippet } = $props();
  const id = $props.id();
</script>

<div hidden>
  <div class="panel inv" role="group" aria-labelledby={id} {@attach hang}>
    {#if art}<img src={art} alt="" />{:else}<span class="ic"><NavIcon name={icon} size={22} /></span>{/if}
    <p {id}>{@render children()}</p>
    <div class="do"><button class="primary" disabled={busy} onclick={onyes}>{yes}</button><button disabled={busy} onclick={onno}>{no}</button></div>
    <i style:animation-duration="{secs}s" onanimationend={ongone} aria-hidden="true"></i>
  </div>
</div>

<style>
  :global(.invites) { position: fixed; top: calc(var(--head, 4rem) + 0.6rem); right: max(var(--s-4), var(--notch-r)); z-index: var(--z-call); display: grid; gap: var(--s-2); width: min(21rem, calc(100vw - 2rem)); }
  .inv { position: relative; overflow: hidden; display: grid; grid-template-columns: auto minmax(0, 1fr); gap: var(--s-2) var(--s-3); align-items: center; padding: var(--s-3); border-color: color-mix(in srgb, var(--accent) 45%, var(--line)); box-shadow: 0 6px 24px rgb(0 0 0 / 0.5); }
  .ic, img { width: 44px; height: 44px; border-radius: var(--r-2); }
  .ic { display: grid; place-items: center; background: var(--panel-2); color: var(--accent); }
  img { object-fit: cover; object-position: top; }
  p { margin: 0; overflow-wrap: anywhere; }
  .do { grid-column: 1 / -1; display: flex; gap: var(--s-2); }
  .do button { flex: 1; min-height: var(--h-2); padding-block: 0.3rem; }
  i { position: absolute; left: 0; right: 0; bottom: 0; height: 3px; background: var(--accent); transform-origin: left; animation: inv-left linear forwards; }
  .inv:focus-within i { animation-play-state: paused; }
  @media (hover: hover) { .inv:hover i { animation-play-state: paused; } }
  @media (pointer: coarse) { .do button { min-height: var(--h-3); } }
  @media (max-width: 860px) { :global(.invites) { top: auto; bottom: calc(4.9rem + env(safe-area-inset-bottom)); } }   /* above the tab bar */
  @keyframes inv-left { to { transform: scaleX(0); } }
</style>
