<script lang="ts">
  import ScreenHead from './ScreenHead.svelte';
  import Info from './Info.svelte';
  import { confirm } from '../lib/ask.svelte';
  import Fold from './Fold.svelte';
  import Price from './Price.svelte';
  // v0.7.8: a guild city grows into a full town. v0.17.0: it starts as a bare gate and every building
  // is a construction project: an officer marks out the ground, members bring gold and materials (from
  // their own bag or, for officers, from the guild), then the builders need time. Trainers are still
  // hired or invited.
  import { addFacility, buildCancel, buildGive, buildRush, buildStart, cityWorks, type CityFacility, type CityWorks, type Settlement } from '../lib/settlement.svelte';
  import { guild } from '../lib/guild.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { loadCity, reloadSpots, DISTRICTS, districtOf, type CitySpot, type District } from '../lib/city.svelte';
  import { __t, fmtDur } from '../lib/i18n/index.svelte';
  import { charters, loadCharters } from '../lib/charters.svelte';

  let { city, district }: { city: Settlement; district?: District } = $props();
  let works = $state<CityWorks | null>(null);
  const officer = $derived(guild.mine?.rank === 'leader' || guild.mine?.rank === 'officer');
  const here = $derived(game.me?.character.location === city.zone);
  const gold = $derived(game.me?.character.gold ?? 0);

  async function load() {
    works = await cityWorks(city.id);
  }
  $effect(() => {
    void city.id;
    void load();
  });

  let now = $state(serverNow());
  $effect(() => {
    const t = setInterval(() => (now = serverNow()), 1000);
    return () => clearInterval(t);
  });
  const leftSecs = (f: CityFacility) => (f.build?.ends_at ? Math.max(0, Math.ceil((new Date(f.build.ends_at).getTime() - now) / 1000)) : null);
  // When a building is finished, look again so it shows up in the city.
  let reloading = false;
  $effect(() => {
    if (!works || reloading) return;
    if (works.facilities.some((f) => f.build?.ends_at && leftSecs(f) === 0)) {
      reloading = true;
      setTimeout(async () => {
        await after();
        reloading = false;
      }, 2500);
    }
  });

  async function after() {
    reloadSpots();
    await Promise.all([load(), loadCity()]);
  }
  async function add(id: string, invite: boolean) {
    if (await addFacility(city.id, id, invite)) await after();
  }
  // v0.25.5: Raised Overnight.
  $effect(() => {
    if (works?.facilities.some((f) => f.build?.ends_at) && !charters.state) void loadCharters();
  });
  const rusher = $derived(!!charters.state?.charters.some((x) => x.capstone === 'woodcutting_k1'));
  async function rush(f: CityFacility) {
    if (await buildRush(city.id, f.id)) await after();
  }
  async function start(f: CityFacility) {
    if (await buildStart(city.id, f.id)) await load();
  }
  async function cancel(f: CityFacility) {
    if (!await confirm(`Call off the ${f.name}? What was delivered goes to the treasury and storehouse.`, { yes: 'Call it off', danger: true })) return;
    if (await buildCancel(city.id, f.id)) await load();
  }
  let qty = $state<Record<string, number>>({});
  const key = (f: CityFacility, what: string) => `${f.id}:${what}`;
  /** What is typed: an empty box gives nothing. */
  const amount = (f: CityFacility, what: string) => Math.floor(qty[key(f, what)] || 0);
  const most = (f: CityFacility, what: string, left: number) => Math.min(left, Math.max(myHave(f, what), officer ? storeHave(f, what) : 0));
  async function give(f: CityFacility, what: string, from: 'bag' | 'store') {
    const n = Math.min(f.build?.left[what] ?? 0, amount(f, what));
    if (n < 1) return;
    const r = await buildGive(city.id, f.id, what, n, from);
    if (r) {
      delete qty[key(f, what)];
      await load();
    }
  }

  const resName = (id: string) => (id === 'gold' ? __t('Gold') : (game.resources[id]?.name ?? id));
  const myHave = (f: CityFacility, what: string) => (what === 'gold' ? gold : (f.mine?.[what] ?? 0));
  const storeHave = (f: CityFacility, what: string) => (what === 'gold' ? (works?.treasury ?? 0) : (f.have?.[what] ?? 0));
  /** Share of the whole bill delivered so far, counting every unit of gold and material alike by value. */
  function progress(f: CityFacility): number {
    const b = f.build;
    if (!b) return 0;
    if (b.ends_at) return 1;
    const need = (k: string) => (k === 'gold' ? f.cost / 100 : (f.res[k] ?? 0));
    const keys = ['gold', ...Object.keys(f.res)];
    const total = keys.reduce((s, k) => s + need(k), 0);
    const left = keys.reduce((s, k) => s + (k === 'gold' ? (b.left.gold ?? 0) / 100 : (b.left[k] ?? 0)), 0);
    return total > 0 ? 1 - left / total : 1;
  }
  const distOf = (f: CityFacility): District => districtOf({ id: f.id, kind: f.kind, area: f.area } as CitySpot);
  const building = $derived(works?.facilities.filter((f) => !f.built && f.build) ?? []);
  const ideas = $derived(works?.facilities.filter((f) => !f.built && !f.build && !f.leader && (!district || distOf(f) === district)) ?? []);
  const trainers = $derived(works?.facilities.filter((f) => !f.built && f.leader && (!district || district === 'hall')) ?? []);
  const built = $derived(works?.facilities.filter((f) => f.built) ?? []);
  const full = $derived(!!works && building.length >= works.max_builds);
  const groups = $derived(DISTRICTS.map((d) => ({ d, list: ideas.filter((f) => distOf(f) === d.id) })).filter((g) => g.list.length));
  const needName = (f: CityFacility) => works?.facilities.find((x) => x.id === f.needs)?.name ?? f.needs;
