<script lang="ts">
  // v0.6.9: an item's icon: its line glyph on a small tile tinted by rarity (or a given colour).
  import SlotIcon from './SlotIcon.svelte';
  let { kind, rarity = 'common', tint, size = 30, title }: { kind: string; rarity?: string; tint?: string; size?: number; title?: string } = $props();
</script>

<span class="tile {rarity}" style="--sz:{size}px;{tint ? `--t:${tint}` : ''}" {title} aria-hidden={title ? undefined : 'true'}>
  <SlotIcon {kind} size={Math.round(size * 0.72)} />
</span>

<style>
  .tile {
    --t: var(--rc, #cfc6b0);
    width: var(--sz); height: var(--sz); flex: none; display: inline-grid; place-items: center; border-radius: 7px;
    color: var(--t);
    background: radial-gradient(circle at 35% 30%, color-mix(in srgb, var(--t) 22%, transparent), color-mix(in srgb, var(--t) 6%, #15120e) 70%);
    border: 1px solid color-mix(in srgb, var(--t) 45%, transparent);
    box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.05);
    text-shadow: none;
  }
  .tile.trash { --rc: var(--trash); }
  .tile.common { --rc: var(--common); }
  .tile.uncommon { --rc: var(--uncommon); }
  .tile.rare { --rc: var(--rare); }
  .tile.epic { --rc: var(--epic); }
  .tile.legendary { --rc: var(--legendary); }
  .tile.mythical { --rc: var(--mythical); }
</style>
