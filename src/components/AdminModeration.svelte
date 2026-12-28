<script lang="ts">
  import Tabs from './Tabs.svelte';
  import Info from './Info.svelte';
  import { confirm } from '../lib/ask.svelte';
  // v0.20.1 admin: chat moderation. Reports from players, warnings, mutes and bans, deleting lines, the
  // word filter and Global chat's slow mode / minimum level. Every action is also in the History tab.
  import { onMount } from 'svelte';
  import { adminCall, game } from '../lib/game.svelte';
  import { __t, dateLocale } from '../lib/i18n/index.svelte';

  type Report = {
    id: number; channel: string; message_id: number; author: string; body: string; said_at: string; reason: string;
    created_at: string; status: 'open' | 'done' | 'dismissed'; handled_by: string | null; handled_at: string | null;
    target: string | null; reporter: string | null; target_reports: number; same_line: number;
    muted_until: string | null; banned_until: string | null;
  };
  type Sanction = { id: number; character_id: string; name: string; kind: 'mute' | 'ban'; reason: string; until: string; by: string; at: string };
  type Overview = { open_reports: number; active: Sanction[]; filter: string[]; config: { global_cooldown: number; global_min_level: number } };
  type HeroSanction = { id: number; kind: 'warn' | 'mute' | 'ban'; reason: string; until: string | null; created_by: string; created_at: string; lifted_at: string | null; lifted_by: string | null };
  type Hero = {
    id: string; name: string; level: number; muted_until: string | null; banned_until: string | null; is_admin: boolean;
    sanctions: HeroSanction[]; reports: number; lines: { channel: string; id: number; body: string; created_at: string }[];
  };
  type Found = { id: string; name: string; level: number };

  let ov = $state<Overview | null>(null);
  let reports = $state<Report[]>([]);
  let showAll = $state(false);
  let hero = $state<Hero | null>(null);
  let query = $state('');
  let found = $state<Found[]>([]);
  let word = $state('');
  let cooldown = $state(2);
  let minLevel = $state(1);

  // The form for one hero.
  let kind = $state<'warn' | 'mute' | 'ban'>('mute');
  let minutes = $state(60);
  let reason = $state('');
  let purge = $state(false);
  let purgeHours = $state(24);

  const DURATIONS: [number, string][] = [
    [15, '15 min'], [60, '1 hour'], [360, '6 hours'], [1440, '1 day'], [4320, '3 days'], [10080, '7 days'], [43200, '30 days'], [0, 'For good'],
  ];

  async function loadOverview() {
    ov = await adminCall<Overview>('admin_mod_overview');
    if (ov) {
      cooldown = ov.config.global_cooldown;
      minLevel = ov.config.global_min_level;
    }
  }
  async function loadReports() {
    reports = (await adminCall<Report[]>('admin_mod_reports', { p_status: showAll ? 'all' : 'open' })) ?? [];
  }
  const loadAll = () => Promise.all([loadOverview(), loadReports(), hero ? openHero(hero.id) : null]);
  onMount(loadAll);

  async function openHero(id: string) {
    hero = await adminCall<Hero>('admin_mod_hero', { p_char: id });
    found = [];
  }
  async function search(e: SubmitEvent) {
    e.preventDefault();
    found = ((await adminCall<Found[]>('admin_find2', { p_query: query.trim(), p_filter: '' })) ?? []).slice(0, 12);
  }

  async function apply() {
    if (!hero) return;
    const label = kind === 'warn' ? 'Warning sent.' : kind === 'mute' ? `${hero.name} is muted.` : `${hero.name} is banned.`;
    if (kind === 'ban' && !await confirm(`Ban ${hero.name} ${minutes === 0 ? 'for good' : 'for ' + DURATIONS.find((d) => d[0] === minutes)?.[1]}? They can't play until it ends.`)) return;
    const r = await adminCall('admin_mod_sanction', { p_char: hero.id, p_kind: kind, p_minutes: kind === 'warn' ? null : minutes, p_reason: reason.trim(), p_purge: purge }, label);
    if (r !== null) {
      reason = '';
      purge = false;
      await loadAll();
    }
  }
  async function lift(id: number) {
    if ((await adminCall('admin_mod_lift', { p_id: id }, 'Lifted.')) !== null) await loadAll();
  }
  async function delLine(channel: string, id: number) {
    if ((await adminCall('admin_mod_delete', { p_channel: channel, p_id: id }, 'Message deleted.')) !== null) await loadAll();
  }
  async function purgeLines() {
    if (!hero || !await confirm(`Delete every line ${hero.name} wrote in the last ${purgeHours} hours (Global, Guild, Party)?`)) return;
    const n = await adminCall<number>('admin_mod_purge', { p_char: hero.id, p_hours: purgeHours });
    if (n !== null) {
      game.toast = { text: `${n} line(s) deleted.`, kind: 'ok' };
      await loadAll();
    }
  }
  async function close(r: Report, status: 'done' | 'dismissed' | 'open') {
    if ((await adminCall('admin_mod_report_close', { p_id: r.id, p_status: status })) !== null) await loadAll();
  }
  async function filter(w: string, on: boolean) {
    if ((await adminCall('admin_mod_filter', { p_word: w, p_on: on })) !== null) {
      word = '';
      await loadOverview();
    }
  }
  async function saveConfig() {
    if ((await adminCall('admin_mod_config', { p_cooldown: cooldown, p_min_level: minLevel }, 'Chat settings saved.')) !== null) await loadOverview();
  }

  const when = (iso: string | null) => (iso ? new Date(iso).toLocaleString(dateLocale(), { dateStyle: 'short', timeStyle: 'short' }) : '');
  const until = (iso: string | null) => (!iso ? '' : new Date(iso).getFullYear() > 9000 ? __t('for good') : `until ${when(iso)}`);
  const active = (iso: string | null) => !!iso && new Date(iso).getTime() > Date.now();
  const CH: Record<string, string> = { global: '🌍 Global', guild: '🛡 Guild', party: '⚔ Party', place: '📍 Location', book: '📖 Guest book', mail: '✉ Letter' };
  let view = $state<'reports' | 'find' | 'active' | 'rules'>('reports');
