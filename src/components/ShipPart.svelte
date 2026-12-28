<script lang="ts">
  // v0.37.2: what a ship is made of. v0.43.0: one part, any material for it, each in the colour it gives the ship; what you have stands first. The parts themselves are the lines of the desk (Shipyard, BenchDesk).
  import Swatches from './Swatches.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { partColor } from '../lib/shipart';
  import { ships } from '../lib/ships.svelte';
  import type { Part, Parts, ShipHull } from '../lib/ships';
  import { tierName } from '../lib/types';
  import { shownFirst } from '../lib/yard';

  let { hull, parts, part, onpick, have }: { hull: ShipHull; parts: Parts; part: Part; onpick: (res: string) => void; /** how much of a material the hero can bring */ have: (res: string) => number } = $props();
  const need = $derived(hull[part]);
  let every = $state(false);
  const all = $derived((ships.catalog?.natures ?? []).filter((n) => n.part === part));
  const mine = $derived(shownFirst(all, have, parts[part]));
  const list = $derived((every ? all : mine).map((n) => ({
    id: n.id, color: partColor(n.id), name: n.name, sub: `${tierName(n.tier)} · ${n.word}`, note: `${have(n.id).toLocaleString()} / ${need}`, ok: have(n.id) >= need, title: n.does || undefined,
  })));
  const HINT = $derived<Record<Part, string>>({
    plank: __t('The planks decide how much the hull can take and how rough a water may be. A better tier helps, and every wood has its own nature.'),
    ingot: __t('Nails, rudder and anchor. Every metal has its own nature; its tier does not matter.'),
    leather: __t('A better tier of leather sails a little faster, and every leather has its own nature.'),
    cutgem: __t('The gem in the eyes of the figurehead. It decides who looks ahead of you, and what they can do.'),
    herb: __t('The colour of the rail and the flag. Only for looks.'),
  });
  const now_ = $derived(all.find((n) => n.id === parts[part]));
</script>

<div class="part">
  <p class="small"><strong>{need} × {now_?.name}</strong>{#if now_?.does}. {now_.word}: {now_.does}{/if} <span class="muted">{HINT[part]}</span></p>
  <Swatches label="Material" {list} value={parts[part]} {onpick} gem={part === 'cutgem'} long={part !== 'cutgem'} />
  {#if !every && mine.length < all.length}<button class="link small" onclick={() => (every = true)}>Show all {all.length}</button>{/if}
</div>

<style>
  .part { display: grid; grid-template-columns: minmax(0, 1fr); gap: var(--s-2); justify-items: start; }
  .part > :global(.sw) { width: 100%; }
  .part p { margin: 0; }
  .part button { min-height: var(--h-2); }
</style>
