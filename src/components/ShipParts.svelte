<script lang="ts">
  // v0.37.2: what a ship is made of: one part at a time, any material for it, each in the colour it gives the ship. Used for a new ship and for changing a part of an old one.
  import Tabs from './Tabs.svelte';
  import Swatches from './Swatches.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { partColor } from '../lib/shipart';
  import { ships } from '../lib/ships.svelte';
  import type { Part, Parts, ShipHull } from '../lib/ships';
  import { tierName } from '../lib/types';

  let { hull, parts, part, onpart, onpick, have }: {
    hull: ShipHull; parts: Parts; /** the open part */ part: Part; onpart: (p: Part) => void; onpick: (p: Part, res: string) => void; /** how much of a material the hero can bring */ have: (res: string) => number;
  } = $props();
  const need = $derived(hull[part]);
  let owned = $state(false);
  const all = $derived((ships.catalog?.natures ?? []).filter((n) => n.part === part));
  const enough = $derived(all.filter((n) => have(n.id) >= need));
  const list = $derived((owned && enough.length ? all.filter((n) => have(n.id) >= need || n.id === parts[part]) : all).map((n) => ({
    id: n.id, color: partColor(n.id), name: n.name, sub: `${tierName(n.tier)} · ${n.word}`, note: `${have(n.id).toLocaleString()} / ${need}`, ok: have(n.id) >= need, title: n.does || undefined,
  })));
  const LABEL = $derived<Record<Part, string>>({ plank: __t('Planks'), ingot: __t('Fittings'), leather: __t('Sails'), cutgem: __t('Figurehead'), herb: __t('Paint') });
  const HINT = $derived<Record<Part, string>>({
    plank: __t('The planks decide how much the hull can take and how rough a water may be. A better tier helps, and every wood has its own nature.'),
    ingot: __t('Nails, rudder and anchor. Every metal has its own nature; its tier does not matter.'),
    leather: __t('A better tier of leather sails a little faster, and every leather has its own nature.'),
    cutgem: __t('The gem in the eyes of the figurehead. It decides who looks ahead of you, and what they can do.'),
    herb: __t('The colour of the rail and the flag. Only for looks.'),
  });
  const now_ = $derived(all.find((n) => n.id === parts[part]));
</script>

<div class="stack parts">
  <Tabs label="Parts of the ship" value={part} onpick={(p) => onpart(p as Part)} tabs={(Object.keys(LABEL) as Part[]).map((id) => ({ id, label: LABEL[id] }))} />
  <p class="small"><strong>{need} × {now_?.name}</strong>{#if now_?.does}. {now_.word}: {now_.does}{/if} <span class="muted">{HINT[part]}</span></p>
  {#if enough.length && enough.length < all.length}<label class="small own"><input type="checkbox" bind:checked={owned} /> Only what I have enough of ({enough.length})</label>{/if}
  <Swatches label={LABEL[part]} {list} value={parts[part]} onpick={(id) => onpick(part, id)} gem={part === 'cutgem'} long={part !== 'cutgem'} />
</div>

<style>
  .parts { --gap: 0.45rem; }
  .parts p { margin: 0; }
  .own { display: flex; align-items: center; gap: 0.4rem; }
</style>
