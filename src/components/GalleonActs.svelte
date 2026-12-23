<script lang="ts">
  // v0.38.8: what a guild can do with its galleon besides sailing it: an officer takes the helm, and anybody carries the cargo into the store of the guild.
  import { confirm } from '../lib/ask.svelte';
  import { game, toast } from '../lib/game.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { storeHold, takeHelm, type Ship } from '../lib/ships.svelte';

  let { ship }: { ship: Ship } = $props();
  const cargo = $derived(Object.values(ship.goods ?? {}).reduce((a, b) => a + b, 0));
  async function helm() {
    if (await confirm(__t('Take the helm of {0} from {1}? From then on you choose the way.', [ship.name, ship.owner]))) void takeHelm(ship.id);
  }
  async function store() {
    const r = await storeHold(ship.id);
    if (r) toast(__t('{0} units went into the store of the guild.', [r.moved.toLocaleString()]));
  }
</script>

{#if ship.guild && (ship.helm || (ship.state === 'docked' && ship.reach && cargo))}
  <div class="row">
    {#if ship.helm}<button disabled={game.busy} onclick={() => void helm()}>☸ {__t('Take the helm')}</button>{/if}
    {#if ship.state === 'docked' && ship.reach && cargo}<button disabled={game.busy} onclick={() => void store()}>{__t('Carry the cargo into the store of the guild')}</button><span class="small muted">{cargo.toLocaleString()}</span>{/if}
  </div>
{/if}
