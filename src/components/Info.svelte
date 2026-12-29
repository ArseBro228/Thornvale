<script lang="ts">
  // v0.34.0: a small ⓘ that keeps an explanation out of the way until it is wanted. Put it at the end of a heading or
  // a line: <h3>Treasury<Info>Pays for settlements…</Info></h3>. The text opens in a card over the page (the
  // browser's own popover, so it is above every window and a tap outside or Escape closes only the card).
  import { tick, type Snippet } from 'svelte';
  let { children, label = 'What is this?' }: { children: Snippet; label?: string } = $props();
  const uid = $props.id();
  let btn = $state<HTMLButtonElement>();
  let card = $state<HTMLDivElement>();
  let open = $state(false);
  let pos = $state('');

  function place() {
    if (!btn || !card) return;
    const b = btn.getBoundingClientRect(), w = card.offsetWidth, h = card.offsetHeight, vw = innerWidth, vh = innerHeight;
    const left = Math.max(8, Math.min(b.left + b.width / 2 - w / 2, vw - w - 8));
    const below = b.bottom + 8 + h <= vh - 8 || b.top < vh / 2;
    const top = below ? Math.min(b.bottom + 8, Math.max(8, vh - h - 8)) : Math.max(8, b.top - h - 8);
    pos = `left:${left}px;top:${top}px`;
  }
  function onToggle(e: Event) {
    open = (e as ToggleEvent).newState === 'open';
    // v0.43.5: placed once its words are in it: measured before that it had no width, and a long card ran off the right of a phone.
    if (open) void tick().then(place);
  }
  /** Closed by its own event where the browser knows popovers, by hand where it does not. */
  function shut() { if (card?.hidePopover) card.hidePopover(); else open = false; }
  function click(e: MouseEvent) {
    e.stopPropagation();
    e.preventDefault();
    if (card?.togglePopover) card.togglePopover();
    else { open = !open; if (open) void tick().then(place); }   // v0.41.0: a browser without popovers (iOS 16) shows the card in the page
  }
  $effect(() => {
    if (!open) return;
    // Escape closes this card only, not the window under it.
    const key = (e: KeyboardEvent) => {
      if (e.key !== 'Escape') return;
      e.stopImmediatePropagation();
      e.preventDefault();
      shut();
      btn?.focus();
    };
    // The page moves under the card: close it instead of leaving it behind.
    const away = (e: Event) => { if (!card?.contains(e.target as Node)) shut(); };
    window.addEventListener('keydown', key, true);
    window.addEventListener('scroll', away, true);
    window.addEventListener('resize', away);
    if (!card?.togglePopover) window.addEventListener('click', away);
    return () => {
      window.removeEventListener('keydown', key, true);
      window.removeEventListener('scroll', away, true);
      window.removeEventListener('resize', away);
      window.removeEventListener('click', away);
    };
  });
</script>

<!-- v0.40.3: the word joiner (&#8288;) keeps the sign on the line of the word before it. -->
<span class="info-w">&#8288;<button bind:this={btn} type="button" class="info-b" class:open aria-label={label} title={label} aria-expanded={open} aria-controls={uid} onclick={click}>i</button></span>
<!-- svelte-ignore a11y_click_events_have_key_events, a11y_no_static_element_interactions -->
<div bind:this={card} id={uid} popover="auto" class="info-c" class:open style={pos} ontoggle={onToggle} onclick={(e) => e.stopPropagation()}>{#if open}{@render children()}{/if}</div>

<style>
  .info-w { flex: none; white-space: nowrap; }
  .info-b { position: relative; display: inline-grid; place-items: center; flex: none; width: 1.25rem; height: 1.25rem; min-height: 0; margin: 0 0 0 0.4rem; padding: 0; vertical-align: middle;
    border-radius: 50%; border: 1px solid color-mix(in srgb, var(--muted) 60%, transparent); background: none; color: var(--muted);
    font: italic 700 0.8rem/1 Georgia, serif; letter-spacing: 0; text-transform: none; }
  /* The dot is small, the finger is not: the tap area is larger than what is drawn. */
  .info-b::after { content: ''; position: absolute; inset: -0.7rem; border-radius: 50%; }
  .info-b:hover, .info-b.open { border-color: var(--accent); color: var(--accent); }
  .info-c { position: fixed; z-index: 400; inset: auto; margin: 0; width: max-content; max-width: min(24rem, calc(100vw - 16px)); max-height: min(24rem, 70vh); overflow-y: auto;
    padding: 0.7rem 0.85rem; border: 1px solid color-mix(in srgb, var(--accent) 45%, var(--line)); border-radius: 10px; background: var(--panel-2); color: var(--text);
    box-shadow: 0 10px 30px rgba(0, 0, 0, 0.6); font: 400 0.9rem/1.45 var(--font-body); letter-spacing: 0; text-transform: none; text-align: left; white-space: normal; cursor: auto; }
  .info-c:not(.open) { display: none; }
  .info-c :global(p) { margin: 0 0 0.5rem; }
  .info-c :global(p:last-child) { margin: 0; }
</style>
