<script lang="ts">
  // v0.7.8: a guild city grows into a full town. Officers build Hearthmoor's other buildings and
  // hire (or, when the land thrives, invite) the class trainers.
  import { addFacility, cityWorks, type CityWorks, type Settlement } from '../lib/settlement.svelte';
  import { guild } from '../lib/guild.svelte';
  import { game } from '../lib/game.svelte';
  import { loadCity, reloadSpots } from '../lib/city.svelte';

  let { city }: { city: Settlement } = $props();
  let works = $state<CityWorks | null>(null);
  const officer = $derived(guild.mine?.rank === 'leader' || guild.mine?.rank === 'officer');
  const here = $derived(game.me?.character.location === city.zone);

  async function load() {
    works = await cityWorks(city.id);
  }
  $effect(() => {
    void city.id;
    void load();
  });

  async function add(id: string, invite: boolean) {
    if (await addFacility(city.id, id, invite)) {
      reloadSpots();
      await Promise.all([load(), loadCity()]);
    }
  }
  const resName = (id: string) => game.resources[id]?.name ?? id;
  const missing = $derived(works?.facilities.filter((f) => !f.built) ?? []);
  const built = $derived(works?.facilities.filter((f) => f.built) ?? []);
</script>

{#if works}
  <div class="panel stack works">
    <div class="spread"><h3>🏗 City works</h3><span class="small muted">Treasury <strong class="gold">{works.treasury.toLocaleString()}</strong></span></div>
    <p class="small muted">
      Grow {city.name} into a full town. Buildings are paid from the treasury and the storehouse. Faction leaders can be hired,
      or invited for free once the land has enough people and is stable. Land now: {works.population} people, stability {works.stability}.
    </p>
    {#if !officer}<p class="small muted">Only officers and the leader can order works.</p>{:else if !here}<p class="small muted">Stand in the city to order works.</p>{/if}
    {#each missing as f (f.id)}
      {@const short = Object.entries(f.res).filter(([k, n]) => (f.have[k] ?? 0) < n)}
      <div class="item">
        <div class="grow">
          <strong>{f.name}</strong>{#if f.leader}{" "}<span class="small muted">· faction leader</span>{/if}
          <div class="small muted">{f.blurb}</div>
          <div class="small">
            {f.leader ? 'Hire' : 'Build'}: <span class="gold">{f.cost.toLocaleString()}g</span>{#each Object.entries(f.res) as [k, n] (k)}, <span class:bad={(f.have[k] ?? 0) < n}>{n} {resName(k)} ({f.have[k] ?? 0})</span>{/each}
            {#if f.leader}<br />Invite free: {f.inv_pop} people and stability {f.inv_stab}{#if f.invite_ok}{" "}<span class="good">✓ ready</span>{/if}{/if}
          </div>
        </div>
        <div class="btns">
          {#if f.leader}
            <button class="primary small" disabled={game.busy || !officer || !here || !f.invite_ok} onclick={() => add(f.id, true)}>Invite</button>
          {/if}
          <button class="small" class:primary={!f.leader} disabled={game.busy || !officer || !here || works.treasury < f.cost || short.length > 0}
            onclick={() => add(f.id, false)}>{f.leader ? 'Hire' : 'Build'}</button>
        </div>
      </div>
    {:else}
      <p class="small good">{city.name} has everything Hearthmoor has to offer its people.</p>
    {/each}
    {#if built.length}
      <p class="small muted">Already here: {built.map((f) => f.name).join(', ')}.</p>
    {/if}
  </div>
{/if}

<style>
  .item { display: flex; gap: 0.6rem; align-items: center; }
  .grow { flex: 1; min-width: 0; }
  .btns { display: flex; flex-direction: column; gap: 0.3rem; }
  .btns button { min-width: 4.5rem; }
  @media (max-width: 420px) {
    .item { flex-wrap: wrap; }
    .btns { flex-direction: row; width: 100%; }
    .btns button { flex: 1; }
  }
</style>
