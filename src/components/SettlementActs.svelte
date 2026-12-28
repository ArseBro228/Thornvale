<script lang="ts">
  // v0.43.0: what can be done with one building of a guild: three numbers, then Collect and the next level, the soldiers, and behind one line each the improvements and the laws. A button that is off says why.
  // On the page of the building itself (SettlementInside) and in the list of a land (SettlementsPanel).
  import type { Snippet } from 'svelte';
  import Fold from './Fold.svelte';
  import Info from './Info.svelte';
  import Price from './Price.svelte';
  import Why from './Why.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { game, liveHp } from '../lib/game.svelte';
  import { guild } from '../lib/guild.svelte';
  import { heldBy } from '../lib/held';
  import { __t, trData } from '../lib/i18n/index.svelte';
  import { num } from '../lib/num';
  import { collectOff, fillTo, hireOff, waiting, workOff, type StlOff } from '../lib/settleview';
  import { collect, demolish, guardMult, improve, maxSoldiers, raid, resting, setGarrison, setPolicy, settle, typeOf, upgrade, type CityPolicy, type Settlement } from '../lib/settlement.svelte';

  let { s, main = false, children }: { s: Settlement; /** the page of the building itself: its Collect may be the gold button */ main?: boolean; /** what stands before "Tear it down", which is always last */ children?: Snippet } = $props();
  const c = $derived(game.me!.character);
  const d = $derived(settle.data);
  const t = $derived(typeOf(s.type));
  const myGuild = $derived(guild.mine?.guild?.id ?? null);
  const ours = $derived(!!myGuild && s.guild_id === myGuild);
  const officer = $derived(guild.mine?.rank === 'leader' || guild.mine?.rank === 'officer');
  const here = $derived(!!s.zone && c.location === s.zone);
  const treasury = $derived(d?.treasury ?? 0), upkeep = $derived(d?.upkeep ?? 60);
  const held = $derived(heldBy());
  const max = $derived(maxSoldiers(s));
  const garrison = $derived({ soldiers: s.soldiers, max, treasury, upkeep, attack: s.raided_now });
  const fill = $derived(fillTo(garrison)), noHire = $derived(hireOff(garrison));
  /** Castles and towers earn nothing: there is nothing to collect. */
  const earns = $derived(t?.kind === 'settlement');
  const waits = $derived(waiting(s, s.stash_cap ?? t?.stash_cap ?? 0));
  const goods = $derived(waits.goods.map(([k, n]) => `${num(n)} ${trData(game.resources[k]?.name ?? k)}`).join(', '));
  const noCollect = $derived(collectOff({ here, busy: !!held, ready: waits.ready }));
  const noLevel = $derived(workOff({ here, attack: s.raided_now, treasury, cost: s.upgrade_cost ?? 0 }));
  const tracks = $derived(Object.entries(t?.tracks ?? {}));
  const done = $derived(tracks.reduce((a, [k]) => a + (s.upgrades?.[k] ?? 0), 0));
  const canLaw = $derived(s.type === 'city' && ours && !!s.policy && (officer || s.governor === c.id));
  const pct = (v: number | undefined) => `${Math.round(Number(v ?? 0) * 1000) / 10}%`;

  const words = (why: StlOff, cost = 0): string | null => {
    switch (why) {
      case 'away': return cost ? __t('An officer walks here to have it done.') : __t('Walk here to collect it.');
      case 'busy': return held;
      case 'attack': return __t('Raiders are at the gate.');
      case 'nothing': return __t('Nothing waits here yet.');
      case 'full': return __t('The garrison is full. A higher level holds more.');
      case 'treasury': return __t('The guild treasury is {0} gold short.', [num(cost - treasury)]);
      default: return null;
    }
  };
  const raidOff = $derived(!here ? __t('Walk here to raid it.') : s.raided_now ? __t('Somebody attacks it right now.') : resting(s) ? __t('It is still recovering from the last raid.') : liveHp() < 1 ? __t('You have no health left.') : held);

  async function doUpgrade() {
    if (s.upgrade_cost != null && await confirm(`Raise ${s.name} to level ${(s.level ?? 1) + 1} for ${s.upgrade_cost.toLocaleString()} gold from the treasury?`)) void upgrade(s.id);
  }
  async function doImprove(k: string, name: string) {
    const cost = s.improve_costs?.[k];
    if (cost != null && await confirm(`${name} for ${s.name}: ${cost.toLocaleString()} gold from the treasury?`)) void improve(s.id, k, name);
  }
  async function soldiers(n: number) {
    const k = Math.max(0, Math.min(max, n)), extra = k - s.soldiers;
    if (!extra) return;
    if (extra > 0 && !await confirm(`Hire ${extra} soldier${extra === 1 ? '' : 's'} for ${s.name}? ${(extra * upkeep).toLocaleString()} gold now, then ${(k * upkeep).toLocaleString()} gold a day from the treasury for the whole garrison.`)) return;
    await setGarrison(s.id, k);
  }
  async function doRaid() {
    if (await confirm(`Raid ${s.name}? You fight ${s.soldiers ? __t('its garrison of {0}', [s.soldiers]) : __t('its settlers')} (×${guardMult(s).toFixed(2)} the land's guards). Win and you carry off half its stash.`)) void raid(s.id);
  }
  async function tearDown() {
    if (await confirm(`Tear down ${s.name}? Its stash goes to the treasury; the building cost is lost.`, { yes: 'Tear down', danger: true })) void demolish(s.id);
  }

  // ---- the laws of a city ----
  // svelte-ignore state_referenced_locally
  let law = $state<CityPolicy>({ toll: 0, shop_tax: 0.05, auction_tax: 0.05, craft_tax: 0.05, governor_share: 0, open: true, ...(s.policy ?? {}) });
  // svelte-ignore state_referenced_locally
  let gov = $state(s.governor ?? '');
  const TAXES = [['shop_tax', 'Shop tax %', 25, 0.5], ['auction_tax', 'Auction tax %', 25, 0.5], ['craft_tax', 'Craft tax %', 25, 0.5], ['governor_share', "Governor's share %", 100, 5]] as const;
