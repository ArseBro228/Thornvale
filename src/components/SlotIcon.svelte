<script lang="ts">
  // v0.5.6: simple line icons for equipment places, drawn in the doll's ink colour.
  let { kind, size = 28 }: { kind: string; size?: number } = $props();
</script>

<svg viewBox="0 0 32 32" width={size} height={size} aria-hidden="true" class="ico">
  {#if kind === 'head'}
    <path d="M7 19c0-6 4-11 9-11s9 5 9 11v3H7z" /><path d="M7 19h18M16 8v4M12 22v3M20 22v3" />
  {:else if kind === 'shoulders'}
    <path d="M4 18c1-5 5-8 10-8h4c5 0 9 3 10 8l-4 2-2-4-4 1-4-1-2 4z" /><path d="M10 13l1 4M22 13l-1 4" />
  {:else if kind === 'chest'}
    <path d="M9 6l4 2h6l4-2 4 5-3 3v12H8V14l-3-3z" /><path d="M16 9v17M11 16h10" />
  {:else if kind === 'hands'}
    <path d="M10 27v-9l-3-5 2-1 3 4V7a1.5 1.5 0 013 0v7-9a1.5 1.5 0 013 0v9-8a1.5 1.5 0 013 0v9-6a1.5 1.5 0 013 0v11c0 3-2 5-5 5h-4" />
  {:else if kind === 'belt'}
    <path d="M3 13h26v6H3z" /><path d="M13 11h6v10h-6z" /><path d="M16 14v4" />
  {:else if kind === 'legs'}
    <path d="M9 5h14l-1 22h-4l-2-14-2 14h-4z" /><path d="M9 9h14" />
  {:else if kind === 'feet'}
    <path d="M10 4h7v14l8 4c2 1 2 5 0 5H8c-1 0-2-1-2-2z" /><path d="M10 10h7" />
  {:else if kind === 'ring1' || kind === 'ring2' || kind === 'ring'}
    <circle cx="16" cy="19" r="8" /><circle cx="16" cy="19" r="5" /><path d="M13 9l3-4 3 4-3 2z" />
  {:else if kind === 'necklace'}
    <path d="M6 5c0 9 4 14 10 15 6-1 10-6 10-15" /><path d="M16 20l-3 4 3 4 3-4z" />
  {:else if kind === 'artifact'}
    <path d="M16 3l8 9-8 17-8-17z" /><path d="M8 12h16M12 12l4 17 4-17M12 12l4-9 4 9" />
  {:else if kind === 'bow'}
    <path d="M9 4c10 3 14 9 14 12s-4 9-14 12" /><path d="M9 4v24" /><path d="M5 16h20l-3-2M25 16l-3 2" />
  {:else if kind === 'arrows'}
    <path d="M7 27L24 6M11 28L27 10M5 22L20 4" /><path d="M24 6l-4 0M24 6l0 4M27 10l-4 0M27 10l0 4M20 4l-4 0M20 4l0 4" />
  {:else if kind === 'wand'}
    <path d="M6 27L21 12" /><path d="M23 4l1.5 3.5L28 9l-3.5 1.5L23 14l-1.5-3.5L18 9l3.5-1.5z" />
  {:else if kind === 'staff'}
    <path d="M11 29L21 9" /><circle cx="22.5" cy="6.5" r="3.5" /><path d="M17 9c0-3 2-6 6-6M28 8c0 3-2 5-5 5" />
  {:else if kind === 'grimoire'}
    <path d="M6 6h8c2 0 2 1 2 2v19c0-1-1-2-2-2H6zM26 6h-8c-2 0-2 1-2 2v19c0-1 1-2 2-2h8z" /><path d="M9 11h4M19 11h4M9 15h4M19 15h4" />
  {:else if kind === 'mace'}
    <path d="M8 28l10-10" /><circle cx="21" cy="11" r="6" /><path d="M21 3v2M29 11h-2M21 19v-2M13 11h2" />
  {:else if kind === 'dagger'}
    <path d="M24 5l3 0 0 3-9 9-3-3z" /><path d="M12 15l5 5M12 20l-6 6" />
  {:else if kind === 'spear'}
    <path d="M5 27L22 10" /><path d="M22 10l2-7 5 0-1 5z" />
  {:else if kind === 'hand1' || kind === 'weapon'}
    <path d="M25 4l3 0 0 3-14 14-3-3z" /><path d="M9 17l6 6M7 21l4 4M8 24l-4 4" />
  {:else if kind === 'hand2' || kind === 'shield'}
    <path d="M16 4l10 3v8c0 7-5 11-10 13-5-2-10-6-10-13V7z" /><path d="M16 4v24M6 13h20" />
  {:else if kind === 'backpack'}
    <path d="M9 10c0-4 3-6 7-6s7 2 7 6v16H9z" /><path d="M9 16h14v5H9zM13 4v3M19 4v3" />
  {:else if kind === 'mount'}
    <path d="M7 27v-9c0-4 3-7 7-7h5l2-5 2 1 1 4 4 4-2 3-3-1-2 2v8M12 27v-6M20 27v-6" />
  {:else if kind === 'tool'}
    <path d="M9 28l11-15" /><path d="M6 10c5-5 13-6 20-2-4-1-8 0-10 2l4 4c2-2 3-5 4-8" />
  {:else if kind === 'tome'}
    <path d="M8 4h16v24H10a2 2 0 01-2-2z" /><path d="M8 24a2 2 0 012-2h14M13 9h7M13 13h7" />
  {:else}
    <circle cx="16" cy="16" r="9" />
  {/if}
</svg>

<style>
  .ico { fill: none; stroke: currentColor; stroke-width: 1.7; stroke-linejoin: round; stroke-linecap: round; display: block; }
</style>
