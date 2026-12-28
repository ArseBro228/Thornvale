<script lang="ts">
  // 0333: the card of a piece from your bag over whatever is open (the end of a fight, the report of Auto-Battle): what it is, what it would
  // take the place of, and the button that puts it on. It is the card of the bag, hung on the page itself so that it lies above the window.
  import { asks } from '../lib/ask.svelte';
  import { game } from '../lib/game.svelte';
  import { bestPlace, outfit, wornOf } from '../lib/gearslots';
  import GearCard from './GearCard.svelte';
  let { id, at, onclose }: { /** of the piece in the bag */ id: number; /** where the button stands that opened it */ at: { right: number; top: number }; onclose: () => void } = $props();

  const me = $derived(game.me!);
  const e = $derived(me.inventory.find((x) => x.id === id));
  const worn = $derived(wornOf(me.inventory));
  const look = $derived.by(() => {
    const s = e && !e.equipped ? bestPlace(worn, e) : undefined;
    return e && s && !s.startsWith('tool_') && s !== 'mount' ? outfit(worn, { e, at: s }) : null;
  });
  $effect(() => { if (!e) onclose(); });   // sold or taken apart
  const hang = (node: HTMLElement) => {
    document.body.append(node);
    // Escape and Back close the card and leave open what lies under it; a question of the game above it comes before both.
    const key = (ev: KeyboardEvent) => {
      if (ev.key !== 'Escape' || asks.list.length) return;
      ev.preventDefault(); ev.stopPropagation(); onclose();
    };
    addEventListener('keydown', key, true);
    return () => { removeEventListener('keydown', key, true); node.remove(); };
  };
</script>

{#if e}
  <div class="over" {@attach hang}>
    <GearCard {e} {worn} fits={[]} {look} who={{ race: me.character.race, look: me.character.portrait }} {at} brief={() => ''} {onclose} onpick={onclose} />
  </div>
{/if}

<style>
  .over { position: relative; z-index: var(--z-over); }
</style>