</script>

<div class="acts">
  <dl class="nums">
    {#if earns}<div><dt>Waiting here</dt><dd><strong class:some={waits.ready}>{num(waits.gold)} gold</strong>{#if waits.full}{' '}<span class="small warn">full</span>{/if}{#if s.gold_hour}<span class="small muted">{num(s.gold_hour)} an hour{s.pop_mult != null && s.pop_mult > 1 ? ` (×${s.pop_mult})` : ''}</span>{/if}</dd></div>{/if}
    <div><dt>Garrison</dt><dd><strong>{num(s.soldiers)}/{num(max)}</strong><span class="small muted">guards ×{guardMult(s).toFixed(2)}</span></dd></div>
    {#if ours}<div><dt>Costs a day</dt><dd><strong>{num(s.soldiers * upkeep)} gold</strong><span class="small muted">treasury {num(treasury)}</span></dd></div>{/if}
  </dl>
  {#if goods}<p class="small goods">In storage: {goods}</p>{/if}
  {#if s.type === 'city' && s.policy}
    <p class="small law">⚖ Laws: toll {s.policy.toll}g · shop tax {pct(s.policy.shop_tax)} · auction tax {pct(s.policy.auction_tax)} · craft tax {pct(s.policy.craft_tax)}{s.policy.open ? '' : ' · closed to outsiders'}{s.governor_name ? ` · governor ${s.governor_name}` : ''}{ours ? ' (your guild pays nothing)' : ''}</p>
  {/if}

  {#if ours}
    <div class="do">
      {#if earns}
        <Why text={words(noCollect)}>{#snippet children(by)}<button class:primary={main && !noCollect} disabled={game.busy || !!noCollect} aria-describedby={by} onclick={() => collect(s.id)}>{waits.gold >= 1 ? __t('Collect {0} gold', [num(waits.gold)]) : waits.ready ? __t('Collect the goods') : __t('Collect')}</button>{/snippet}</Why>
      {/if}
      {#if officer && s.upgrade_cost != null}
        <Why text={words(noLevel, s.upgrade_cost)}>{#snippet children(by)}<button disabled={game.busy || !!noLevel} aria-describedby={by} onclick={doUpgrade}>To level {(s.level ?? 1) + 1} · {num(s.upgrade_cost!)} gold</button>{/snippet}</Why>
      {/if}
    </div>
    {#if officer}
      <div class="garrison small" role="group" aria-label="Soldiers in the garrison">
        <span class="lb">Soldiers<Info label="Soldiers"><p>{num(upkeep)} gold a day each, from the treasury. The first day is paid when you hire them.</p></Info></span>
        <button disabled={game.busy || s.raided_now || s.soldiers <= 0} onclick={() => soldiers(s.soldiers - 1)} aria-label="One soldier less">−</button>
        <!-- v0.30.0: type how many soldiers the garrison should have, or fill it up at once. -->
        <input class="num" type="number" min="0" {max} value={s.soldiers} disabled={game.busy || s.raided_now} aria-label="Soldiers in the garrison" title="Type how many soldiers you want, then press Enter"
          onchange={async (e) => { const el = e.currentTarget; await soldiers(Math.floor(Number(el.value) || 0)); el.value = String(s.soldiers); }} />
        <button disabled={game.busy || !!noHire} onclick={() => soldiers(s.soldiers + 1)} aria-label="One soldier more">+</button>
        <button disabled={game.busy || !!noHire} onclick={() => soldiers(Math.min(fill, s.soldiers + 5))}>+5</button>
        <button disabled={game.busy || !!noHire} title="As many as the garrison holds and the treasury can pay for" onclick={() => soldiers(fill)}>Fill ({num(fill)})</button>
        {#if noHire}<span class="why">{noHire === 'treasury' ? __t('The treasury cannot pay one more soldier: {0} gold for the first day.', [num(upkeep)]) : words(noHire)}</span>{/if}
      </div>
    {/if}
    {#if tracks.length}
      <Fold id="stl-improve" plain title="Improvements" note={done ? __t('{0} made', [done]) : __t('none yet')}>
        {#if officer && !here}<p class="small muted">{words('away', 1)}</p>{/if}
        {#each tracks as [k, tr] (k)}
          {@const cost = s.improve_costs?.[k]}
          {@const off = cost == null ? null : workOff({ here, attack: s.raided_now, treasury, cost })}
          <div class="track">
            <span class="grow"><strong>{tr.name}</strong> {s.upgrades?.[k] ?? 0}<span class="small muted">{tr.blurb} each</span></span>
            {#if cost == null}<span class="small good">finished</span>
            {:else if officer}<Price n={cost} short={off === 'treasury'} /><button disabled={game.busy || !!off} onclick={() => doImprove(k, tr.name)} aria-label="{tr.name} +1">+1</button>{/if}
          </div>
        {/each}
      </Fold>
    {/if}
    {#if canLaw}
      <Fold id="stl-laws" plain title="Set the laws of the city">
        <div class="laws small">
          <label>Road toll (gold per journey into the land) <input type="number" min="0" max="1000" bind:value={law.toll} /></label>
          {#each TAXES as [k, label, top, step] (k)}
            <label>{__t(label)} <input type="number" min="0" max={top} {step} value={Number(law[k]) * 100} oninput={(e) => (law[k] = Number(e.currentTarget.value) / 100)} /></label>
          {/each}
          <label class="chk"><input type="checkbox" bind:checked={law.open} /> Outsiders may trade here</label>
          {#if officer}
            <label>Governor
              <select bind:value={gov}>
                <option value="">(keep)</option>
                {#each guild.mine?.members ?? [] as mm (mm.id)}<option value={mm.id}>{mm.name}</option>{/each}
              </select>
            </label>
          {/if}
          <p class="muted">Higher taxes and tolls bring in more gold but lower the land's stability. Your guild never pays them.</p>
          <div class="row"><button disabled={game.busy} onclick={() => setPolicy(s.id, { ...law }, gov || null)}>Post the laws</button></div>
        </div>
      </Fold>
    {/if}
    {@render children?.()}
    {#if officer}<div class="last"><button class="link small" disabled={game.busy} onclick={tearDown}>Tear it down…</button></div>{/if}
  {:else}
    <Why text={raidOff}>{#snippet children(by)}<button class="raid" disabled={game.busy || !!raidOff} aria-describedby={by} onclick={doRaid}>⚔ Raid</button>{/snippet}</Why>
    {@render children?.()}
  {/if}
</div>

<style>
  .acts { display: grid; grid-template-columns: minmax(0, 1fr); gap: var(--s-2); min-width: 0; }
  .acts p { margin: 0; }
  .nums { display: grid; grid-template-columns: repeat(auto-fit, minmax(6.6rem, 1fr)); gap: var(--s-2); margin: 0; }
  .nums > div { display: grid; align-content: start; padding: var(--s-2); border: 1px solid var(--line); border-radius: var(--r-2); background: var(--panel-2); min-width: 0; }
  dt { font-size: var(--fs-1); color: var(--muted); }
  dd { margin: 0; line-height: 1.3; overflow-wrap: anywhere; font-variant-numeric: tabular-nums; }
  dd > span.muted { display: block; }
  .some { color: var(--accent); }
  .goods { color: #cdbf9c; }
  .law, .warn { color: var(--accent); }
  .do { display: grid; grid-template-columns: repeat(auto-fit, minmax(11rem, 1fr)); gap: var(--s-2); align-items: start; }
  .do :global(.why) { display: flex; align-items: stretch; }
  .do button { min-height: var(--h-3); }
  .garrison { display: flex; flex-wrap: wrap; gap: var(--s-1); align-items: center; }
  .garrison .lb { color: var(--muted); margin-right: var(--s-1); }
  .garrison button { min-width: var(--h-2); min-height: var(--h-2); padding: 0 var(--s-2); font-size: var(--fs-2); }
  .garrison .num { width: 4.4rem; min-height: var(--h-2); padding: 0 var(--s-1); text-align: center; }
  .garrison .why { flex-basis: 100%; color: var(--bad-text); line-height: 1.3; }
  .track { display: flex; gap: var(--s-2) var(--s-3); align-items: center; padding: var(--s-1) 0; border-top: 1px solid var(--line); }
  .track button { min-height: var(--h-2); min-width: 3rem; }
  .grow { flex: 1; min-width: 0; line-height: 1.3; }
  .grow .muted { display: block; }
  .laws { display: grid; gap: var(--s-2); }
  .laws label { display: flex; justify-content: space-between; gap: var(--s-2); align-items: center; }
  .laws input[type='number'] { width: 6rem; }
  .laws .chk { justify-content: flex-start; }
  .last { display: flex; justify-content: flex-end; }
  .last button { color: var(--muted); min-height: var(--h-2); }
  .raid { border-color: var(--bad); color: var(--bad-text); min-height: var(--h-3); }
  @media (max-width: 860px) {
    .garrison button, .garrison .num, .track button, .last button { min-height: var(--h-3); min-width: var(--h-3); }
    .nums { gap: var(--s-1); }
    .do { grid-template-columns: minmax(0, 1fr); }
  }
</style>
