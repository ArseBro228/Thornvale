<script lang="ts">
  // v0.7.9: admin tools for the world: overview, announcements, guilds (treasury, storehouse,
  // settlements, city buildings) and lands (owner, population/food/stability, sieges).
  import AdminActivity from './AdminActivity.svelte';
  import { onMount } from 'svelte';
  import { supabase } from '../lib/supabase';
  import { adminCall, game } from '../lib/game.svelte';

  interface Overview {
    heroes: number; online: number; today: number; new_week: number; guests: number; gold: number;
    treasuries: number; guilds: number; settlements: number; guild_lands: number; sieges: number; auctions: number;
    top: { name: string; level: number; class: string | null }[];
  }
  interface GuildRow { id: string; name: string; tag: string; color: string; treasury: number; members: number; lands: number; settlements: number }
  interface GuildView {
    guild: GuildRow;
    members: { id: string; name: string; level: number; rank: string }[];
    storehouse: { id: string; name: string; qty: number }[];
    lands: { id: string; name: string }[];
    settlements: { id: number; name: string; type: string; level: number; soldiers: number; region: string; region_name: string; facilities: string[] | null }[];
  }
  interface Land {
    id: string; name: string; min_level: number; owner_kind: string; owner_name: string | null; owner_ref: string | null;
    contestable: boolean; population: number | null; food: number | null; stability: number | null; settlements: number; siege: number | null;
  }
  interface Named { id: string; name: string }

  let view = $state<'overview' | 'activity' | 'guilds' | 'lands'>('overview');
  let overview = $state<Overview | null>(null);
  let guilds = $state<GuildRow[]>([]);
  let guild = $state<GuildView | null>(null);
  let lands = $state<Land[]>([]);
  let resources = $state<Named[]>([]);
  let facilities = $state<Named[]>([]);
  let announce = $state('');
  let gGold = $state(1000);
  let gRes = $state('');
  let gResQty = $state(50);
  let landFilter = $state('');
  let landOpen = $state<string | null>(null);
  let eco = $state({ pop: 100, food: 500, stab: 60 });
  let landGuild = $state('');
  let stlEdit = $state<Record<number, { level: number; soldiers: number }>>({});

  const shownLands = $derived(
    lands.filter((l) => !landFilter || `${l.name} ${l.owner_name ?? ''}`.toLowerCase().includes(landFilter.toLowerCase())),
  );
  const fmt = (n: number | null | undefined) => (n ?? 0).toLocaleString();

  onMount(async () => {
    const [r, f] = await Promise.all([
      supabase.from('resources').select('id,name').order('kind').order('tier'),
      supabase.from('city_facilities').select('id,name').order('sort'),
    ]);
    resources = (r.data ?? []) as Named[];
    facilities = (f.data ?? []) as Named[];
    gRes = resources[0]?.id ?? '';
    await loadOverview();
  });

  async function loadOverview() {
    overview = await adminCall<Overview>('admin_overview');
  }
  async function loadGuilds() {
    guilds = (await adminCall<GuildRow[]>('admin_guilds')) ?? [];
  }
  async function openGuild(id: string) {
    guild = await adminCall<GuildView>('admin_guild', { p_guild: id });
    stlEdit = Object.fromEntries((guild?.settlements ?? []).map((s) => [s.id, { level: s.level, soldiers: s.soldiers }]));
  }
  async function loadLands() {
    lands = (await adminCall<Land[]>('admin_lands')) ?? [];
    if (!guilds.length) await loadGuilds();
  }
  function show(v: typeof view) {
    view = v;
    if (v === 'overview') void loadOverview();
    if (v === 'guilds') void loadGuilds();
    if (v === 'lands') void loadLands();
  }

  async function act(fn: string, args: Record<string, unknown>, ok: string) {
    const r = await adminCall(fn, args, ok);
    if (r === null) return;
    if (guild) await openGuild(guild.guild.id);
    if (view === 'guilds') await loadGuilds();
    if (view === 'lands') await loadLands();
    if (view === 'overview') await loadOverview();
  }
  function openLand(l: Land) {
    landOpen = landOpen === l.id ? null : l.id;
    eco = { pop: l.population ?? 10, food: l.food ?? 200, stab: l.stability ?? 50 };
    landGuild = l.owner_kind === 'guild' ? (l.owner_ref ?? '') : '';
  }
</script>

