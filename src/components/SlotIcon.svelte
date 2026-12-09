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
  {:else if kind === 'hand1' || kind === 'weapon'}
    <path d="M25 4l3 0 0 3-14 14-3-3z" /><path d="M9 17l6 6M7 21l4 4M8 24l-4 4" />
  {:else if kind === 'hand2' || kind === 'shield'}
    <path d="M16 4l10 3v8c0 7-5 11-10 13-5-2-10-6-10-13V7z" /><path d="M16 4v24M6 13h20" />
  {:else if kind === 'backpack'}
    <path d="M9 10c0-4 3-6 7-6s7 2 7 6v16H9z" /><path d="M9 16h14v5H9zM13 4v3M19 4v3" />
  {:else if kind === 'mount'}
    <path d="M7 27v-9c0-4 3-7 7-7h5l2-5 2 1 1 4 4 4-2 3-3-1-2 2v8M12 27v-6M20 27v-6" />
  {:else}
    <circle cx="16" cy="16" r="9" />
  {/if}
</svg>

<style>
  .ico { fill: none; stroke: currentColor; stroke-width: 1.7; stroke-linejoin: round; stroke-linecap: round; display: block; }
</style>