</script>

<div class="stack">
  <div class="spread">
    <h3>Moderation<Info>Reports from players, warnings, mutes and bans. A mute stops Global, Guild and Party chat; a ban keeps the hero out of the game. Players see the reason.</Info></h3>
    <button class="link" onclick={() => void loadAll()}>Refresh</button>
  </div>
  <Tabs label="Moderation" value={view} onpick={(v) => (view = v as typeof view)} tabs={[
    { id: 'reports', label: 'Reports', points: ov?.open_reports || undefined }, { id: 'find', label: 'Find a hero' },
    { id: 'active', label: 'Muted and banned', count: ov?.active.length || undefined }, { id: 'rules', label: 'Chat rules' },
  ]} />

  {#if hero}
    <div class="tool stack">
      <div class="spread">
        <h3>{hero.name} <span class="muted small">lv {hero.level} · {hero.reports} report(s)</span></h3>
        <button class="link small" onclick={() => (hero = null)}>Close</button>
      </div>
      <p class="small">
        {#if active(hero.banned_until)}<span class="tag bad">⛔ banned {until(hero.banned_until)}</span>{/if}
        {#if active(hero.muted_until)}<span class="tag warn">🔇 muted {until(hero.muted_until)}</span>{/if}
        {#if !active(hero.banned_until) && !active(hero.muted_until)}<span class="tag good">can chat and play</span>{/if}
        {#if hero.is_admin}<span class="tag">admin (can only be warned)</span>{/if}
      </p>
      <div class="row wrap">
        <select bind:value={kind} aria-label="Action">
          <option value="warn">⚠ Warn</option>
          <option value="mute">🔇 Mute</option>
          <option value="ban">⛔ Ban</option>
        </select>
        {#if kind !== 'warn'}
          <select bind:value={minutes} aria-label="How long">
            {#each DURATIONS as [m, l] (m)}<option value={m}>{l}</option>{/each}
          </select>
        {/if}
        <input bind:value={reason} maxlength="300" placeholder={kind === 'mute' ? 'Reason (optional, the player sees it)' : 'Reason (the player sees it)'} aria-label="Reason" style="flex:1;min-width:12rem" />
      </div>
      <div class="row wrap">
        <label class="small"><input type="checkbox" bind:checked={purge} /> also delete their lines from the last 24 hours</label>
        <button class:bad={kind === 'ban'} disabled={game.busy || (kind !== 'mute' && !reason.trim())} onclick={() => void apply()}>Apply</button>
      </div>
      <div class="row wrap small">
        <span>Delete their lines from the last</span>
        <select bind:value={purgeHours} aria-label="Hours">{#each [1, 6, 24, 72, 168] as h (h)}<option value={h}>{h} h</option>{/each}</select>
        <button class="small" onclick={() => void purgeLines()}>Delete lines</button>
      </div>

      <h4>History</h4>
      {#if hero.sanctions.length === 0}<p class="small muted">Clean record.</p>{/if}
      <ul class="list small">
        {#each hero.sanctions as s (s.id)}
          <li class="spread">
            <span>
              <strong>{s.kind === 'warn' ? '⚠ warned' : s.kind === 'mute' ? '🔇 muted' : '⛔ banned'}</strong> {until(s.until)}
              {#if s.reason}· “{s.reason}”{/if}
              <span class="muted">· {s.created_by}, {when(s.created_at)}{s.lifted_at ? ` · lifted by ${s.lifted_by}, ${when(s.lifted_at)}` : ''}</span>
            </span>
            {#if s.kind !== 'warn' && !s.lifted_at && active(s.until)}<button class="small" onclick={() => void lift(s.id)}>Lift</button>{/if}
          </li>
        {/each}
      </ul>

      <h4>Recent lines</h4>
      {#if hero.lines.length === 0}<p class="small muted">Nothing in chat right now.</p>{/if}
      <ul class="list small lines">
        {#each hero.lines as l (l.channel + l.id)}
          <li class="spread">
            <span><span class="muted">{when(l.created_at)} · {CH[l.channel] ?? l.channel}</span> {l.body}</span>
            <button class="small" title="Delete this line" onclick={() => void delLine(l.channel, l.id)}>🗑</button>
          </li>
        {/each}
      </ul>
    </div>
  {/if}

  {#if view === 'reports'}
  <div class="tool stack">
    <div class="spread">
      <h3>🚩 Reports ({ov?.open_reports ?? 0} open)</h3>
      <label class="small"><input type="checkbox" bind:checked={showAll} onchange={() => void loadReports()} /> show closed too</label>
    </div>
    {#if reports.length === 0}<p class="small muted">No {showAll ? '' : 'open '}reports.</p>{/if}
    <ul class="list small">
      {#each reports as r (r.id)}
        <li class="stack report" class:closed={r.status !== 'open'}>
          <div>
            <span class="muted">{when(r.said_at)} · {CH[r.channel] ?? r.channel}</span>
            <strong>{r.author}:</strong> {r.body}
          </div>
          <div class="muted">
            Reported by {r.reporter ?? '?'} ({when(r.created_at)}): “{r.reason}”
            {#if r.same_line > 1}· {r.same_line} reports on this line{/if}
            · {r.target_reports} on {r.author} in all
            {#if active(r.banned_until)}· <span class="tag bad">banned</span>{:else if active(r.muted_until)}· <span class="tag warn">muted</span>{/if}
            {#if r.status !== 'open'}· {r.status} by {r.handled_by}{/if}
          </div>
          <div class="row wrap">
            {#if r.target}<button class="small" onclick={() => void openHero(r.target!)}>Open {r.author}</button>{/if}
            <button class="small" onclick={() => void delLine(r.channel, r.message_id)}>🗑 Delete line</button>
            {#if r.status === 'open'}
              <button class="small" onclick={() => void close(r, 'done')}>✔ Handled</button>
              <button class="small" onclick={() => void close(r, 'dismissed')}>Dismiss</button>
            {:else}
              <button class="small" onclick={() => void close(r, 'open')}>Reopen</button>
            {/if}
          </div>
        </li>
      {/each}
    </ul>
  </div>
  {:else if view === 'find'}
  <div class="tool stack">
    <h3>🔎 Find a hero</h3>
    <form class="row" onsubmit={search}>
      <input bind:value={query} placeholder="Hero name" aria-label="Hero name" style="flex:1;min-width:0" />
      <button type="submit">Search</button>
    </form>
    {#if found.length}
      <div class="row wrap">{#each found as f (f.id)}<button class="small" onclick={() => void openHero(f.id)}>{f.name} (lv {f.level})</button>{/each}</div>
    {/if}
  </div>
  {:else if view === 'active'}
  <div class="tool stack">
    <h3>🔇 Muted and banned now ({ov?.active.length ?? 0})</h3>
    {#if ov && ov.active.length === 0}<p class="small muted">Nobody.</p>{/if}
    <ul class="list small">
      {#each ov?.active ?? [] as s (s.id)}
        <li class="spread">
          <span>
            <button class="link" onclick={() => void openHero(s.character_id)}>{s.name}</button>
            {s.kind === 'ban' ? '⛔ banned' : '🔇 muted'} {until(s.until)}{#if s.reason}{' '}· “{s.reason}”{/if}
            <span class="muted">· {s.by}, {when(s.at)}</span>
          </span>
          <button class="small" onclick={() => void lift(s.id)}>Lift</button>
        </li>
      {/each}
    </ul>
  </div>
  {:else}
  <div class="tool stack">
    <h3>🙊 Word filter</h3>
    <p class="small muted">These words are replaced with *** in Global, Guild and Party chat (whole words, any case).</p>
    <div class="row wrap">
      {#each ov?.filter ?? [] as w (w)}<span class="chip">{w} <button class="link small" aria-label="Remove {w}" onclick={() => void filter(w, false)}>×</button></span>{/each}
      {#if ov && ov.filter.length === 0}<span class="small muted">No words yet.</span>{/if}
    </div>
    <form class="row" onsubmit={(e) => { e.preventDefault(); if (word.trim()) void filter(word, true); }}>
      <input bind:value={word} maxlength="40" placeholder="Word to filter" aria-label="Word to filter" style="flex:1;min-width:0" />
      <button type="submit" disabled={!word.trim()}>Add</button>
    </form>
  </div>

  <div class="tool stack">
    <h3>⚙ Global chat</h3>
    <div class="row wrap small">
      <label>Slow mode: one line every <input type="number" min="2" max="600" bind:value={cooldown} style="width:5rem" /> s</label>
      <label>Talk from level <input type="number" min="1" max="100" bind:value={minLevel} style="width:4rem" /></label>
      <button onclick={() => void saveConfig()}>Save</button>
    </div>
    <p class="small muted">2 s and level 1 = normal. Admins skip both.</p>
  </div>
  {/if}
</div>

<style>
  label { display: inline-flex; gap: 0.35rem; align-items: center; }
  .tool { padding: 0.75rem; border: 1px solid var(--line); border-radius: 8px; }
  h3, h4 { margin: 0; }
  .wrap { flex-wrap: wrap; }
  .list { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: 0.35rem; }
  .list li { padding: 0.3rem 0; border-bottom: 1px solid var(--line); gap: 0.5rem; }
  .lines { max-height: 18rem; overflow-y: auto; }
  .report { gap: 0.25rem; }
  .report.closed { opacity: 0.65; }
  .tag { display: inline-block; padding: 0 0.4rem; border-radius: 6px; border: 1px solid var(--line); margin-right: 0.3rem; }
  .tag.bad { border-color: #a33; color: #ef5a5a; }
  .tag.warn { border-color: #c9a14a; color: #c9a14a; }
  .tag.good { border-color: #5a8a3a; color: #7fb069; }
  .chip { display: inline-flex; align-items: center; gap: 0.2rem; padding: 0.1rem 0.5rem; border: 1px solid var(--line); border-radius: 999px; }
  button.bad { border-color: #a33; color: #ef5a5a; }
</style>