</script>

{#if works}
  <div class="panel stack works">
    <ScreenHead title="🏗 City works" art="scene-city-works" flat>
      {#snippet info()}<Info>{city.name} is built from nothing. An officer marks out a building, then any member standing in the city brings the gold and materials, from their own bag or (officers) from the guild's treasury and storehouse. When everything is delivered the builders need time to finish. Up to {works?.max_builds} buildings go up at once. Land now: {works?.population} people, stability {works?.stability}.</Info>{/snippet}
      {#snippet right()}<span class="small muted">Treasury <strong class="gold">{works?.treasury.toLocaleString()}</strong></span>{/snippet}
    </ScreenHead>
    {#if !here}<p class="small muted">Stand in the city to start works or bring materials.</p>{/if}

    {#if building.length}
      <h4>Under construction</h4>
      {#each building as f (f.id)}
        {@const b = f.build!}
        {@const secs = leftSecs(f)}
        <div class="proj">
          <div class="spread">
            <strong>🏗 {f.name}</strong>
            {#if secs !== null}<span class="small good">⚒ Builders at work · {secs > 0 ? fmtDur(secs) : 'finishing…'}</span>
            {:else}<span class="small muted">{Math.round(progress(f) * 100)}% delivered{b.by ? ` · started by ${b.by}` : ''}</span>{/if}
          </div>
          <div class="bar"><i style="width:{Math.round((secs !== null && f.build_secs ? 1 - secs / f.build_secs : progress(f)) * 100)}%" class:work={secs !== null}></i></div>
          {#if rusher && secs !== null && secs > 0 && secs <= f.build_secs * 0.25}
            <button class="small" disabled={game.busy} onclick={() => rush(f)}>🌙 Raise it overnight</button>
          {/if}
          {#if secs === null}
            {#each ['gold', ...Object.keys(f.res)] as what (what)}
              {@const total = what === 'gold' ? f.cost : f.res[what]}
              {@const left = b.left[what] ?? 0}
              <div class="need small" class:done={left === 0}>
                <span class="grow">{left === 0 ? '✓' : '•'} {resName(what)}: <strong>{(total - left).toLocaleString()}</strong> / {total.toLocaleString()}
                  {#if left > 0}<span class="muted"> · you have {myHave(f, what).toLocaleString()}{officer ? `, the guild ${storeHave(f, what).toLocaleString()}` : ''}</span>{/if}</span>
                {#if left > 0}
                  <input type="number" min="1" max={left} placeholder="0" bind:value={qty[key(f, what)]} aria-label="How much {resName(what)}" />
                  <button class="link small" disabled={most(f, what, left) < 1} title="As much as is missing and at hand" onclick={() => (qty[key(f, what)] = most(f, what, left))}>Max</button>
                  <button class="small" disabled={game.busy || !here || myHave(f, what) < 1 || amount(f, what) < 1} onclick={() => give(f, what, 'bag')}>Give</button>
                  {#if officer}<button class="small" disabled={game.busy || !here || storeHave(f, what) < 1 || amount(f, what) < 1} onclick={() => give(f, what, 'store')}>From guild</button>{/if}
                {/if}
              </div>
            {/each}
            {#if officer}<button class="link small bad" disabled={game.busy} onclick={() => cancel(f)}>Call it off</button>{/if}
          {/if}
        </div>
      {/each}
    {/if}

    {#if groups.length}
      <!-- v0.42.1: what can be built and who can be hired are long lists: one line each until somebody opens them. -->
      <Fold id="works-next" plain title="Build next" note={full ? __t('{0} already going up', [works.max_builds]) : `${ideas.length}`} start={!building.length}>
      {#if full}<p class="small bad">Only {works.max_builds} can go up at a time: finish one first.</p>{/if}
      <div class="many">
      {#each groups as g (g.d.id)}
        <div class="small muted dist">{g.d.icon} {g.d.name}</div>
        {#each g.list as f (f.id)}
          <div class="item">
            <div class="grow">
              <strong>{f.name}</strong>
              <div class="small muted">{f.blurb}</div>
              <div class="small">
                Needs <Price n={f.cost} />{#each Object.entries(f.res) as [k, n] (k)}, {n} {resName(k)}{/each}
                · ⏱ {fmtDur(f.build_secs)} to build
                {#if f.needs}<br /><span class:bad={!f.needs_ok}>Needs the {needName(f)} first</span>{/if}
              </div>
            </div>
            <div class="btns">
              <button class="small" disabled={game.busy || !officer || !here || full || !f.needs_ok} onclick={() => start(f)}
                title={officer ? '' : 'Only officers and the leader can start works'}>Start</button>
            </div>
          </div>
        {/each}
      {/each}
      </div>
      </Fold>
    {/if}

    {#if trainers.length}
      <Fold id="works-trainers" plain title="Trainers to invite or hire" note={`${trainers.length}`}>
      <div class="many">
    {#each trainers as f (f.id)}
      <div class="item">
        <div class="grow">
          <strong>{f.name}</strong> <span class="small muted">· faction leader</span>
          <div class="small muted">{f.blurb}</div>
          <div class="small">
            Hire: <Price n={f.cost} /> from the treasury
            <br />Invite free: {f.inv_pop} people and stability {f.inv_stab}{#if f.invite_ok}{" "}<span class="good">✓ ready</span>{/if}
          </div>
        </div>
        <div class="btns">
          <button class="small" disabled={game.busy || !officer || !here || !f.invite_ok} onclick={() => add(f.id, true)}>Invite</button>
          <button class="small" disabled={game.busy || !officer || !here || works.treasury < f.cost} onclick={() => add(f.id, false)}>Hire</button>
        </div>
      </div>
    {/each}
      </div>
      </Fold>
    {/if}

    {#if !building.length && !ideas.length && !trainers.length && !district}
      <p class="small good">{city.name} has everything Hearthmoor has to offer its people.</p>
    {/if}
    {#if !officer}<p class="small muted">Only officers and the leader can start works or hire trainers; every member can bring materials.</p>{/if}
    {#if built.length}
      <p class="small muted">Standing here: {built.map((f) => f.name).join(', ')}.</p>
    {/if}
  </div>
{/if}

<style>
  .works { container-type: inline-size; }
  .many { display: grid; grid-template-columns: minmax(0, 1fr); gap: var(--s-2) var(--s-4); }
  .dist { grid-column: 1 / -1; }
  @container (min-width: 700px) { .many { grid-template-columns: repeat(2, minmax(0, 1fr)); } }
  .bad { color: var(--bad-text); }
  .item { display: flex; gap: 0.6rem; align-items: center; }
  .grow { flex: 1; min-width: 0; }
  .btns { display: flex; flex-direction: column; gap: 0.3rem; }
  .btns button { min-width: 4.5rem; }
  h4 { margin: 0.4rem 0 0; font-size: 0.9rem; }
  .dist { margin-top: 0.2rem; font-weight: 600; }
  .proj { border: 1px solid var(--border, #3a3226); border-radius: 8px; padding: 0.45rem 0.55rem; display: grid; gap: 0.3rem; background: rgba(0, 0, 0, 0.15); }
  .bar { height: 7px; border-radius: 4px; background: rgba(255, 255, 255, 0.08); overflow: hidden; }
  .bar i { display: block; height: 100%; background: #c9a14a; transition: width 0.4s; }
  .bar i.work { background: #6fa65a; }
  .need { display: flex; gap: 0.35rem; align-items: center; flex-wrap: wrap; }
  .need.done { color: var(--muted); }
  .need input { width: 4.6rem; }
  @media (max-width: 420px) {
    .item { flex-wrap: wrap; }
    .btns { flex-direction: row; width: 100%; }
    .btns button { flex: 1; }
  }
</style>
