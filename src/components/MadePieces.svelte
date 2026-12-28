<script lang="ts">
  // v0.40.7: what came off the bench: the pieces themselves, with their make and their lines. A tap opens the card of the bag (wear, compare, lock, dismantle).
  import { asks } from '../lib/ask.svelte';
  import { game } from '../lib/game.svelte';
  import { bestPlace, canWear, isBetter, outfit, wornOf } from '../lib/gearslots';
  import { __t } from '../lib/i18n/index.svelte';
  import { baseStatList, bonusList, grandLine } from '../lib/itemtext';
  import { QUALITY_LABEL, rarityName, type InventoryEntry } from '../lib/types';
  import GearCard from './GearCard.svelte';
  import GearTile from './GearTile.svelte';
  import TemperMark from './TemperMark.svelte';
  let { made, count }: { /** craft_last.made: ids, at most twenty */ made: number[]; /** how many pieces the work gave */ count: number } = $props();

  const me = $derived(game.me!);
  const list = $derived(made.map((id) => me.inventory.find((e) => e.id === id)).filter((e): e is InventoryEntry => !!e));
  const worn = $derived(wornOf(me.inventory));
  const nameOf = (e: InventoryEntry) => e.name ?? e.item.name;
  const rar = (e: InventoryEntry) => e.rarity ?? e.item.rarity;
  let openId = $state<number | null>(null);
  let at = $state({ right: 0, top: 0 });
  const open = $derived(openId === null ? undefined : list.find((e) => e.id === openId));
  const look = $derived.by(() => {
    const s = open && !open.equipped ? bestPlace(worn, open) : undefined;
    return open && s && !s.startsWith('tool_') && s !== 'mount' ? outfit(worn, { e: open, at: s }) : null;
  });
  function show(e: InventoryEntry, el: HTMLElement) {
    if (openId === e.id) { openId = null; return; }
    const r = el.getBoundingClientRect();
    at = { right: r.right, top: r.top }; openId = e.id;
  }
  /** The card lies above the window of the workbench, so it hangs on the page itself, as that window does. */
  const hang = (node: HTMLElement) => {
    document.body.append(node);
    // Escape and Back close the card first and leave the workbench open; a question of the game above it comes before both.
    const key = (ev: KeyboardEvent) => {
      if (ev.key !== 'Escape' || asks.list.length) return;
      ev.preventDefault(); ev.stopPropagation(); openId = null;
    };
    addEventListener('keydown', key, true);
    return () => { removeEventListener('keydown', key, true); node.remove(); };
  };
</script>

{#snippet tile(e: InventoryEntry)}
  <GearTile {e} label={nameOf(e)} active={openId === e.id} cant={!canWear(e) && e.item.slot !== 'tome'} better={!e.equipped && isBetter(worn, e)} small onpick={(el) => show(e, el)} />
{/snippet}

{#if list.length}
  <div class="made" class:many={list.length > 4}>
    {#each list as e (e.id)}
      {#if list.length > 4}<div class="cell">{@render tile(e)}<span class="small muted q">{#if e.quality && e.quality !== 'normal'}{QUALITY_LABEL[e.quality].toLowerCase()} make{/if}</span></div>
      {:else}
        <div class="row1">
          <span class="t">{@render tile(e)}</span>
          <button class="w bagrow" aria-haspopup="dialog" onclick={(ev) => show(e, ev.currentTarget)}>
            <strong class={rar(e)}>{nameOf(e)}</strong>
            <span class="small tags"><span class={rar(e)}>{rarityName(rar(e))}</span>{#if e.quality && e.quality !== 'normal'}<span class="q">{QUALITY_LABEL[e.quality].toLowerCase()} make</span>{/if}</span>
            <span class="small muted">{baseStatList(e).join(' · ')}</span>
            {#each bonusList(e) as b}<span class="small bonus" class:grand={grandLine(b)}>{b}</span>{/each}
            {#if e.temper || e.heart}<span class="small"><TemperMark {e} /></span>{/if}
          </button>
        </div>
      {/if}
    {/each}
  </div>
  {#if count > made.length}<p class="small muted rest">{__t('{0} more are in your bag.', [(count - made.length).toLocaleString()])}</p>{/if}
{/if}

{#if open}
  <div {@attach hang}>
    <GearCard e={open} {worn} fits={[]} {look} who={{ race: me.character.race, look: me.character.portrait }} {at} brief={() => ''} onclose={() => (openId = null)} onpick={() => (openId = null)} />
  </div>
{/if}

<style>
  .made { display: grid; gap: 0.5rem; grid-template-columns: repeat(auto-fill, minmax(min(100%, 17rem), 1fr)); }
  .made.many { grid-template-columns: repeat(auto-fill, minmax(66px, 1fr)); max-width: 40rem; gap: 0.45rem; }
  .cell { display: grid; gap: 0.15rem; align-content: start; text-align: center; line-height: 1.15; overflow-wrap: anywhere; }
  .row1 { display: flex; gap: 0.6rem; align-items: flex-start; }
  .t { width: 56px; flex: none; }
  .w { flex: 1; min-width: 0; min-height: 0; padding: 0; background: none; border: 0; text-align: left; display: flex; flex-direction: column; gap: 0.05rem; line-height: 1.3; white-space: normal; overflow-wrap: anywhere; }
  .tags { display: flex; gap: 0.6rem; }
  .q { text-transform: capitalize; }
  .bonus { color: var(--uncommon); } .bonus.grand { color: #f0c45c; }
  .rest { margin: 0; }
</style>
