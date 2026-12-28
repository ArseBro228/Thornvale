<script lang="ts">
  /**
   * v0.37.1: what the craftsman of this city workshop asks for today. Orders are the hero's own and ask only for what they can make.
   * "Make it" opens the pattern below with the temper, the rarity and the number that were asked for.
   */
  import { store } from '../lib/store';
  import Info from './Info.svelte';
  import OneLine from './OneLine.svelte';
  import OrderCard from './OrderCard.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { bench } from '../lib/bench.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { fmtDur } from '../lib/i18n/index.svelte';
  import { fillTownOrder, loadTownOrders, orderLine, orderName, RANKS, recipeOf, toldFirst, townOrders, type TownOrder } from '../lib/townorders.svelte';
  import { screen } from '../lib/screen.svelte';
  import type { Station } from '../lib/types';
  let { station, onmake }: { station: Station; onmake: (o: TownOrder) => void } = $props();

  // Again after every job, walk and change of the bag: what the hero carries decides which orders are ready.
  $effect(() => {
    const c = game.me?.character;
    void [station, c?.city_spot, c?.location, c?.action, JSON.stringify(c?.craft_last ?? null), game.me?.inventory.length];
    void loadTownOrders();
  });
  const s = $derived(townOrders.state);
  const here = $derived(s && s.station === station && s.city === game.me?.character.location ? s : null);
  const list = $derived(here ? here.orders.filter((o) => o.city === here.city && o.station === station) : []);
  const ready = $derived(list.filter((o) => !o.done && o.have >= o.qty).length);
  const next = $derived(here ? RANKS[here.rank + 1] : undefined);
  const full = $derived(!!here && here.today >= here.limit);
  const left = $derived(here ? fmtDur(Math.max(60, Math.round((new Date(here.day_ends).getTime() - serverNow()) / 60000) * 60)) : '');

  // v0.39.3: they begin folded, because the bench is what you came for; v0.42.1: on a PC too, as one line that says what is asked for. Each device remembers its own choice.
  const KEEP = screen.phone ? 'tv-town-orders-phone' : 'tv-town-orders-pc';
  let open = $state(store.get(KEEP) === 'open');
  $effect(() => store.set(KEEP, open ? 'open' : 'closed'));

  async function hand(o: TownOrder) {
    const say = toldFirst(o);
    if (say && !(await confirm(say))) return;
    await fillTownOrder(o);
  }
  function make(o: TownOrder) {
    bench.order = { recipe: o.recipe, n: Math.max(1, Math.ceil((o.qty - o.have) / Math.max(1, recipeOf(o)?.out_qty ?? 1))), rarity: o.rarity, temper: o.temper };
    onmake(o);
  }
</script>

{#if here && list.length}
  <div class="stack orders">
    <OneLine tone={ready ? 'good' : 'line'}>
      <strong>Orders of the town</strong>{' '}<Info label="Orders of the town">
        <p>The craftsmen of every city ask you for pieces you know how to make, and pay well above what the Junk Dealer gives. An order waits until the end of the next day. A filled one is replaced the day after.</p>
        <p>The pieces must be made by hand, by you or by another player. Only your own work teaches you the craft. Worn, locked, upgraded, enchanted, socketed and spoiled pieces are never taken, and the plainest one goes first.</p>
        <p>You can fill {here.limit} orders a day in all cities together. The better they know you, the more they pay (10% with every rank) and the more they take in a day (one more with every rank). From the rank "Known" on they also ask for special work.</p></Info>
      {#if ready}{' '}<span class="good small">{ready} ready</span>{/if}
      {#if !open}{' '}<span class="muted small">{list.filter((o) => !o.done).map((o) => `${o.qty} × ${orderName(o)}`).join(' · ')}</span>{/if}
      {#snippet act()}<button aria-expanded={open} onclick={() => (open = !open)}>{open ? 'Hide' : 'Show'}</button>{/snippet}
    </OneLine>
    {#if open}
      <div class="rank small">
        <span><strong>{RANKS[here.rank].name}</strong> <span class="muted">{here.filled.toLocaleString()} {#if next}/ {next.at}{:else}filled{/if}</span></span>
        {#if next}<span class="bar" aria-hidden="true"><i style:width="{Math.min(100, ((here.filled - RANKS[here.rank].at) / (next.at - RANKS[here.rank].at)) * 100)}%"></i></span>{/if}
        <span class={full ? 'bad' : 'muted'}>Today {here.today}/{here.limit}{full ? `, more in ${left}` : ''}</span>
      </div>
      <div class="list">
        {#each list as o (o.id)}
          <OrderCard {o} line={orderLine(o)}>
            {#snippet acts()}
              {#if o.have >= o.qty}<button class="primary" disabled={game.busy || full} onclick={() => hand(o)}>Hand in</button>
              {:else}<button onclick={() => make(o)}>Make it</button>{/if}
            {/snippet}
          </OrderCard>
        {/each}
      </div>
      {#if !here.rank}<p class="small muted hint">Fill {RANKS[1].at} orders in any city, and they will ask you for special work too.</p>{/if}
    {/if}
  </div>
{/if}

<style>
  .hint { margin: 0; }
  .rank { display: flex; flex-wrap: wrap; align-items: center; gap: 0.3rem 0.8rem; }
  .bar { flex: 1 1 6rem; max-width: 16rem; height: 6px; border-radius: 3px; background: var(--line); overflow: hidden; }
  .bar i { display: block; height: 100%; background: var(--accent); }
  .list { display: grid; grid-template-columns: repeat(auto-fit, minmax(min(100%, 21rem), 1fr)); gap: 0.5rem; }
</style>
