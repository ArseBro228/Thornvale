<script lang="ts">
  // v0.37.2: the shipyard of a port. First the licence, then a ship of any materials: its picture and its numbers change with every choice. Below: the ships that lie here
  // (materials to bring, repairs, new parts, breaking up).
  // v0.43.0: one job at a time: everything else is one line until it is opened, the parts are the lines of a desk (BenchDesk) with one open, and one button is gold.
  import { onMount } from 'svelte';
  import RunBar from './RunBar.svelte';
  import Info from './Info.svelte';
  import BenchDesk from './BenchDesk.svelte';
  import type { BenchStep } from '../lib/benchsteps';
  import { goldShort, heldBy } from '../lib/held';
  import { num } from '../lib/num';
  import Story from './Story.svelte';
  import Why from './Why.svelte';
  import Fold from './Fold.svelte';
  import ShipArt from './ShipArt.svelte';
  import GalleonActs from './GalleonActs.svelte';
  import ShipHead from './ShipHead.svelte';
  import ShipGuns from './ShipGuns.svelte';
  import ShipPart from './ShipPart.svelte';
  import ShipStats from './ShipStats.svelte';
  import { confirm, prompt } from '../lib/ask.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { __t, fmtDur, plural, trObj } from '../lib/i18n/index.svelte';
  import { guild, loadGuild } from '../lib/guild.svelte';
  import { homes, loadHomes } from '../lib/homes.svelte';
  import { PARTS, type Part, type Parts } from '../lib/ships';
  import { beginShip, breakShip, buyLicence, giveShip, loadCatalog, loadShips, openShip, refitShip, renameShip, repairShip, ships, specOf, type Ship } from '../lib/ships.svelte';

  onMount(() => { void loadShips(); void loadCatalog(); void loadHomes(); void loadGuild(); });
  const me = $derived(game.me!);
  const st = $derived(ships.state), cat = $derived(ships.catalog);
  const city = $derived(me.character.location), cityName = $derived(game.zones.find((z) => z.id === city)?.name ?? '');
  const gold = $derived(me.character.gold);
  let now = $state(serverNow());
  $effect(() => { const t = setInterval(() => (now = serverNow()), 1000); return () => clearInterval(t); });
  // When the shipwrights are done, the ship slides down by itself.
  let asked = '';
  $effect(() => {
    const due = st?.ships.find((s) => s.ready_at && new Date(s.ready_at).getTime() <= now)?.ready_at;
    if (due && due !== asked) { asked = due; setTimeout(() => void loadShips(), 1200); }
  });

  const chestHere = $derived(homes.state?.city === city ? (homes.state.home?.goods ?? {}) : {});
  const have = (id: string) => (me.resources?.[id] ?? 0) + (chestHere[id] ?? 0);
  const nameOf = (id: string) => game.resources[id]?.name ?? id;

  const mine = $derived((st?.ships ?? []).filter((s) => s.city === city && s.state !== 'coming'));
  const friends = $derived((st?.here ?? []).filter((s) => s.state === 'building' && s.need));
  const elsewhere = $derived([...(st?.ships ?? []).filter((s) => !mine.includes(s)), ...(st?.galleon && !friends.some((s) => s.id === st.galleon!.id) ? [st.galleon] : [])]);
  const price = $derived(cat?.tune.ship_licence ?? 25000), max = $derived(cat?.tune.ship_max ?? 3);

  // ---- a new ship ----
  let hullId = $state('skiff'), buildId = $state('even'), at = $state<string | null>('hull');
  let parts = $state<Parts>({ plank: 'plank_1', ingot: 'ingot_1', leather: 'leather_1', cutgem: 'cutgem_1', herb: 'herb_1' });
  const NAMES: string[] = trObj(['Second Breakfast', 'Not My Fault', 'Wet Socks', 'The Late Captain', 'Borrowed Time', 'Salt and Regret', 'Grandmother\'s Advice', 'The Leaky Promise', 'Almost There', 'Polite Threat',
    'The Humble Brag', 'Fish Were Harmed', 'Herring Aid', 'The Unpaid Debt', 'Good Enough', 'Last Clean Shirt', 'Quiet Please', 'The Other Boat']);
  let name = $state(NAMES[Math.floor(serverNow() / 1000) % NAMES.length]);
  const suggest = () => (name = NAMES[(NAMES.indexOf(name) + 1) % NAMES.length]);
  const hull = $derived(cat?.hulls.find((h) => h.id === hullId) ?? cat?.hulls[0]);
  const spec = $derived(specOf(hullId, buildId, parts));
  const skilled = $derived((st?.sail.level ?? 0) >= (hull?.skill ?? 0));
  const owned = $derived((st?.ships ?? []).filter((s) => !s.guild).length);
  /** v0.38.8: a galleon is built with the money of the guild, by an officer or the leader. */
  const forGuild = $derived(hull?.id === 'galleon'), chest = $derived(guild.mine?.guild?.treasury ?? 0);
  const afloat = $derived(!!st?.galleon || (st?.ships ?? []).some((s) => s.guild) || !!st?.on?.guild);
  const purse = $derived(forGuild ? chest : gold);
  const why = $derived(
    !st?.licence ? __t('You need the licence first.')
    : !hull?.open ? __t('The shipwrights do not build these yet.')
    : !skilled ? __t('It takes Sailing {0}, and yours is {1}.', [hull.skill, st.sail.level])
    : forGuild && !guild.mine?.guild ? __t('Only a guild can build one, and you are in none.')
    : forGuild && guild.mine?.rank === 'member' ? __t('An officer or the leader of your guild lays its keel.')
    : forGuild && afloat ? __t('Your guild has a galleon already.')
    : forGuild && chest < hull.gold ? __t('There are {0} gold in the treasury of your guild.', [chest.toLocaleString()])
    : !forGuild && owned >= max ? __t('You own {0} ships, and that is as many as one captain can. Break one up first.', [owned])
    : !forGuild && gold < hull.gold ? __t('You have {0} gold.', [gold.toLocaleString()])
    : name.trim().length < 3 ? __t('Give it a name first.') : null,
  );
  async function begin() {
    if (!hull || !(await confirm(forGuild ? __t('Pay {0} gold from the treasury of the guild and let the shipwrights lay the keel of {1}? Everybody in the guild can bring the materials.', [hull.gold.toLocaleString(), name.trim()]) : __t('Pay {0} gold and let the shipwrights lay the keel of {1}? The materials can follow bit by bit.', [hull.gold.toLocaleString(), name.trim()])))) return;
    await beginShip(name.trim(), hullId, buildId, { ...parts });
    if (forGuild) void loadGuild();
  }
  async function licence() {
    if (await confirm(__t('Pay {0} gold for the licence? You need it only once, and it is good in every port.', [price.toLocaleString()]))) void buyLicence();
  }

  // ---- the ships here ----
  let refit = $state<{ ship: number; part: Part; res: string } | null>(null);
  const refitting = (s: Ship) => (refit?.ship === s.id ? refit : null);
  const hullOf = (s: Ship) => cat!.hulls.find((h) => h.id === s.hull)!;
  const hiddenOf = (b: string) => cat?.builds.find((x) => x.id === b)?.hidden ?? 0;
  const back = (s: Ship, p: Part) => Math.floor(hullOf(s)[p] / 2);
  async function doRefit(s: Ship) {
    if (!refit) return;
    const r = refit;
    if (await confirm(__t('Change this part of {0}? You get {1} × {2} back.', [s.name, back(s, r.part), nameOf(s.parts[r.part])]))) { await refitShip(s.id, r.part, r.res); refit = null; }
  }
  /** What is open of the parts of an old ship. */
  let refitAt = $state<string | null>(null);
  const PART_NAME = $derived<Record<Part, string>>({ plank: __t('Planks'), ingot: __t('Fittings'), leather: __t('Sails'), cutgem: __t('Figurehead'), herb: __t('Paint') });
  const partStep = (h: { [k in Part]: number }, ps: Parts, p: Part): BenchStep => ({ id: p, label: PART_NAME[p], value: nameOf(ps[p]), right: `${num(have(ps[p]))} / ${h[p]}`, tone: have(ps[p]) >= h[p] ? 'good' : 'bad' });
  /** How many of the five materials are there already: each of them stands in the line of its part. */
  const ready = $derived(hull ? PARTS.filter((p) => have(parts[p]) >= hull[p]).length : 0);
  const newSteps = $derived<BenchStep[]>(!hull ? [] : [
    { id: 'hull', label: __t('Hull'), value: hull.name, sub: hull.skill ? `${__t('Sailing')} ${hull.skill}` : __t('for beginners') },
    { id: 'build', label: __t('Shape'), value: cat?.builds.find((b) => b.id === buildId)?.name ?? '' },
    ...PARTS.map((p) => partStep(hull, parts, p)),
    { id: 'name', label: __t('Name'), value: name },
  ]);
  /** What the refit does without a price: the reason under its button. */
  const refitWhy = (s: Ship, p: Part, res: string, cost: number) => (res === s.parts[p] ? __t('Pick another material for a part first.') : have(res) < hullOf(s)[p] ? __t('{0} more {1} needed.', [hullOf(s)[p] - have(res), nameOf(res)]) : goldShort(cost));
  const bringable = (s: Ship) => Object.keys(s.need ?? {}).some((k) => (s.have?.[k] ?? 0) > 0);
  const repairWhy = (s: Ship) => {
    if (!s.repair) return null;
    const lack = Object.entries(s.repair.mats).find(([k, n]) => have(k) < n);
    return lack ? __t('{0} more {1} needed.', [lack[1] - have(lack[0]), nameOf(lack[0])]) : goldShort(s.repair.gold);
  };
  /** The one gold button: the licence, then materials for a ship on the slipway, then a repair, then a new keel. Casting guns and changing a part are opened on purpose and stay plain. */
  const job = $derived.by(() => {
    if (!st) return '';
    if (!st.licence) return 'licence';
    const a = [...mine, ...friends].find(bringable);
    if (a) return `bring-${a.id}`;
    const b = mine.find((s) => s.repair && !repairWhy(s));
    return b ? `repair-${b.id}` : 'new';
  });
  const gunsNote = (s: Ship) => (s.guns ? gunsText(s) : __t('none yet, {0} ingots for all of them', [Math.ceil(hullOf(s).guns * (cat?.tune.ship_gun_bars ?? 3))]));
  const gunsText = (s: Ship) => (s.guns ? `${s.guns.n} × ${cat?.guns.find((g) => g.id === s.guns!.kind)?.name ?? ''}, ${nameOf(s.guns.metal)}` : __t('none yet'));
  async function rename(s: Ship) {
    const n = await prompt(__t('A new name for {0}?', [s.name]), s.name);
    if (n && n.trim() !== s.name) void renameShip(s.id, n.trim());
  }
  async function scrap(s: Ship) {
    const early = s.state === 'building';
    if (await confirm(s.guild ? (early ? __t('Give up {0}? The materials and half of the gold go back to the guild.', [s.name]) : __t('Break up {0} for good? Half of her materials go into the store of the guild, the gold does not come back.', [s.name])) : early ? __t('Give up {0}? You get back every material you brought and half of the gold.', [s.name]) : __t('Break up {0} for good? Half of its materials come back, the gold does not.', [s.name]), { yes: 'Break up', danger: true })) void breakShip(s.id);
  }
  const OPEN: { id: Ship['open_to']; label: string }[] = $derived([{ id: 'none', label: __t('nobody') }, { id: 'friends', label: __t('friends, party and guild') }, { id: 'all', label: __t('everybody') }]);
