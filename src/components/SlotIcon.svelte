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
  {:else if kind === 'crossbow'}
    <path d="M6 26L22 10M9 29l-6-6" /><path d="M9 6c8-2 15 5 17 17" /><path d="M9 6l11 6M26 23l-6-11" /><path d="M22 10l5-5M27 5h-4M27 5v4" />
  {:else if kind === 'gun'}
    <path d="M4 10h22v5H16l-3 4h-3l-3 8H3l2-9z" /><path d="M26 10l3-1v7l-3-1M13 19q3 3 5-1" /><path d="M12 10l1-4 3 2-1 2" />
  {:else if kind === 'vowblade'}
    <path d="M16 2l3 4v15h-6V6z" /><path d="M16 8v10M7 19l2 2h14l2-2M16 21v6" /><circle cx="16" cy="28.500" r="1.800" />
  {:else if kind === 'twinblade'}
    <path d="M16 1.500l2.800 4.500v6h-5.600V6z" /><path d="M16 30.500l2.800-4.500v-6h-5.600v6z" fill="currentColor" fill-opacity="0.35" /><path d="M11 12h10M11 20h10M14 12v8M18 12v8M14 16h4" />
  {:else if kind === 'clockhand'}
    <path d="M6.500 29.500L21 9" /><path d="M27.500 2l-2.500 10-6.500-4.500z" fill="currentColor" fill-opacity="0.35" /><circle cx="9.500" cy="25.500" r="3.200" /><path d="M13.500 13.500l5 3.500" />
  {:else if kind === 'gravespade'}
    <path d="M12.500 2h7M16 2v14" /><path d="M10 16h12v5.500q0 4.500-6 8.500-6-4-6-8.500z" fill="currentColor" fill-opacity="0.35" /><path d="M16 19v6" />
  {:else if kind === 'trident'}
    <path d="M5 30L19.500 13" /><path d="M12.500 13.500q-1.500-5 1.500-9.500M26.500 25q-6 1.500-11-2.500t-3-9M27.500 18q-4.500 2-8-1" opacity="0" /><path d="M13 12q2.500-3.500 3-8.500l-3 2.500M20.500 19q4-1.500 8.500-1.500l-3 2.500M19.500 13L28.500 3.500l-4.500.500M28.500 3.500l-.500 4.500" /><path d="M13 12q1.500 6 7.500 7" fill="none" />
  {:else if kind === 'quillpen'}
    <path d="M29 2.500C17 4 10.500 10 9 20.500 19 19.500 26.500 13.500 29 2.500z" fill="currentColor" fill-opacity="0.35" /><path d="M29 2.500C20 9 13 17 4 29.500" /><path d="M4 29.500l1-4.500 2.500 1.500z" /><path d="M15 13l-.500-3.500M19 9.500l-.500-3M14 16.500l5 .500M18 12.500l5 0" />
  {:else if kind === 'deck'}
    <path d="M13.500 6.500l-8.500 3 5.500 17 3-1" /><path d="M20.500 6.500l7 4-7.500 15-1-.500" /><rect x="11" y="4" width="11" height="22" rx="1.800" fill="currentColor" fill-opacity="0.35" /><path d="M13 15q3.500-4.500 7 0-3.500 4.500-7 0z" /><circle cx="16.500" cy="15" r="1" />
  {:else if kind === 'bannerspear'}
    <path d="M6 30L24 6" /><path d="M28 1.500l-1.500 7-5-3.700z" /><path d="M20.500 10.500c3 2 5 1 8 3-1 3-2 5-5 8-2-3-5-2-7.500-5z" fill="currentColor" fill-opacity="0.35" />
  {:else if kind === 'arrows'}
    <path d="M7 27L24 6M11 28L27 10M5 22L20 4" /><path d="M24 6l-4 0M24 6l0 4M27 10l-4 0M27 10l0 4M20 4l-4 0M20 4l0 4" />
  {:else if kind === 'holder_arrow' || kind === 'holder'}
    <path d="M9 13l10-4 6 16-8 3z" /><path d="M11 12L8 4M15 10.500L13 3M19 9l1-6" />
  {:else if kind === 'holder_bolt'}
    <path d="M8 13h16v14H8z" /><path d="M8 17l8 4 8-4M11 13V6M16 13V4M21 13V6" />
  {:else if kind === 'holder_shot'}
    <path d="M12 9h8l-2 4c5 2 7 7 7 10 0 4-4 5-9 5s-9-1-9-5c0-3 2-8 7-10z" /><path d="M11 13h10" /><circle cx="13" cy="21" r="1.600" /><circle cx="18" cy="23" r="1.600" />
  {:else if kind === 'heart'}
    <path d="M16 6l7 7-7 15-7-15z" fill="currentColor" fill-opacity="0.35" /><path d="M9 13h14M16 6l-2.500 7L16 28l2.500-15z" /><path d="M16 1v2M6 5l1.500 1.500M26 5l-1.500 1.500M3 13h2M27 13h2" />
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
  {:else if kind === 'axe'}
    <path d="M9 28L22 9" /><path d="M18 6c4-3 9-2 11 1-1 5-5 8-9 8z" />
  {:else if kind === 'sickle'}
    <path d="M7 28l5-5" /><path d="M12 23c-3-9 3-17 13-18-6 3-9 9-7 15z" />
  {:else if kind === 'ore'}
    <path d="M5 23l4-11 8-4 9 6 2 9-7 5H11z" /><path d="M11 15l3 2M19 13l2 4M15 22l3-1" />
  {:else if kind === 'ingot'}
    <path d="M4 22l5-8h14l5 8z" /><path d="M9 14l2-4h10l2 4M4 22v3h24v-3" />
  {:else if kind === 'gem'}
    <path d="M9 6h14l5 7-12 15L4 13z" /><path d="M4 13h24M12 6l-2 7 6 15 6-15-2-7" />
  {:else if kind === 'wood'}
    <ellipse cx="8" cy="16" rx="4" ry="7" /><path d="M8 9h17c2 0 3 3 3 7s-1 7-3 7H8" /><ellipse cx="8" cy="16" rx="1.5" ry="3" />
  {:else if kind === 'plank'}
    <path d="M3 10l20-4 6 4-20 4zM3 10v5l6 4v-5M9 19l20-4v-5" /><path d="M7 16l3 2M13 13l6-1" />
  {:else if kind === 'herb'}
    <path d="M16 29V12" /><path d="M16 18c-6 0-9-4-9-9 5 0 9 3 9 9zM16 14c0-6 4-10 9-10 0 5-3 10-9 10zM16 23c4 0 7-2 8-6-4 0-7 2-8 6z" />
  {:else if kind === 'hide'}
    <path d="M9 5l3 4h8l3-4 3 6-3 4 2 9-5 3-4-2-4 2-5-3 2-9-3-4z" />
  {:else if kind === 'rag'}
    <path d="M7 6l6 2 5-3 7 3-1 6 2 5-4 1-1 6-4-4-3 5-3-5-5 2 1-7-3-4 3-3z" /><path d="M12 13l4 3M19 12l-2 6" />
  {:else if kind === 'cloth'}
    <ellipse cx="8" cy="9" rx="3" ry="4" /><path d="M8 5h16c2 0 3 2 3 4s-1 4-3 4H8M11 13v14l3-2 3 2 3-2 3 2 1-1V13" /><path d="M15 17v4M20 17v4" />
  {:else if kind === 'essence'}
    <path d="M16 3c3 6 9 9 9 16a9 9 0 01-18 0c0-7 6-10 9-16z" /><path d="M16 13l2 4 4 1-4 2-2 4-2-4-4-2 4-1z" />
  {:else if kind === 'rune'}
    <path d="M10 4h12l5 6v12l-5 6H10l-5-6V10z" /><path d="M13 10l3 4 3-4M16 14v9M12 19h8" />
  {:else if kind === 'potion' || kind === 'mana'}
    <path d="M13 4h6M14 4v7l-6 9c-2 4 0 8 4 8h8c4 0 6-4 4-8l-6-9V4" /><path d="M10 19h12" />
  {:else if kind === 'bandage'}
    <rect x="4" y="11" width="24" height="10" rx="5" transform="rotate(-35 16 16)" /><path d="M13 13l6 6M16 12v2M12 16h2M20 16h-2M16 20v-2" />
  {:else if kind === 'scroll'}
    <path d="M8 6h16v18a3 3 0 01-3 3H8a3 3 0 01-3-3v-2h16" /><path d="M8 6a3 3 0 00-3 3v1h3M12 11h8M12 15h8" />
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