<div class="panel stack">
  <div class="row tabs">
    <button class:active={view === 'overview'} onclick={() => show('overview')}>Overview</button>
    <button class:active={view === 'activity'} onclick={() => show('activity')}>Player activity</button>
    <button class:active={view === 'guilds'} onclick={() => show('guilds')}>Guilds and cities</button>
    <button class:active={view === 'lands'} onclick={() => show('lands')}>Lands</button>
  </div>

  {#if view === 'activity'}
    <AdminActivity />
  {:else if view === 'overview'}
    {#if overview}
      <div class="stats">
        <div><strong>{fmt(overview.heroes)}</strong><span>heroes</span></div>
        <div><strong>{fmt(overview.online)}</strong><span>online now</span></div>
        <div><strong>{fmt(overview.today)}</strong><span>seen today</span></div>
        <div><strong>{fmt(overview.new_week)}</strong><span>new this week</span></div>
        <div><strong>{fmt(overview.guests)}</strong><span>guests</span></div>
        <div><strong>{fmt(overview.gold)}</strong><span>gold held by heroes</span></div>
        <div><strong>{fmt(overview.treasuries)}</strong><span>gold in guild treasuries</span></div>
        <div><strong>{fmt(overview.guilds)}</strong><span>guilds</span></div>
        <div><strong>{fmt(overview.guild_lands)}</strong><span>lands held by guilds</span></div>
        <div><strong>{fmt(overview.settlements)}</strong><span>settlements</span></div>
        <div><strong>{fmt(overview.sieges)}</strong><span>sieges running</span></div>
        <div><strong>{fmt(overview.auctions)}</strong><span>auction lots</span></div>
      </div>
      <p class="small muted">Highest heroes: {overview.top.map((t) => `${t.name} (${t.level})`).join(', ')}</p>
    {/if}
    <div class="tool stack">
      <h3>Announce</h3>
      <p class="small muted">Posts in world chat as Thornvale.</p>
      <div class="row">
        <input bind:value={announce} maxlength="280" placeholder="Server restarts in 10 minutes…" style="flex:1" />
        <button disabled={game.busy || !announce.trim()} onclick={() => act('admin_announce', { p_text: announce }, 'Announced.').then(() => (announce = ''))}>Send</button>
      </div>
    </div>
  {:else if view === 'guilds'}
    {#if guilds.length === 0}<p class="muted">No guilds yet.</p>{/if}
    <ul class="list">
      {#each guilds as g (g.id)}
        <li>
          <button class="hero-row" class:active={guild?.guild.id === g.id} onclick={() => openGuild(g.id)}>
            <strong style="color:{g.color}">[{g.tag}] {g.name}</strong>
            <span class="muted small">{g.members} members · {fmt(g.treasury)} gold · {g.lands} lands · {g.settlements} settlements</span>
          </button>
        </li>
      {/each}
    </ul>
    {#if guild}
      {@const gv = guild}
      <div class="stack">
        <h3 style="color:{gv.guild.color}">[{gv.guild.tag}] {gv.guild.name}</h3>
        <p class="small muted">Members: {gv.members.map((m) => `${m.name} (${m.level}${m.rank !== 'member' ? ', ' + m.rank : ''})`).join(', ')}</p>
        <p class="small muted">Lands: {gv.lands.map((l) => l.name).join(', ') || 'none'}</p>
        <div class="grid">
          <div class="tool stack">
            <h3>Treasury: {fmt(gv.guild.treasury)} gold</h3>
            <div class="row">
              <input type="number" bind:value={gGold} />
              <button disabled={game.busy} onclick={() => act('admin_guild_gold', { p_guild: gv.guild.id, p_amount: gGold }, 'Treasury changed.')}>Give</button>
              <button disabled={game.busy} onclick={() => act('admin_guild_gold', { p_guild: gv.guild.id, p_amount: -Math.abs(gGold) }, 'Treasury changed.')}>Take</button>
            </div>
          </div>
          <div class="tool stack">
            <h3>Storehouse</h3>
            <div class="row">
              <select bind:value={gRes} style="flex:1">{#each resources as r (r.id)}<option value={r.id}>{r.name}</option>{/each}</select>
              <input type="number" bind:value={gResQty} />
            </div>
            <div class="row">
              <button disabled={game.busy} onclick={() => act('admin_guild_resource', { p_guild: gv.guild.id, p_res: gRes, p_qty: gResQty }, 'Storehouse changed.')}>Give</button>
              <button disabled={game.busy} onclick={() => act('admin_guild_resource', { p_guild: gv.guild.id, p_res: gRes, p_qty: -Math.abs(gResQty) }, 'Storehouse changed.')}>Take</button>
            </div>
            <p class="small muted">{gv.storehouse.map((s) => `${s.name} ${fmt(s.qty)}`).join(' · ') || 'Empty.'}</p>
          </div>
        </div>
        {#each gv.settlements as s (s.id)}
          <div class="tool stack">
            <div class="spread">
              <strong>{s.name} <span class="muted small">({s.type} in {s.region_name})</span></strong>
              <button class="link bad" disabled={game.busy}
                      onclick={() => confirm(`Delete ${s.name} for good? Heroes inside are moved out.`) && act('admin_settlement_delete', { p_id: s.id }, `${s.name} deleted.`)}>Delete</button>
            </div>
            {#if stlEdit[s.id]}
              <div class="row small">
                <label>Level <input type="number" min="1" bind:value={stlEdit[s.id].level} style="width:5rem" /></label>
                <label>Soldiers <input type="number" min="0" bind:value={stlEdit[s.id].soldiers} style="width:6rem" /></label>
                <button disabled={game.busy} onclick={() => act('admin_settlement_set', { p_id: s.id, p_level: stlEdit[s.id].level, p_soldiers: stlEdit[s.id].soldiers }, 'Settlement saved.')}>Save</button>
              </div>
            {/if}
            {#if s.type === 'city'}
              <div class="row small">
                {#each facilities as f (f.id)}
                  {@const built = (s.facilities ?? []).includes(f.id)}
                  <button class="chip" class:on={built} disabled={game.busy}
                          onclick={() => act('admin_city_facility', { p_id: s.id, p_fac: f.id, p_add: !built }, built ? `${f.name} removed.` : `${f.name} added.`)}>
                    {built ? '✓' : '+'} {f.name}
                  </button>
                {/each}
              </div>
              <p class="small muted">City buildings and trainers: click to add for free or remove.</p>
            {/if}
          </div>
        {/each}
      </div>
    {/if}
  {:else}
    <input placeholder="Filter lands or owners" bind:value={landFilter} />
    <ul class="list">
      {#each shownLands as l (l.id)}
        <li class="tool land">
          <button class="hero-row" onclick={() => openLand(l)}>
            <strong>{l.name}</strong>
            <span class="muted small">lv {l.min_level} · {l.owner_name ?? 'nobody'}{l.owner_kind === 'guild' ? ' (guild)' : ''}
              · pop {l.population ?? '-'}, food {l.food ?? '-'}, stab {l.stability ?? '-'}{l.settlements ? ` · ${l.settlements} settlements` : ''}{l.siege ? ' · ⚔ siege' : ''}</span>
          </button>
          {#if landOpen === l.id}
            <div class="stack" style="margin-top:0.5rem">
              <div class="row small">
                <select bind:value={landGuild}>
                  <option value="">Lore ruler{l.owner_kind !== 'guild' ? ` (${l.owner_name ?? 'none'})` : ''}</option>
                  {#each guilds as g (g.id)}<option value={g.id}>[{g.tag}] {g.name}</option>{/each}
                </select>
                <button disabled={game.busy} onclick={() => act('admin_land_owner', { p_region: l.id, p_guild: landGuild || null }, 'Owner set.')}>Set owner</button>
              </div>
              <div class="row small">
                <label>Population <input type="number" min="0" bind:value={eco.pop} style="width:6rem" /></label>
                <label>Food <input type="number" min="0" bind:value={eco.food} style="width:6rem" /></label>
                <label>Stability <input type="number" min="0" max="100" bind:value={eco.stab} style="width:4.5rem" /></label>
                <button disabled={game.busy} onclick={() => act('admin_land_economy', { p_region: l.id, p_pop: eco.pop, p_food: eco.food, p_stab: eco.stab }, 'Economy set.')}>Save</button>
              </div>
              {#if l.siege}
                <div class="row"><button class="bad" disabled={game.busy} onclick={() => confirm('Call off this siege?') && act('admin_siege_cancel', { p_id: l.siege }, 'Siege cancelled.')}>Cancel siege</button>
                  <button disabled={game.busy} title="Warning: opens the assault now. Assault: breaks the walls now. Muster: fights the battle now." onclick={() => confirm('Move this siege on to its next stage now?') && act('admin_siege_step', { p_id: l.siege }, 'Siege moved on a stage.')}>⏭ Next stage</button></div>
              {/if}
            </div>
          {/if}
        </li>
      {/each}
    </ul>
  {/if}
</div>

<style>
  .list { list-style: none; margin: 0; padding: 0; }
  .list > li + li { margin-top: 0.35rem; }
  .hero-row { width: 100%; text-align: left; display: flex; gap: 0.6rem; align-items: baseline; flex-wrap: wrap; }
  .hero-row.active { border-color: var(--accent); }
  .land .hero-row { border: none; padding: 0; background: none; }
  .tabs button.active { border-color: var(--accent); color: var(--accent); }
  .grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(260px, 1fr)); gap: 0.75rem; }
  .tool { border: 1px solid var(--line); border-radius: 10px; padding: 0.75rem; }
  .tool input[type='number'] { width: 7rem; }
  .stats { display: grid; grid-template-columns: repeat(auto-fill, minmax(140px, 1fr)); gap: 0.5rem; }
  .stats div { border: 1px solid var(--line); border-radius: 10px; padding: 0.5rem 0.65rem; display: flex; flex-direction: column; }
  .stats span { font-size: 0.8rem; color: var(--muted); }
  .chip { font-size: 0.8rem; padding: 0.15rem 0.5rem; }
  .chip.on { border-color: var(--accent); color: var(--accent); }
  label { display: inline-flex; gap: 0.35rem; align-items: center; }
</style>
