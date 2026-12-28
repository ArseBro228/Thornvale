<script lang="ts">
  // v0.37.0: the rooms of a house: which ones there are, what they do, the beds of the Garden, the wall of the Trophy hall, and the next level of each.
  import { store } from '../lib/store';
  import { tabKeys } from '../lib/tabkeys';
  import RunBar from './RunBar.svelte';
  import Fold from './Fold.svelte';
  import Story from './Story.svelte';
  import Info from './Info.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import PlaceIcon from './PlaceIcon.svelte';
  import Why from './Why.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { game, serverNow, toast } from '../lib/game.svelte';
  import { __t, fmtDur, plural } from '../lib/i18n/index.svelte';
  import { num } from '../lib/num';
  import { buildRoom, hangTrophies, harvest, loadBosses, loadHomes, pct, plantBeds, removeRoom, secsTo, unhangTrophy, type Boss, type HomesState, type RoomInfo, type RoomKind } from '../lib/homes.svelte';
  import { goldShort, heldBy } from '../lib/held';
  import { RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  import { profLevel, tierName } from '../lib/types';

  /** `main`: the gold button may stand here. It does not while the bed above is what comes first. */
  let { st, main = true }: { st: HomesState; main?: boolean } = $props();
  const me = $derived(game.me!);
  const home = $derived(st.home!);
  const more = $derived(home.more);
  let now = $state(serverNow());
  $effect(() => { const t = setInterval(() => (now = serverNow()), 1000); return () => clearInterval(t); });

  const roomOf = (k: RoomKind) => more.rooms.find((r) => r.kind === k) ?? null;
  const space = $derived(Math.min(st.sizes[home.size - 1].rooms, st.rooms.length));
  const saved = store.get('tv-home-room');
  let picked = $state<string | null>(saved);
  function pick(k: RoomKind) { picked = k; store.set('tv-home-room', k); }
  const cur = $derived<RoomInfo>(st.rooms.find((r) => r.kind === picked) ?? st.rooms.find((r) => roomOf(r.kind)) ?? st.rooms[0]);
  const mine = $derived(roomOf(cur.kind));
  const level = $derived(mine?.level ?? 0);
  const has = $derived(level ? cur.levels[level - 1] : null);
  const left = $derived(secsTo(mine?.ready_at, now));
  const next = $derived(cur.levels[level + (left > 0 ? 1 : 0)] ?? null);

  // One pair of hands: they work on the house or on one room.
  const working = $derived(secsTo(home.ready_at, now) > 0 || more.rooms.some((r) => secsTo(r.ready_at, now) > 0));
  let asked = '';
  $effect(() => {
    const done = more.rooms.find((r) => r.ready_at && secsTo(r.ready_at, now) === 0)?.ready_at;
    if (done && asked !== done) { asked = done; setTimeout(() => void loadHomes(), 1200); }
  });

  /** What a level of a room does, in words. */
  function does(k: RoomKind, fx: Record<string, number>): string[] {
    if (k === 'cellar') return [__t('The chest holds {0} more items and {1} more units of materials', [fx.items, fx.goods.toLocaleString()])];
    if (k === 'kitchen') return [__t('Cooking at home: +{0} quality bonus', [pct(fx.q)]), __t('{0} fewer pots burn', [pct(fx.burn)]), __t('Work {0} faster', [pct(fx.speed)])];
    if (k === 'garden') return [plural(fx.beds, 'bed', 'beds'), __t('Plants up to {0}', [tierName(fx.tier)]), __t('Each bed gives {0}', [fx.units])];
    if (k === 'study') return [__t('While you are Rested: +{0} XP from gathering and crafting', [pct(fx.work)])];
    if (k === 'guests') return [plural(fx.guests, 'guest a day', 'guests a day'), __t('A night here gives them full health and mana, and +{0} XP while Rested', [pct(fx.rest)])];
    return [plural(fx.places, 'hook', 'hooks'), __t('Each trophy: +{0} XP from fights while you are Rested', [pct(st.trophy_xp)])];
  }
  const have = (id: string) => (me.resources?.[id] ?? 0) + (home.goods[id] ?? 0);
  const why = $derived.by(() => {
    if (!next) return '';
    if (next.size > home.size) return __t('It needs a bigger house: {0}.', [st.sizes[next.size - 1]?.name ?? '']);
    if (!mine && more.rooms.length >= space) return __t('There is no space for another room. A bigger house has more, or take a room out.');
    return '';
  });
  const canPay = $derived(!!next && me.character.gold >= next.gold && Object.entries(next.mats).every(([id, n]) => have(id) >= n));
  const noBuild = $derived(!next ? null : working ? __t('The builders are busy.') : goldShort(next.gold) ?? (canPay ? null : __t('Something is missing: it stands in red.')));
  async function build() {
    if (next && (await confirm(__t('Pay {0} gold and the materials, and let the builders start? It takes {1}.', [next.gold.toLocaleString(), fmtDur(next.secs)])))) void buildRoom(cur.kind);
  }
  const back = $derived(Math.floor((mine?.paid ?? 0) * st.refund));
  async function remove() {
    const t = cur.kind === 'garden' && more.beds.length ? __t('Take this room out? You get {0} gold back. What grows in the garden is lost.', [back.toLocaleString()]) : __t('Take this room out? You get {0} gold back.', [back.toLocaleString()]);
    if (await confirm(t, { yes: 'Tear down', danger: true })) void removeRoom(cur.kind);
  }

  // ---- the Garden ----
  const beds = $derived(cur.kind === 'garden' && has ? Array.from({ length: has.fx.beds }, (_, i) => more.beds.find((b) => b.bed === i + 1) ?? null) : []);
  const ripe = $derived(more.beds.filter((b) => secsTo(b.ready_at, now) === 0));
  const free = $derived(beds.filter((b) => !b).length);
  const herb = $derived(profLevel(me.profs?.herbalism));
  const seeds = $derived((more.plants ?? []).filter((p) => (game.resources[p.id]?.tier ?? 99) <= (has?.fx.tier ?? 0) && p.need <= herb && have(p.id) > 0));
  let seed = $state('');
  const plant = $derived(seeds.find((p) => p.id === seed) ?? seeds[0] ?? null);
  const many = $derived(plant ? Math.min(free, have(plant.id)) : 0);
  async function pickAll(again: boolean) {
    const r = await harvest(again);
    if (r) toast(__t('Picked: {0}.', [Object.entries(r.got).map(([id, n]) => `${n} × ${game.resources[id]?.name ?? id}`).join(', ')]));
  }

  // ---- the Trophy hall ----
  let bosses = $state.raw<Boss[] | null>(null);
  $effect(() => { if (cur.kind === 'trophies' && has && !bosses) void loadBosses().then((b) => (bosses = b)); });
  const others = $derived((bosses ?? []).filter((b) => !more.trophies.some((t) => t.id === b.id)));
  let boss = $state('');
  const theBoss = $derived(others.find((b) => b.id === boss) ?? others[0] ?? null);
  const hooks = $derived(cur.kind === 'trophies' && has ? has.fx.places - more.trophies.length : 0);
  const busy = $derived(game.busy || !!me.character.action);
</script>

<div class="rooms stack">
  <div class="spread small"><span>Rooms <strong>{more.rooms.length}/{space}</strong><Info><p>A bigger house has space for more rooms: {st.sizes.map((z) => Math.min(z.rooms, st.rooms.length)).join(', ')} from the cottage to the great house.</p><p>The builders do one thing at a time: the house or one of its rooms. A room can be used while it is improved.</p><p>If you take a room out, half of the gold you put into it comes back.</p></Info></span></div>
  <div class="two stack">
  <div class="kinds" role="tablist" aria-label="Rooms" use:tabKeys>
    {#each st.rooms as k (k.kind)}
      {@const r = roomOf(k.kind)}
      {@const l = secsTo(r?.ready_at, now)}
      <button role="tab" class="kind" class:on={cur.kind === k.kind} class:lit={!!r?.level} aria-selected={cur.kind === k.kind} onclick={() => pick(k.kind)}>
        <PlaceIcon name={k.kind} size={26} />
        <span class="kt"><strong>{k.name}</strong>
          <span class="small {r?.level ? 'good' : 'muted'}">{l > 0 ? __t('ready in {0}', [fmtDur(l)]) : k.kind === 'garden' && ripe.length ? __t('ripe') : r ? __t('level {0}', [r.level]) : __t('not built')}</span></span>
      </button>
    {/each}
  </div>

  <div class="deal stack">
    <div class="spread">
      <strong class="big">{cur.name}</strong>
      <span class="pips" title="Level {level} of {cur.levels.length}" aria-label="Level {level} of {cur.levels.length}">{#each cur.levels as x (x.level)}<i class:f={x.level <= level}></i>{/each}</span>
    </div>
    <Story small>{cur.blurb}</Story>
    {#if has}<div class="facts small">{#each does(cur.kind, has.fx) as t}<span>{t}</span>{/each}</div>{/if}

    {#if has && cur.kind === 'kitchen'}
      <div class="row"><Why text={heldBy()}>{#snippet children(by)}<button class:primary={main} disabled={!!me.character.action} aria-describedby={by} onclick={() => { game.cookTab = 'cook'; game.cookOpen = true; }}>Cook</button>{/snippet}</Why><span class="small muted">The bonus counts for every pot you start here, on Home Street.</span></div>
    {:else if has && cur.kind === 'garden'}
      <div class="beds">
        {#each beds as b, i (i)}
          {@const r = b ? game.resources[b.id] : null}
          {@const l = b ? secsTo(b.ready_at, now) : 0}
          <div class="bed small" class:ripe={b && l === 0} class:free={!b}>
            {#if b && r}
              <ItemIcon kind={RESOURCE_GLYPH[r.kind] ?? 'herb'} tint={RESOURCE_TINT[r.kind]} size={24} />
              <span class="bt"><span>{r.name}</span>{#if l > 0}<span class="muted">{fmtDur(Math.ceil(l / 60) * 60)}</span>{:else}<span class="good">ripe: {b.qty}</span>{/if}</span>
            {:else}<span class="muted">empty bed</span>{/if}
          </div>
        {/each}
      </div>
      {#if ripe.length}
        <div class="row"><button class:primary={main} disabled={busy} onclick={() => void pickAll(true)}>Pick and plant again</button><button disabled={busy} onclick={() => void pickAll(false)}>Pick</button></div>
      {/if}
      {#if free}
        {#if plant}
          <div class="row plant">
            <select value={plant.id} onchange={(e) => (seed = e.currentTarget.value)} aria-label="What to plant">
              {#each seeds as p (p.id)}<option value={p.id}>{game.resources[p.id]?.name} ({have(p.id).toLocaleString()}), {fmtDur(p.secs)}</option>{/each}
            </select>
            <button class:primary={main && !ripe.length} disabled={busy} onclick={() => void plantBeds(plant.id, many)}>{many > 1 ? __t('Plant {0} beds', [many]) : __t('Plant')}</button>
          </div>
        {:else}
          <p class="small muted note">To plant a bed you need one of the plant: a herb, or a vegetable or grain from the Grocer. Your Herbalism ({herb}) says which ones you can grow.</p>
        {/if}
      {/if}
      {#if free || ripe.length}<p class="small muted note">Every bed takes one plant and gives {has.fx.units}. The harvest goes into your Resource Bag, then into the chest, and teaches Herbalism.</p>{/if}
    {:else if has && cur.kind === 'trophies'}
      {#if more.trophies.length}
        <div class="wall">
          {#each more.trophies as t (t.id)}
            <div class="line small"><PlaceIcon name="trophies" size={24} /><span class="grow">{t.name} <span class="muted">Lv {t.level} · {plural(t.kills, 'win', 'wins')}</span></span><button class="small" disabled={busy} title="Take it off the wall" aria-label="Take it off the wall" onclick={() => void unhangTrophy(t.id)}>×</button></div>
          {/each}
        </div>
      {/if}
      {#if hooks > 0}
        {#if theBoss}
          <div class="row plant">
            <select value={theBoss.id} onchange={(e) => (boss = e.currentTarget.value)} aria-label="Which boss">
              {#each others as b (b.id)}<option value={b.id}>{b.name}, Lv {b.level}</option>{/each}
            </select>
            <button disabled={busy} onclick={() => void hangTrophies([theBoss.id])}>Hang</button>
            <button class:primary={main} disabled={busy} onclick={() => void hangTrophies(null)}>Hang the strongest</button>
          </div>
        {:else if bosses}<p class="small muted note">{more.trophies.length ? 'You have no other boss to hang here. Beat more of them.' : 'You have not beaten a boss yet. Every one you beat can hang here.'}</p>{/if}
        <p class="small muted note">{plural(hooks, 'free hook', 'free hooks')}. The trophies count from your next sleep.</p>
      {/if}
    {:else if has && cur.kind === 'study'}
      <p class="small muted note">It counts from your next sleep in this house.</p>
    {:else if has && cur.kind === 'guests'}
      <p class="small muted note">Who may come in is set under Guests. Every guest who slept here in the last 30 days makes the house finer.</p>
    {/if}

    {#if left > 0}
      {@const z = cur.levels[level]}
      <div class="small">The builders are at work: level {level + 1} in {fmtDur(left)}.</div>
      {@const end = Date.parse(mine!.ready_at!)}
      <RunBar from={end - (z?.secs ?? 1) * 1000} to={end} tone="good" />
    {:else if next}
      <div class="next stack" class:first={!has}>
        <div class="facts small"><strong>Level {next.level}</strong>{#each does(cur.kind, next.fx) as t}<span>{t}</span>{/each}</div>
        {#if why}<p class="small bad note">{why}</p>
        {:else}
          <div class="cost small">
            <span class:bad={me.character.gold < next.gold} class:good={me.character.gold >= next.gold}>{next.gold.toLocaleString()} gold</span>
            {#each Object.entries(next.mats) as [id, n] (id)}<span class:bad={have(id) < n} class:good={have(id) >= n}>{n} × {game.resources[id]?.name ?? id} <span class="muted">({have(id).toLocaleString()})</span></span>{/each}
            <span class="muted">{fmtDur(next.secs)}</span>
          </div>
          <Why text={noBuild}>{#snippet children(by)}<button class:primary={main && !has} disabled={busy || !canPay || working} aria-describedby={by} onclick={build}>{has ? __t('Improve') : __t('Build')}</button>{/snippet}</Why>
        {/if}
      </div>
    {/if}
    {#if mine && !working}
      <Fold id="home-room-out" plain title="Take this room out" note={__t('{0} gold', [num(back)])}>
        <div class="row small"><button disabled={busy} onclick={remove}>Take it out for {back.toLocaleString()} gold</button><span class="muted">Half of the gold you put into it. It makes space for another room.</span></div>
      </Fold>
    {/if}
  </div>
  </div>
</div>

<style>
  /* The panel is narrow on a PC too, so the layout follows its own width (.homes is the container). */
  .rooms { --gap: 0.6rem; }
  .kinds { display: grid; grid-template-columns: repeat(auto-fill, minmax(10rem, 1fr)); gap: 0.45rem; }
  .kind { display: flex; align-items: center; gap: 0.5rem; text-align: left; padding: 0.45rem 0.55rem; border-radius: 10px; min-width: 0; }
  .kind :global(svg) { opacity: 0.5; }
  .kind.lit :global(svg) { opacity: 1; }
  .kind.on { border-color: var(--accent); background: var(--chosen); }
  .kt { display: flex; flex-direction: column; min-width: 0; overflow-wrap: anywhere; }
  .deal { --gap: 0.55rem; padding: 0.7rem 0.9rem; border: 1px solid color-mix(in srgb, var(--accent) 40%, var(--line)); border-radius: 12px; background: var(--panel-2); }
  .big { font-size: 1.1rem; }
  .note, .deal > :global(.tale) { margin: 0; }
  .pips { display: inline-flex; gap: 0.25rem; }
  .pips i { width: 0.7rem; height: 0.7rem; border-radius: 50%; border: 1px solid var(--accent); }
  .pips i.f { background: var(--accent); }
  .facts, .cost { display: flex; flex-wrap: wrap; gap: 0.25rem 1rem; align-items: center; }
  .next { --gap: 0.45rem; padding-top: 0.55rem; border-top: 1px dashed var(--line); }
  .next.first { padding-top: 0; border-top: 0; }
  .beds { display: grid; grid-template-columns: repeat(auto-fill, minmax(9rem, 1fr)); gap: 0.45rem; }
  .bed { display: flex; align-items: center; gap: 0.5rem; min-height: 3rem; padding: 0.35rem 0.55rem; border: 1px solid var(--line); border-radius: 10px; background: color-mix(in srgb, #6b4a2b 18%, var(--panel)); }
  .bed.ripe { border-color: var(--good); }
  .bed.free { border-style: dashed; justify-content: center; background: none; }
  .bt { display: flex; flex-direction: column; min-width: 0; overflow-wrap: anywhere; }
  .plant { flex-wrap: wrap; gap: 0.5rem; }
  .plant select { flex: 1 1 11rem; min-width: 0; }
  .wall { max-height: 20rem; overflow-y: auto; border: 1px solid var(--line); border-radius: 8px; }
  .line { display: flex; align-items: center; gap: 0.5rem; padding: 0.3rem 0.5rem; border-bottom: 1px solid var(--line); }
  .line:last-child { border-bottom: none; }
  .line button { min-height: 32px; min-width: 32px; padding: 0 0.5rem; }
  .grow { flex: 1; min-width: 0; }
  /* Room for two columns: the rooms on the left, the one that is picked on the right. */
  @container (min-width: 44rem) {
    .two { display: grid; grid-template-columns: 14rem minmax(0, 1fr); gap: var(--s-3); align-items: start; }
    .two > .kinds { grid-template-columns: 1fr; }
    .two > .deal { margin-top: 0; }
  }
</style>
