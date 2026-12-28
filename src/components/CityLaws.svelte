<script lang="ts">
  // v0.42.5: the laws of a guild's city as a form, a line in SettlementActs. It shows what the city has now; what you type lies over it, and only that is sent:
  // nothing that was another city's, and nothing that another officer has changed in the meantime.
  import { game } from '../lib/game.svelte';
  import { guild } from '../lib/guild.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { setPolicy, type CityPolicy, type Settlement } from '../lib/settlement.svelte';

  let { s, officer }: { s: Settlement; officer: boolean } = $props();
  type Num = Exclude<keyof CityPolicy, 'open'>;
  const TAXES = [['shop_tax', 'Shop tax %', 25, 0.5], ['auction_tax', 'Auction tax %', 25, 0.5], ['craft_tax', 'Craft tax %', 25, 0.5], ['governor_share', "Governor's share %", 100, 5]] as const;
  let typed = $state<Partial<Record<Num, number | null>>>({});
  let open = $state<boolean | null>(null), gov = $state('');
  /** As it stands in the form: a toll in gold, a share in percent. */
  const now = (k: Num) => (k === 'toll' ? Number(s.policy!.toll) : Math.round(Number(s.policy![k]) * 1000) / 10);
  const shown = (k: Num) => (typed[k] === undefined ? now(k) : typed[k]);

  async function post() {
    const law: Partial<CityPolicy> = open === null ? {} : { open };
    // an empty box changes nothing
    for (const [k, v] of Object.entries(typed) as [Num, number | null][]) if (v !== null) law[k] = k === 'toll' ? Math.round(v) : v / 100;
    if (await setPolicy(s.id, law, gov || null) !== null) { typed = {}; open = null; gov = ''; }
  }
</script>

<div class="laws small">
  <label>Road toll (gold per journey into the land) <input type="number" min="0" max="1000" bind:value={() => shown('toll'), (v) => (typed.toll = v)} /></label>
  {#each TAXES as [k, label, top, step] (k)}
    <label>{__t(label)} <input type="number" min="0" max={top} {step} bind:value={() => shown(k), (v) => (typed[k] = v)} /></label>
  {/each}
  <label class="chk"><input type="checkbox" bind:checked={() => open ?? s.policy!.open, (v) => (open = v)} /> Outsiders may trade here</label>
  {#if officer}
    <label>Governor
      <select bind:value={() => gov || (s.governor ?? ''), (v) => (gov = v)}>
        <option value="">(keep)</option>
        {#each guild.mine?.members ?? [] as mm (mm.id)}<option value={mm.id}>{mm.name}</option>{/each}
      </select>
    </label>
  {/if}
  <p class="muted">Higher taxes and tolls bring in more gold but lower the land's stability. Your guild never pays them.</p>
  <div class="row"><button disabled={game.busy} onclick={post}>Post the laws</button></div>
</div>

<style>
  .laws { display: grid; gap: var(--s-2); }
  .laws p { margin: 0; }
  label { display: flex; justify-content: space-between; gap: var(--s-2); align-items: center; }
  input[type='number'] { width: 6rem; }
  .chk { justify-content: flex-start; }
</style>
