<script lang="ts">
  // A material as it looks, by its id and kind: the picture at the head of a row.
  import { resTint } from '../lib/hearts';
  import { RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  import ItemIcon from './ItemIcon.svelte';
  let { id, kind, size = 40 }: { id: string; kind: string; size?: number } = $props();
</script>

<ItemIcon kind={RESOURCE_GLYPH[kind] ?? 'ore'} tint={resTint({ id, kind }, RESOURCE_TINT)} {size} />
