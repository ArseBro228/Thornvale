<script lang="ts">
  // v0.6.9: an item's icon: its line glyph on a small tile tinted by rarity (or a given colour).
  import SlotIcon from './SlotIcon.svelte';
  import NavIcon from './NavIcon.svelte';
  // v0.22.20: `locked` marks gear the hero cannot wear yet: the tile goes grey under a red lock.
  let { kind, rarity = 'common', tint, size = 30, title, locked = false }: { kind: string; rarity?: string; tint?: string; size?: number; title?: string; locked?: boolean } = $props();
</script>

<span class="tile {rarity}" class:locked style="--sz:{size}px;{tint ? `--t:${tint}` : ''}" {title} aria-hidden={title ? undefined : 'true'}>
  <span class="gl"><SlotIcon {kind} size={Math.round(size * 0.72)} /></span>
  {#if locked}<span class="lk"><NavIcon name="lock" size={Math.max(10, Math.round(size * 0.36))} /></span>{/if}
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
  .gl { display: grid; place-items: center; }
  .tile.locked { position: relative; border-style: dashed; border-color: color-mix(in srgb, var(--bad) 70%, transparent); background: repeating-linear-gradient(135deg, #1a1512 0 5px, #231a16 5px 10px); }
  .tile.locked .gl { opacity: 0.4; filter: grayscale(1); }
  .lk { position: absolute; right: -5px; bottom: -5px; display: grid; place-items: center; width: calc(var(--sz) * 0.52); height: calc(var(--sz) * 0.52); min-width: 16px; min-height: 16px;
    border-radius: 50%; background: var(--bad); color: #1a0d09; box-shadow: 0 0 0 2px var(--panel); }
  .tile.trash { --rc: var(--trash); }
  .tile.common { --rc: var(--common); }
  .tile.uncommon { --rc: var(--uncommon); }
  .tile.rare { --rc: var(--rare); }
  .tile.epic { --rc: var(--epic); }
  .tile.legendary { --rc: var(--legendary); }
  .tile.mythical { --rc: var(--mythical); }
</style>
