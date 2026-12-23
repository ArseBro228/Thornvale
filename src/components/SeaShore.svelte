<script lang="ts">
  // v0.37.2: on a beach: the ships that lie at anchor off it, to row back to, and a signal fire for a hero who is on an island without one. Shows nothing where there is no sea.
  import ShipHead from './ShipHead.svelte';
  import ShipHold from './ShipHold.svelte';
  import Fold from './Fold.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { boardShip, callRescue, loadWaters, ships } from '../lib/ships.svelte';

  const c = $derived(game.me!.character);
  const st = $derived(ships.state);
  const off = $derived([...(st?.ships ?? []), ...(st?.here ?? [])].filter((s) => s.state === 'anchored' && s.reach));
  $effect(() => { if (off.length) void loadWaters(); });
  const fire = $derived(!off.some((s) => s.mine) && c.action !== 'travel' ? (st?.stranded ?? null) : null);
  const port = $derived(game.zones.find((z) => z.id === fire?.city)?.name ?? '');
  async function light() {
    if (fire && (await confirm(__t('A fishing boat takes you to {0}. It takes 45 minutes and costs {1} gold.', [port, fire.gold.toLocaleString()])))) void callRescue();
  }
</script>

{#each off as s (s.id)}
  <div class="row-card stack">
    <ShipHead ship={s} now={serverNow()} width={92} />
    <div class="row"><button class="primary" disabled={game.busy || !!c.action || !!c.auto_monster || (!s.mine && s.aboard.length >= s.spec.heroes)} onclick={() => void boardShip(s.id)}>🚣 Row to the ship</button></div>
    <Fold id="shore-hold" plain title="The hold" note={`${(s.spec.hold - s.room).toLocaleString()}/${s.spec.hold.toLocaleString()}`}><ShipHold ship={s} /></Fold>
  </div>
{/each}
{#if fire}
  <div class="row-card fire">
    <span class="small">No ship of yours lies off this beach. A signal fire brings a fishing boat, which takes you to {port}.</span>
    <button class="small" disabled={game.busy || !!c.action || !!c.auto_monster} onclick={() => void light()}>🔥 Light a signal fire</button>
  </div>
{/if}

<style>
  .fire { display: flex; align-items: center; gap: 0.6rem; flex-wrap: wrap; }
  .fire span { flex: 1 1 11rem; }
</style>
