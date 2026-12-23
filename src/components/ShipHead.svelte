<script lang="ts">
  // v0.37.2: a ship in one glance: its picture, its name, where it is, and how whole it is. The rest goes under it.
  import type { Snippet } from 'svelte';
  import ShipArt from './ShipArt.svelte';
  import { __t, fmtDur } from '../lib/i18n/index.svelte';
  import { game } from '../lib/game.svelte';
  import { ships, waterName, type Ship } from '../lib/ships.svelte';

  let { ship, now, width = 132, children }: { ship: Ship; /** the server's clock */ now: number; width?: number; children?: Snippet } = $props();
  const place = (id: string | null) => game.zones.find((z) => z.id === id)?.name ?? '';
  const left = (iso: string | null) => (iso ? Math.max(0, Math.ceil((new Date(iso).getTime() - now) / 1000)) : 0);
  const hullName = $derived(ships.catalog?.hulls.find((h) => h.id === ship.hull)?.name ?? ''), buildName = $derived(ships.catalog?.builds.find((b) => b.id === ship.build)?.name ?? '');
  const slip = $derived(ship.state === 'building');
  const where = $derived(
    slip ? (ship.ready_at ? __t('On the slipway in {0}, ready in {1}', [place(ship.city), fmtDur(left(ship.ready_at))]) : __t('On the slipway in {0}, waiting for materials', [place(ship.city)]))
    : ship.state === 'coming' ? __t('A pilot brings it to {0}, {1} left', [place(ship.city), fmtDur(left(ship.ready_at))])
    : ship.state === 'docked' ? __t('In the harbour of {0}', [place(ship.city)])
    : ship.state === 'sailing' ? __t('Under way to {0}, {1} left', [waterName(ship.to_water), fmtDur(left(ship.arrives_at))])
    : ship.state === 'battle' ? __t('In a battle at {0}', [waterName(ship.water)])
    : __t('At anchor: {0}', [waterName(ship.water)]),
  );
  const whole = $derived(slip ? 1 : Math.max(0, Math.min(1, ship.hp / Math.max(1, ship.spec.hp))));
</script>

<div class="ship">
  <ShipArt hull={ship.hull} build={ship.build} parts={ship.parts} {width} {whole} {slip} crew={slip ? 0 : Math.min(ship.sailors, 10)} guns={ship.guns?.n} />
  <div class="txt">
    <div><strong class="big">{ship.name}</strong> <span class="muted small">{buildName} {hullName.toLowerCase()}{#if ship.guild}{' · '}[{ship.guild.tag}]{/if}{#if !ship.mine}{' · '}captain {ship.owner}{/if}</span></div>
    <div class="small">{where}</div>
    {#if !slip}
      <div class="hull" title="{Math.floor(ship.hp)} / {ship.spec.hp}">
        <div class="bar thin"><div style="width:{whole * 100}%;background:var({whole < 0.3 ? '--bad' : whole < 0.6 ? '--accent' : '--good'})"></div></div>
        <span class="small nums">Hull {Math.floor(ship.hp)}/{ship.spec.hp}</span>
      </div>
    {/if}
    {@render children?.()}
  </div>
</div>

<style>
  .ship { display: flex; gap: 0.8rem; align-items: center; }
  .txt { flex: 1; min-width: 0; display: grid; gap: 0.25rem; }
  .big { font-size: 1.1rem; overflow-wrap: anywhere; }
  .hull { display: flex; align-items: center; gap: 0.5rem; }
  .hull .bar { flex: 1; }
  .nums { font-variant-numeric: tabular-nums; white-space: nowrap; }
  .bar.thin { height: 6px; }
</style>
