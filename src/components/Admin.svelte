<script lang="ts">
  // v0.44.3: the admin panel is a frame: a menu by task (at the side, or a list to pick from where there is no room), and
  // one screen beside it. A screen that was opened stays as it was left until the panel is closed.
  import AdminOverview from './AdminOverview.svelte';
  import AdminHeroes from './AdminHeroes.svelte';
  import AdminForge from './AdminForge.svelte';
  import AdminHistory from './AdminHistory.svelte';
  import AdminWorld from './AdminWorld.svelte';
  import AdminPlaces from './AdminPlaces.svelte';
  import AdminErrors from './AdminErrors.svelte';
  import AdminStats from './AdminStats.svelte';
  import AdminLocalization from './AdminLocalization.svelte';
  import AdminModeration from './AdminModeration.svelte';
  import AdminSupport from './AdminSupport.svelte';
  import Info from './Info.svelte';
  import { lazy } from '../lib/lazy';
  import { support } from '../lib/support.svelte';
  import { lab, labInit } from '../lib/lab.svelte';
  import { trObj } from '../lib/i18n/index.svelte';
  import type { Dash } from '../lib/admindash';

  const NAMES = trObj({
    overview: 'Overview', heroes: 'Heroes', support: 'Support', moderation: 'Moderation', forge: 'Free Forge', world: 'World', places: 'Places',
    language: 'Localization', errors: 'Errors', stats: 'Numbers', lab: 'Test lab', history: 'History',
  });
  type Section = keyof typeof NAMES;
  const GROUP_NAMES = trObj({ players: 'Players', items: 'Items', world: 'The world', system: 'Upkeep' });

  let section = $state<Section>('overview');
  /** Heroes and the Free Forge are kept, hidden, once they were opened: a search, an open hero or a half made design stays. */
  let seen = $state({ heroes: false, forge: false });
  let askHero = $state<{ id: string } | null>(null);
  let forgeStart = $state<{ make?: boolean; hero?: { id: string; name: string } } | null>(null);
  let dash = $state<Dash | null>(null);
  // v0.31.4: the Test lab exists only where the lab is switched on (v0.31.5: that may be the players' server too).
  const AdminLab = lazy('AdminLab');
  void labInit();

  function go(s: string) {
    section = s as Section;
    if (s === 'heroes' || s === 'forge') seen[s] = true;
  }
  function openHero(id: string) { askHero = { id }; go('heroes'); }
  function forge(start: typeof forgeStart) { forgeStart = start; go('forge'); }

  const groups = $derived<{ id: string; name: string; items: { id: Section; count?: number; mark?: boolean }[] }[]>([
    { id: 'top', name: '', items: [{ id: 'overview' }] },
    { id: 'players', name: GROUP_NAMES.players, items: [{ id: 'heroes' }, { id: 'support', count: support.waiting || undefined }, { id: 'moderation', count: dash?.reports || undefined }] },
    { id: 'items', name: GROUP_NAMES.items, items: [{ id: 'forge', mark: true }] },
    { id: 'world', name: GROUP_NAMES.world, items: [{ id: 'world' }, { id: 'places' }] },
    { id: 'system', name: GROUP_NAMES.system, items: [{ id: 'language' }, { id: 'errors' }, { id: 'stats' }, ...(lab.on ? [{ id: 'lab' as Section }] : []), { id: 'history' }] },
  ]);
</script>

<div class="frame">
  <div class="admin">
    <nav class="side panel" aria-label="Admin sections">
      <h2>Admin<Info>Only admins see this. Every action is logged.</Info></h2>
      {#each groups as g (g.id)}
        <div class="grp">
          {#if g.name}<div class="gname">{g.name}</div>{/if}
          {#each g.items as s (s.id)}
            <button class="navb" class:on={section === s.id} aria-current={section === s.id ? 'page' : undefined} onclick={() => go(s.id)}>
              <span>{s.mark ? '✦ ' : ''}{NAMES[s.id]}</span>{#if s.count}<span class="badge">{s.count}</span>{/if}
            </button>
          {/each}
        </div>
      {/each}
    </nav>

    <label class="pick panel">
      <span class="muted small">Admin</span>
      <select value={section} onchange={(e) => go(e.currentTarget.value)} aria-label="Admin sections">
        {#each groups as g (g.id)}
          {#if g.name}
            <optgroup label={g.name}>{#each g.items as s (s.id)}<option value={s.id}>{NAMES[s.id]}{s.count ? ` (${s.count})` : ''}</option>{/each}</optgroup>
          {:else}
            {#each g.items as s (s.id)}<option value={s.id}>{NAMES[s.id]}</option>{/each}
          {/if}
        {/each}
      </select>
    </label>

    <div class="body">
      {#if section === 'overview'}<div class="stack"><AdminOverview bind:dash {go} {openHero} newItem={() => forge({ make: true })} /></div>{/if}
      {#if seen.heroes}<div hidden={section !== 'heroes'}><AdminHeroes ask={askHero} onforge={(hero) => forge({ hero })} /></div>{/if}
      {#if seen.forge}<div hidden={section !== 'forge'}><AdminForge start={forgeStart} online={dash?.online ?? null} heroes={dash?.heroes ?? null} /></div>{/if}
      {#if section === 'world'}<div class="stack"><AdminWorld /></div>{/if}
      {#if section === 'lab' && lab.on}<div class="panel"><AdminLab /></div>{/if}
      {#if section === 'places'}<div class="stack"><AdminPlaces /></div>{/if}
      {#if section === 'moderation'}<div class="panel"><AdminModeration /></div>{/if}
      {#if section === 'support'}<div class="stack"><AdminSupport onhero={openHero} /></div>{/if}
      {#if section === 'language'}<div class="stack"><AdminLocalization /></div>{/if}
      {#if section === 'errors'}<div class="stack"><AdminErrors /></div>{/if}
      {#if section === 'stats'}<div class="panel"><AdminStats /></div>{/if}
      {#if section === 'history'}<AdminHistory />{/if}
    </div>
  </div>
</div>

<style>
  .frame { container-type: inline-size; }
  .admin { display: grid; grid-template-columns: 10.5rem minmax(0, 1fr); gap: var(--s-4); align-items: start; }
  .side { position: sticky; top: var(--s-3); display: flex; flex-direction: column; gap: var(--s-3); padding: var(--s-2); max-height: calc(100dvh - 2rem); overflow-y: auto; }
  h2 { margin: 0; padding: var(--s-1) var(--s-2); font-size: var(--fs-4); }
  .grp { display: flex; flex-direction: column; gap: 2px; }
  .gname { font-size: var(--fs-1); color: var(--muted); text-transform: uppercase; letter-spacing: 0.06em; padding: 0 var(--s-2); }
  .navb { display: flex; justify-content: space-between; align-items: center; gap: var(--s-2); text-align: left; border-color: transparent; background: none; padding: 0.35rem var(--s-2); }
  .navb:hover { border-color: var(--line); }
  .navb.on { border-color: var(--accent); background: color-mix(in srgb, var(--accent) 12%, transparent); color: var(--accent); }
  .badge { background: var(--accent); color: #1a120b; border-radius: 999px; font-size: var(--fs-1); padding: 0 0.4rem; font-weight: 700; }
  .pick { display: none; }
  .body { container-type: inline-size; min-width: 0; }
  @container (max-width: 759px) {
    .admin { grid-template-columns: minmax(0, 1fr); }
    .side { display: none; }
    .pick { display: flex; gap: var(--s-3); align-items: center; padding: var(--s-2) var(--s-3); }
    .pick select { flex: 1; }
  }
</style>
