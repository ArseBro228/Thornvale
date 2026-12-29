<script lang="ts">
  /** v0.35.7: beside the crest of a class that is on no list: what it is, how far it is, and the button that takes it. */
  import { CLASS_INFO, ATTR } from '../lib/classinfo';
  import { CLASS_MECH } from '../lib/classmech';
  import ClassDamage from './ClassDamage.svelte';
  import { __t, plural } from '../lib/i18n/index.svelte';
  import { CLASSES, type ClassId } from '../lib/types';

  let { cls, door, points, busy = false, ongo, ontake }: {
    cls: string; /** the cheapest node beside it, price 0 when the hero owns one */ door: { id: string; name: string; price: number } | null;
    points: number; busy?: boolean; ongo: (id: string) => void; ontake: () => void;
  } = $props();
  const id = $derived(cls as ClassId), k = $derived(CLASSES[id]), mech = $derived(CLASS_MECH[id]);
</script>

<div class="seal small">
  <p>{__t(k.blurb)}</p>
  {#if mech}<p><b>{mech.icon} {__t(mech.name)}.</b> {__t(mech.short)}</p>{/if}
  <p class="muted">{__t('Strikes with {0}.', [ATTR[k.primary] ?? ''])} {__t(CLASS_INFO[id].gear)}.</p>
  <ClassDamage cls={id} />
  {#if !door}<p class="warn">Your path cannot reach it yet.</p>
  {:else if door.price > 0}
    <p>You have to stand next to it. The nearest node is <button class="link" onclick={() => ongo(door!.id)}>{__t(door.name)}</button>: <strong>{plural(door.price, 'point', 'points')}</strong> from your path{door.price > points ? __t(' (you have {0})', [points]) : ''}.</p>
  {:else}<p class="good">You stand next to it. Nobody is here to stop you.</p>{/if}
  <button class="primary wide" disabled={busy || !door || door.price > 0} onclick={ontake} title={busy ? 'You are busy' : ''}>Take this class</button>
</div>

<style>
  .seal { display: grid; gap: 0.45rem; }
  .seal p { margin: 0; }
  .warn { color: var(--bad-text); }
  .link { padding: 0; font: inherit; }
</style>