</script>

{#snippet materials(s: Ship)}
  {@const h = hullOf(s)}
  <div class="mats">
    {#each PARTS as p (p)}
      {@const id = s.parts[p]}
      {@const miss = s.need?.[id] ?? 0}
      {@const got = s.have?.[id] ?? 0}
      <div class="mat small">
        <span>{nameOf(id)}</span>
        <span class="bar thin"><span style="width:{((h[p] - miss) / h[p]) * 100}%"></span></span>
        <span class="nums" class:good={!miss}>{h[p] - miss}/{h[p]}</span>
        <span class="nums muted">{#if miss}you have <span class:good={got >= miss} class:bad={!got}>{got.toLocaleString()}</span>{:else}✓{/if}</span>
      </div>
    {/each}
  </div>
  <div class="row bring"><Why text={bringable(s) ? null : __t('You have none of these with you.')}>{#snippet children(by)}<button class:primary={job === `bring-${s.id}`} disabled={game.busy || !bringable(s)} aria-describedby={by} onclick={() => void giveShip(s)}>Bring what I have</button>{/snippet}</Why>
    <span class="small muted">When the last piece is here, the work takes {fmtDur(h.secs)}.</span></div>
{/snippet}

<div class="yard stack">
{#if !st || !cat || !hull || !spec}
  <div class="panel"><p class="muted small">Bera puts down her hammer…</p></div>
{:else}
  {#if !st.licence}
    <div class="panel stack">
      <h3>The shipwright's licence<Info><p>No shipyard works for somebody without the licence. You buy it once, and it is good in every port of the world, for as many ships as you like (you can own {max} at a time).</p></Info></h3>
      <Story>“Anybody can drown. To do it in a ship of your own, you need a paper.”</Story>
      <Why text={gold < price ? __t('You have {0}.', [gold.toLocaleString()]) : null}>{#snippet children(by)}<button class:primary={job === 'licence'} disabled={game.busy || gold < price} aria-describedby={by} onclick={licence}>Buy the licence for {price.toLocaleString()} gold</button>{/snippet}</Why>
    </div>
  {/if}

  {#each mine as s (s.id)}
    {@const r = refitting(s)}
    <div class="panel stack">
      <ShipHead ship={s} {now} />
      <GalleonActs ship={s} />
      {#if s.need}
        {@render materials(s)}
        <div class="row small"><span class="muted">Your house in this city counts too, and friends can bring some.</span><button class="link small" disabled={game.busy} onclick={() => void scrap(s)}>Give it up</button></div>
      {:else if s.state === 'building' && s.ready_at}
        {@const end = Date.parse(s.ready_at)}
        <RunBar from={end - hullOf(s).secs * 1000} to={end} tone="good" />
      {:else}
        <div class="row small bring">
          {#if s.repair}
            {@const off = repairWhy(s)}
            <Why text={off}>{#snippet children(by)}<button class:primary={job === `repair-${s.id}`} disabled={game.busy || !!off} aria-describedby={by} onclick={() => void repairShip(s.id)}>Repair the hull</button>{/snippet}</Why>
            <span><span class:bad={gold < s.repair.gold}>{s.repair.gold.toLocaleString()} gold</span>{#each Object.entries(s.repair.mats) as [k, n] (k)}{#if n > 0}, <span class:bad={have(k) < n}>{n} × {nameOf(k)}</span> <span class="muted">({have(k).toLocaleString()})</span>{/if}{/each}</span>
          {:else}<span class="good">The hull is whole.</span>{/if}
        </div>
        <Fold id="ship-guns" plain title="Guns" note={gunsNote(s)}><ShipGuns ship={s} hull={hullOf(s)} {have} {gold} /></Fold>
        <Fold id="ship-refit" plain title="Change a part">
          {@const pick = r ?? { ship: s.id, part: 'plank' as Part, res: s.parts.plank }}
          {@const h = hullOf(s)}
          {@const price_ = Math.ceil(h.gold * (cat.tune.ship_refit ?? 0.1))}
          {@const now_ = { ...s.parts, [pick.part]: pick.res }}
          {@const next = specOf(s.hull, s.build, now_)}
          {@const why = refitWhy(s, pick.part, pick.res, price_)}
          <div class="desk">
          <BenchDesk steps={PARTS.map((p) => (p === pick.part && pick.res !== s.parts[p] ? { ...partStep(h, now_, p), sub: __t('instead of {0}', [nameOf(s.parts[p])]) } : { id: p, label: PART_NAME[p], value: nameOf(s.parts[p]) }))} bind:open={refitAt}>
            {#snippet art()}<ShipArt hull={s.hull} build={s.build} parts={now_} width={132} />{/snippet}
            {#snippet about()}<h4>{s.name}</h4><span class="small muted">Half of the old part comes back.</span>{#if next}<div class="numbers"><ShipStats spec={next} was={pick.res === s.parts[pick.part] ? null : s.spec} /></div>{/if}{/snippet}
            {#snippet cost()}<div class="cost small"><span class:bad={gold < price_} class:good={gold >= price_}>{num(price_)} gold</span>{#if pick.res !== s.parts[pick.part]}<span class:bad={have(pick.res) < h[pick.part]} class:good={have(pick.res) >= h[pick.part]}>{h[pick.part]} × {nameOf(pick.res)} <span class="muted">({num(have(pick.res))})</span></span>{/if}</div>{/snippet}
            {#snippet make()}<Why text={why}>{#snippet children(by)}<button disabled={game.busy || !!why} aria-describedby={by} onclick={() => void doRefit(s)}>Change it</button>{/snippet}</Why>{/snippet}
            {#snippet body(id: string)}<ShipPart hull={h} parts={id === pick.part ? now_ : s.parts} part={id as Part} {have} onpick={(res) => (refit = { ship: s.id, part: id as Part, res })} />{/snippet}
          </BenchDesk>
          </div>
        </Fold>
        <Fold id="ship-more" plain title="Everything about it">
          <div class="stack">
            <ShipStats spec={s.spec} guns={gunsText(s)} hidden={hiddenOf(s.build)} />
            <ul class="does small">{#each PARTS as p (p)}{@const t = cat.natures.find((q) => q.id === s.parts[p])}<li><strong>{t?.name}</strong> <span class="muted">{t?.word}{t?.does ? '.' : ''}</span> {t?.does}</li>{/each}</ul>
            {#if s.guild}<p class="small muted">{__t('Everybody in the guild may come aboard and bring things, and nobody else.')}</p>{:else}<label class="small">Who may come aboard and bring things: <select value={s.open_to} onchange={(e) => void openShip(s.id, e.currentTarget.value as Ship['open_to'])}>{#each OPEN as o (o.id)}<option value={o.id}>{o.label}</option>{/each}</select></label>{/if}
            <div class="row"><button disabled={game.busy} onclick={() => void rename(s)}>Rename</button><button disabled={game.busy} onclick={() => void scrap(s)}>Break it up</button></div>
          </div>
        </Fold>
      {/if}
    </div>
  {/each}

  {#each friends as s (s.id)}
    <div class="panel stack"><ShipHead ship={s} {now} /><GalleonActs ship={s} />{@render materials(s)}</div>
  {/each}

  <Fold id="ship-new" title="Build a new ship" note={__t('{0} of {1}', [owned, max])} start={!owned}>
    <div class="desk">
      <BenchDesk steps={newSteps} bind:open={at}>
        {#snippet art()}<div class="scene"><ShipArt hull={hullId} build={buildId} {parts} width={160} /></div>{/snippet}
        {#snippet about()}<h4>{name.trim() || '…'}</h4><span class="small muted">{cat.builds.find((b) => b.id === buildId)?.name} · {hull.name}</span><div class="numbers"><ShipStats {spec} guns={hull.guns ? __t('room for {0}', [hull.guns]) : null} hidden={hiddenOf(buildId)} /></div>{/snippet}
        {#snippet cost()}
          <div class="cost small">
            <span class:bad={purse < hull.gold} class:good={purse >= hull.gold}>{num(hull.gold)} gold{#if forGuild}{' '}<span class="muted">{__t('from the treasury of the guild')}</span>{/if}</span>
            <span class="muted">{fmtDur(hull.secs)} of work</span>
            <span class:good={ready === PARTS.length} class:muted={ready < PARTS.length}>Materials with you: {ready} of {PARTS.length}</span>
            <Info>The gold is paid now. The materials can follow in as many trips as you like, also from your house in this city, and friends can bring some too. The work begins when the last piece is here.</Info>
          </div>
        {/snippet}
        {#snippet make()}<Why text={why ?? heldBy()}>{#snippet children(by)}<button class:primary={job === 'new' && !why} disabled={game.busy || !!why || !!heldBy()} aria-describedby={by} onclick={() => void begin()}>Lay the keel in {cityName}</button>{/snippet}</Why>{/snippet}
        {#snippet body(id: string)}
          {#if id === 'hull'}
            <div class="picks" role="group" aria-label="Hull">
              {#each cat.hulls.filter((h) => h.open) as h (h.id)}
                <button class:on={hullId === h.id} aria-pressed={hullId === h.id} onclick={() => (hullId = h.id)} class:dim={st.sail.level < h.skill}><strong>{h.name}</strong><span class="small" class:bad={st.sail.level < h.skill} class:muted={st.sail.level >= h.skill}>{h.skill ? `Sailing ${h.skill}` : 'for beginners'}</span></button>
              {/each}
            </div>
            {#if cat.hulls.some((h) => !h.open)}<p class="small muted">Still on the drawing board: {cat.hulls.filter((h) => !h.open).map((h) => h.name).join(', ')}.</p>{/if}
            <p class="small muted">{hull.blurb}</p>
            {#if forGuild}<p class="small">{__t('A guild has one galleon. An officer or the leader pays from the treasury, everybody brings materials, and she belongs to the guild. Whoever has the helm chooses the way, up to eight heroes sail along, and what is in the hold can go into the store of the guild in any port.')}</p>{/if}
          {:else if id === 'build'}
            <div class="picks builds" role="group" aria-label="Build">
              {#each cat.builds as b (b.id)}<button class:on={buildId === b.id} aria-pressed={buildId === b.id} onclick={() => (buildId = b.id)}><strong>{b.name}</strong></button>{/each}
            </div>
            <p class="small">{cat.builds.find((b) => b.id === buildId)?.blurb}</p>
          {:else if id === 'name'}
            <div class="row naming"><input type="text" bind:value={name} maxlength="24" aria-label="Name of the ship" placeholder="Name of the ship" /><button onclick={suggest}>Another name</button></div>
          {:else}<ShipPart {hull} {parts} part={id as Part} {have} onpick={(res) => (parts = { ...parts, [id]: res })} />{/if}
        {/snippet}
      </BenchDesk>
    </div>
  </Fold>

  {#if elsewhere.length}
    <div class="panel stack"><h3>Your other ships</h3>{#each elsewhere as s (s.id)}<ShipHead ship={s} {now} width={76} /><GalleonActs ship={s} />{/each}</div>
  {/if}
  <p class="small muted">Sailing {st.sail.level}{#if st.sail.miles}{' · '}{plural(Math.round(st.sail.miles), 'mile', 'miles')} at sea{/if}{#if st.sail.fights}{' · '}{plural(st.sail.wins, 'battle', 'battles')} won of {st.sail.fights}{/if}. It grows with every mile under sail, faster in rough water and storms, and with every battle.</p>
{/if}
</div>

<style>
  .yard { container-type: inline-size; min-width: 0; }
  .scene { display: grid; place-items: center; border-radius: var(--r-2); overflow: hidden; background: linear-gradient(#7f9f9e, #d9c296 86%, #24525b 86%); }
  .picks { display: flex; flex-wrap: wrap; gap: 0.4rem; }
  .picks button { flex: 1 1 5rem; display: grid; justify-items: center; padding: 0.35rem 0.5rem; }
  .builds button { flex-basis: 3.7rem; padding-inline: 0.2rem; }
  .picks button.on { border-color: var(--accent); background: var(--chosen); }
  .picks .dim { border-style: dashed; }
  .picks .dim strong { color: var(--muted); }
  .bring { align-items: flex-start; }
  .bring > span { align-self: center; }
  .bad { color: var(--bad-text); }
  /* A ship is wider than a sword: on this desk the drawing has a line of its own above the name. */
  .desk :global(.piece) { grid-template-columns: minmax(0, 1fr); justify-items: center; text-align: center; }
  .desk :global(.pic) { width: 100%; background: none; }
  .desk :global(.pic svg) { width: auto; max-width: 160px; height: auto; margin: 0 auto; }
  .desk :global(.about) { justify-items: center; width: 100%; }
  /* The numbers belong to the ship above, not to the button: in a low window the button covers their last lines and never the drawing. */
  .numbers { width: 100%; text-align: left; padding: var(--s-1) var(--s-1) 0; }
  .desk :global(.make .why button) { min-height: var(--h-3); }
  .desk :global(.lb) { width: 6rem; }
  .desk :global(.sh .v) { white-space: normal; overflow-wrap: break-word; }
  /* Narrow: what is chosen gets a line of its own, so that no name of a material is cut, also with the Biggest text. */
  @container (max-width: 599.9px) {
    .desk :global(.sh) { display: grid; grid-template-columns: auto minmax(0, 1fr) auto auto; gap: 0 0.6rem; align-content: center; }
    .desk :global(.sh .no) { grid-area: 1 / 1; }
    .desk :global(.sh .lb) { grid-area: 1 / 2; width: auto; }
    .desk :global(.sh .r) { grid-area: 1 / 3; max-width: none; }
    .desk :global(.sh .ni) { grid-area: 1 / 4; }
    .desk :global(.sh .v) { grid-area: 2 / 2 / 3 / 5; }
  }
  .naming button { min-height: var(--h-3); }
  .yard p, .yard :global(.tale) { margin: 0; }
  .cost { display: flex; flex-wrap: wrap; gap: 0.2rem 0.8rem; align-items: center; }
  .mats { display: grid; gap: 0.3rem; }
  .mat { display: grid; grid-template-columns: minmax(6rem, 1.2fr) 1fr auto 6.5rem; gap: 0.6rem; align-items: center; }
  .mat .nums:last-child { text-align: right; }
  .bar.thin { height: 6px; display: block; }
  .bar.thin span { display: block; height: 100%; background: var(--accent); }
  .nums { font-variant-numeric: tabular-nums; white-space: nowrap; }
  .does { margin: 0; padding-left: 1.1rem; display: grid; gap: 0.15rem; }
  .row input[type='text'] { flex: 1 1 9rem; min-width: 0; }
  @container (max-width: 26rem) {
    .mat { grid-template-columns: 1fr auto 6rem; }
    .mat .bar { display: none; }
  }
</style>
