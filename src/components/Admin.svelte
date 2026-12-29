<script lang="ts">
  import Tabs from './Tabs.svelte';
  import { lazy } from '../lib/lazy';
  import Info from './Info.svelte';
  import { alert, confirm } from '../lib/ask.svelte';
  import { races, loadRaces, raceName } from '../lib/races.svelte';
  import { openSides, loadSides, sideName } from '../lib/sides.svelte';
  import AdminItemPicker from './AdminItemPicker.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import { trObj, dateLocale } from '../lib/i18n/index.svelte';
  import { onMount } from 'svelte';
  import { supabase } from '../lib/supabase';
  import { keptRows } from '../lib/contentcache';
  import { allRows } from '../lib/worldtables';
  import { adminCall, game } from '../lib/game.svelte';
  import AdminHeroMore from './AdminHeroMore.svelte';
  import AdminWorld from './AdminWorld.svelte';
  import AdminPlaces from './AdminPlaces.svelte';
  import AdminErrors from './AdminErrors.svelte';
  import AdminStats from './AdminStats.svelte';
  import AdminLocalization from './AdminLocalization.svelte';
  import AdminModeration from './AdminModeration.svelte';
  import AdminSupport from './AdminSupport.svelte';
  import { support } from '../lib/support.svelte';
  import { lab, labInit } from '../lib/lab.svelte';
  import {
    className,
    describeBonus,
    rarityName,
    BONUS_INFO,
    type BonusKey,
    type Character,
    type ClassId,
    type InventoryEntry,
    type ItemTemplate,
    type LogEntry,
    type Quality,
    type Rarity,
    type Stats,
  } from '../lib/types';

  interface Found {
    id: string;
    name: string;
    class: ClassId | null;
    level: number;
    gold: number;
    kills: number;
    created_at: string;
    is_admin: boolean;
    is_guest?: boolean;
    seen_at?: string | null;
    location_name?: string | null;
    guild_tag?: string | null;
  }
  interface HeroView {
    character: Character;
    stats: Stats;
    hp: number;
    xp_to_next: number;
    is_admin: boolean;
    is_guest: boolean;
    character_created: string;
    inventory: InventoryEntry[];
    log: LogEntry[];
  }
  interface AdminAction {
    id: number;
    admin_name: string;
    target_name: string | null;
    action: string;
    detail: string;
    created_at: string;
  }

  const QUALITIES: Quality[] = ['crude', 'normal', 'fine', 'superior', 'masterwork'];
  const RARITIES: Rarity[] = ['trash', 'common', 'uncommon', 'rare', 'epic', 'legendary', 'mythical'];
  const BONUS_KEYS = Object.keys(BONUS_INFO) as BonusKey[];
  const BONUS_LABELS: Record<string, string> = { ...Object.fromEntries(BONUS_KEYS.map((k) => [k, BONUS_INFO[k].label + (BONUS_INFO[k].int || BONUS_INFO[k].flat ? '' : ' %')])), ...trObj({
    atk: 'Attack', def: 'Armor', str: 'Strength', agi: 'Agility', intellect: 'Intellect', vit: 'Vitality',
    dex: 'Dexterity', spirit: 'Spirit', resolve: 'Resolve',
    hp_pct: 'Max HP %', crit: 'Critical hit %', dodge: 'Dodge %', speed: 'Attack speed',
    double: 'Double strike %', lifesteal: 'Lifesteal %', spikes: 'Spikes %',
  }) };
  const PERCENT_KEYS = new Set<BonusKey>(BONUS_KEYS.filter((k) => !BONUS_INFO[k].int && !BONUS_INFO[k].flat));
  /** Largest bonus the server accepts on one item, in the units typed here (percent keys in %). */
  const bonusLimit = (k: BonusKey) => (PERCENT_KEYS.has(k) ? 100000 : k === 'speed' ? 1000 : 10000000);

  let section = $state<'heroes' | 'world' | 'places' | 'moderation' | 'support' | 'history' | 'language' | 'errors' | 'stats' | 'lab'>('heroes');
  // v0.31.4: the Test lab tab exists only where the lab is switched on (v0.31.5: that may be the players' server too).
  const AdminLab = lazy('AdminLab');
  void labInit();
  let filter = $state('');
  let query = $state('');
  let found = $state<Found[]>([]);
  let selectedId = $state<string | null>(null);
  let hero = $state<HeroView | null>(null);
  let part = $state<'give' | 'hero' | 'items' | 'account' | 'log'>('give');
  let history = $state<AdminAction[]>([]);
  let items = $state<ItemTemplate[]>([]);

  let xp = $state(1000);
  let gold = $state(500);
  let points = $state(5);

  let itemId = $state('');
  let invQ = $state('');
  let count = $state(1);
  let random = $state(true);
  let quality = $state<Quality>('normal');
  let rarity = $state<Rarity | ''>('');
  let enchanted = $state(false);
  let bonusKey = $state<BonusKey>('atk');
  let bonusValue = $state(1);
  let bonus = $state<Partial<Record<BonusKey, number>>>({});

  onMount(() => void search());

  // v0.42.9: every item is some 3.6 MB. It used to be read from the server at each opening of this panel, before anything
  // else; now only when an item is to be given, and the device keeps it until the items change.
  let itemsAsked = false;
  async function loadItems() {
    if (itemsAsked) return;
    itemsAsked = true;
    const rows = await keptRows<ItemTemplate>('admin_items', 'item_templates', (en) => allRows<ItemTemplate>(supabase, { table: 'item_templates', order: ['id'] }, en));
    if (!rows) { itemsAsked = false; return; }   // the next visit to Give tries again
    items = [...rows].sort((a, b) => a.min_level - b.min_level || a.name.localeCompare(b.name));
    itemId ||= items[0]?.id ?? '';
  }
  $effect(() => { if (section === 'heroes' && hero && part === 'give') void loadItems(); });

  async function search() {
    found = (await adminCall<Found[]>('admin_find2', { p_query: query.trim(), p_filter: filter })) ?? [];
  }

  async function open(id: string) {
    selectedId = id;
    hero = await adminCall<HeroView>('admin_hero', { p_char: id });
  }

  async function loadHistory() {
    history = (await adminCall<AdminAction[]>('admin_history', { p_limit: 50 })) ?? [];
  }

  /** Runs an admin action on the open hero, then reloads it. (The history is read when its tab is opened.) */
  async function run(fn: string, args: Record<string, unknown>, okText: string) {
    if (!selectedId) return;
    const r = await adminCall(fn, { p_char: selectedId, ...args }, okText);
    if (r !== null) await Promise.all([open(selectedId), search()]);
  }

  function addBonus() {
    if (!bonusValue) return;
    const lim = bonusLimit(bonusKey);
    bonusValue = Math.max(-lim, Math.min(lim, bonusValue));
    bonus = { ...bonus, [bonusKey]: PERCENT_KEYS.has(bonusKey) ? bonusValue / 100 : bonusValue };
  }
  function removeBonus(k: string) {
    const { [k as BonusKey]: _, ...rest } = bonus;
    bonus = rest;
  }

  function giveItem() {
    const t = items.find((i) => i.id === itemId);
    if (!t) return;
    void run(
      'admin_give_item',
      {
        p_item: itemId,
        p_count: count,
        p_random: random,
        p_quality: quality,
        p_rarity: rarity || null,
        p_enchanted: enchanted,
        p_bonus: bonus,
      },
      `Gave ${count} x ${t.name}.`,
    );
  }

  async function toggleAdmin() {
    if (!hero) return;
    const makeAdmin = !hero.is_admin;
    if (!makeAdmin && !await confirm(`Remove ${hero.character.name} as admin?`)) return;
    if (makeAdmin && !await confirm(`Make ${hero.character.name} an admin? They will be able to use this panel.`)) return;
    void run('admin_set_admin', { p_admin: makeAdmin }, makeAdmin ? 'Made admin.' : 'Removed as admin.');
  }

  let newPassword = $state('');
  async function setPassword() {
    if (!hero) return;
    if (newPassword.length < 8) return void await alert('Use at least 8 characters.');
    if (!await confirm(`Set a new password for ${hero.character.name}? Tell them the new password privately.`)) return;
    void run('admin_set_password', { p_password: newPassword }, 'Password set.').then(() => (newPassword = ''));
  }

  async function takeItem(e: InventoryEntry) {
    if (!await confirm(`Take ${e.name} away from ${hero?.character.name}? It is deleted.`)) return;
    void run('admin_take_item', { p_inventory_id: e.id }, `Took ${e.name}.`);
  }

  const online = (f: Found) => Boolean(f.seen_at && Date.now() - new Date(f.seen_at).getTime() < 5 * 60_000);
  const when = (t: string) => new Date(t).toLocaleString(dateLocale(), { dateStyle: 'short', timeStyle: 'short' });
  const bonusText = (e: InventoryEntry) =>
    Object.entries(e.bonus ?? {})
      .map(([k, v]) => describeBonus(k as BonusKey, Number(v)))
      .join(', ');
  // v0.19.6: races
  let raceSel = $state('');
  void loadRaces();
  $effect(() => { raceSel = hero?.character?.race ?? ''; });
  // v0.20.0: sides
  let sideSel = $state('');
  void loadSides();
  $effect(() => { sideSel = hero?.character?.side ?? ''; });
</script>

<div class="stack">
  <div class="panel head">
    <h2>Admin panel<Info>Only admins see this. Every action is logged.</Info></h2>
    <Tabs label="Admin panel" value={section} onpick={(v) => { section = v as typeof section; if (v === 'history') void loadHistory(); }} tabs={[
      { id: 'heroes', label: 'Heroes' }, { id: 'world', label: 'World' }, { id: 'places', label: 'Places' }, { id: 'support', label: 'Support', points: support.waiting || undefined }, { id: 'moderation', label: 'Moderation' },
      { id: 'language', label: 'Localization' }, { id: 'errors', label: 'Errors' }, { id: 'stats', label: 'Numbers' }, ...(lab.on ? [{ id: 'lab', label: 'Test lab' }] : []), { id: 'history', label: 'History' },
    ]} />
  </div>

  {#if section === 'world'}<AdminWorld />{/if}
  {#if section === 'lab' && lab.on}<div class="panel"><AdminLab /></div>{/if}
  {#if section === 'places'}<AdminPlaces />{/if}
  {#if section === 'moderation'}<div class="panel"><AdminModeration /></div>{/if}
  {#if section === 'support'}<AdminSupport onhero={(id) => { section = 'heroes'; void open(id); }} />{/if}
  {#if section === 'language'}<AdminLocalization />{/if}
  {#if section === 'errors'}<AdminErrors />{/if}
  {#if section === 'stats'}<div class="panel"><AdminStats /></div>{/if}

  {#if section === 'heroes'}
  <!-- v0.34.0: the list beside the open hero; on a narrow screen one of the two at a time. -->
  <div class="duo" class:open={!!hero}>
  <div class="panel stack find">
    <form
      class="row"
      onsubmit={(e) => {
        e.preventDefault();
        void search();
      }}
    >
      <input placeholder="Hero name" bind:value={query} style="flex:1;min-width:10rem" />
      <select bind:value={filter} onchange={() => void search()}>
        <option value="">All heroes</option>
        <option value="online">Online now</option>
        <option value="admins">Admins</option>
        <option value="guests">Guests</option>
      </select>
      <button type="submit" disabled={game.busy}>Search</button>
    </form>
    {#if found.length === 0}
      <p class="muted">No heroes found.</p>
    {:else}
      <ul class="list">
        {#each found as f (f.id)}
          <li>
            <button class="hero-row" class:active={f.id === selectedId} onclick={() => open(f.id)}>
              {#if online(f)}<span class="dot" title="Online"></span>{/if}
              <strong>{f.name}</strong>
              {#if f.guild_tag}<span class="muted small">[{f.guild_tag}]</span>{/if}
              {#if f.is_admin}<span class="tag">admin</span>{/if}
              {#if f.is_guest}<span class="tag guest">guest</span>{/if}
              <span class="muted small">Lv {f.level} {className(f.class)}{f.location_name ? ` · ${f.location_name}` : ''}</span>
            </button>
          </li>
        {/each}
      </ul>
    {/if}
  </div>

  {#if hero}
    {@const c = hero.character}
    <div class="panel stack">
      <div class="spread">
        <h2>{c.name}{#if hero.is_admin}<span class="tag">admin</span>{/if}</h2>
        <button class="small" onclick={() => { hero = null; selectedId = null; }}>← All heroes</button>
      </div>
      <p class="small muted">
        Level {c.level} {className(c.class)}{hero.is_guest ? ' · guest' : ''} ·
        {hero.hp}/{hero.stats.max_hp} HP · {c.xp}/{hero.xp_to_next} XP · {c.gold} gold · {c.stat_points} unspent points ·
        {c.kills} kills · joined {when(hero.character_created)}
        {#if c.action}· busy: {c.action}{/if}
      </p>
      <Tabs label={c.name} value={part} onpick={(v) => (part = v as typeof part)} tabs={[
        { id: 'give', label: 'Give' }, { id: 'hero', label: 'Change' }, { id: 'items', label: 'Items', count: hero.inventory.length }, { id: 'account', label: 'Account' }, { id: 'log', label: 'Log' },
      ]} />

      {#if part === 'give'}
      <div class="grid">
        <div class="tool">
          <h3>XP</h3>
          <div class="row">
            <input type="number" min="1" bind:value={xp} />
            <button disabled={game.busy} onclick={() => run('admin_give_xp', { p_amount: xp }, `Gave ${xp} XP.`)}>Give</button>
          </div>
        </div>
        <div class="tool">
          <h3>Gold</h3>
          <div class="row">
            <input type="number" bind:value={gold} />
            <button disabled={game.busy} onclick={() => run('admin_give_gold', { p_amount: gold }, `Gave ${gold} gold.`)}>Give</button>
            <button disabled={game.busy} onclick={() => run('admin_give_gold', { p_amount: -Math.abs(gold) }, `Took ${Math.abs(gold)} gold.`)}>Take</button>
          </div>
        </div>
        <div class="tool">
          <h3>Stat points</h3>
          <div class="row">
            <input type="number" bind:value={points} />
            <button disabled={game.busy} onclick={() => run('admin_give_points', { p_amount: points }, `Gave ${points} stat points.`)}>Give</button>
          </div>
        </div>
      </div>
      <div class="tool stack">
        <h3>Give item</h3>
        {#if items.length}
          <AdminItemPicker {items} bind:value={itemId} />
        {:else}
          <p class="muted small">Loading…</p>
        {/if}
        <div class="row">
          <label class="row small">Count <input type="number" min="1" max="20" bind:value={count} style="width:5rem" /></label>
        </div>
        <div class="row small">
          <label><input type="radio" bind:group={random} value={true} /> Random roll, like a monster drop</label>
          <label><input type="radio" bind:group={random} value={false} /> Choose exactly</label>
        </div>
        {#if !random}
          <div class="row">
            <select bind:value={quality}>
              {#each QUALITIES as q (q)}<option value={q}>{q}</option>{/each}
            </select>
            <select bind:value={rarity}>
              <option value="">usual rarity</option>
              {#each RARITIES as r (r)}<option value={r}>{rarityName(r)}</option>{/each}
            </select>
            <label class="row small"><input type="checkbox" bind:checked={enchanted} /> Thornblessed</label>
          </div>
          <div class="row">
            <select bind:value={bonusKey}>
              {#each BONUS_KEYS as k (k)}<option value={k}>{BONUS_LABELS[k]}</option>{/each}
            </select>
            <input type="number" step="any" min={-bonusLimit(bonusKey)} max={bonusLimit(bonusKey)}
                   bind:value={bonusValue} style="width:6rem" />
            <span class="muted small">{PERCENT_KEYS.has(bonusKey) ? '%' : ''} (max {bonusLimit(bonusKey)})</span>
            <button onclick={addBonus}>Add bonus</button>
          </div>
          {#if Object.keys(bonus).length}
            <div class="row small">
              {#each Object.entries(bonus) as [k, v] (k)}
                <span class="tag">{describeBonus(k as BonusKey, Number(v))} <button class="link" aria-label="Remove bonus" onclick={() => removeBonus(k)}>×</button></span>
              {/each}
            </div>
          {/if}
        {/if}
        <div><button class="primary" disabled={game.busy || !itemId} onclick={giveItem}>Give item</button></div>
      </div>
      <AdminHeroMore charId={c.id} part="give" />
      {:else if part === 'hero'}
      <div class="grid">
        <div class="tool">
          <h3>Race</h3>
          <div class="row">
            <select bind:value={raceSel}>
              <option value="">(not chosen yet)</option>
              {#each races.list as r (r.id)}<option value={r.id}>{r.name}</option>{/each}
            </select>
            <button disabled={game.busy || raceSel === (c.race ?? '')} onclick={() => run('admin_set_race', { p_race: raceSel || null }, raceSel ? `Race set to ${raceName(raceSel)}.` : 'Race cleared.')}>Set</button>
          </div>
        </div>
        <div class="tool">
          <h3>Side<Info>Free, and doesn't start the 7-day wait.</Info></h3>
          <div class="row">
            <select bind:value={sideSel}>
              <option value="">(not chosen yet)</option>
              {#each openSides() as x (x.id)}<option value={x.id}>{x.name}</option>{/each}
            </select>
            <button disabled={game.busy || sideSel === (c.side ?? '')} onclick={() => run('admin_set_side', { p_side: sideSel || null }, sideSel ? `Side set to ${sideName(sideSel)}.` : 'Side cleared.')}>Set</button>
          </div>
        </div>
        <div class="tool">
          <h3>Health</h3>
          <button disabled={game.busy} onclick={() => run('admin_heal', {}, 'Healed to full.')}>Heal to full</button>
        </div>
      </div>
      <AdminHeroMore charId={c.id} part="hero" />
      {:else if part === 'items'}
      <div class="tool stack">
        <div class="spread"><h3>Items ({hero.inventory.length})</h3>{#if hero.inventory.length > 8}<input type="search" placeholder="Search their items" bind:value={invQ} style="max-width:14rem" />{/if}</div>
        {#if hero.inventory.length === 0}<p class="muted">Empty bag.</p>{/if}
        <ul class="list">
          {#each hero.inventory.filter((e) => !invQ.trim() || e.name.toLowerCase().includes(invQ.trim().toLowerCase()) || e.item.slot.includes(invQ.trim().toLowerCase())) as e (e.id)}
            <li class="spread">
              <span class="inv">
                <ItemIcon e={e} size={28} />
                <span style="color:var(--{e.rarity ?? e.item.rarity})">{e.name}</span>
                <span class="muted small">
                  {e.item.slot}{e.equipped ? ', equipped' : ''}{e.max_durability ? `, ${e.durability}/${e.max_durability}` : ''}{bonusText(e) ? ` · ${bonusText(e)}` : ''}
                </span>
              </span>
              <button disabled={game.busy} onclick={() => takeItem(e)}>Take</button>
            </li>
          {/each}
        </ul>
      </div>
      {:else if part === 'account'}
      <div class="grid">
        <div class="tool">
          <h3>Password<Info>For players who forgot theirs. They log in with their hero name and this password.</Info></h3>
          {#if hero.is_guest}
            <p class="small muted">Guest: no login yet. They can save their hero in Settings.</p>
          {:else}
            <div class="row">
              <input type="text" autocomplete="off" placeholder="New password (8+)" bind:value={newPassword} />
              <button disabled={game.busy || newPassword.length < 8} onclick={setPassword}>Set</button>
            </div>
          {/if}
        </div>
        <div class="tool">
          <h3>Role</h3>
          <button disabled={game.busy || (hero.is_admin && c.id === game.me?.character.id)} onclick={toggleAdmin}>
            {hero.is_admin ? 'Remove admin' : 'Make admin'}
          </button>
        </div>
      </div>
      {:else}
        <ul class="list small">
          {#each hero.log as l (l.id)}<li><span class="muted">{when(l.created_at)}</span> {l.body}</li>{/each}
        </ul>
      {/if}
    </div>
  {/if}
  </div>
  {/if}

  {#if section === 'history'}
  <div class="panel stack">
    <div class="spread">
      <h3>Admin history</h3>
      <button class="link" onclick={loadHistory}>Refresh</button>
    </div>
    {#if history.length === 0}<p class="muted">Nothing yet.</p>{/if}
    <ul class="list small">
      {#each history as h (h.id)}
        <li><span class="muted">{when(h.created_at)}</span> <strong>{h.admin_name}</strong> → {h.target_name ?? '?'}: {h.detail}</li>
      {/each}
    </ul>
  </div>
  {/if}
</div>

<style>
  .list { list-style: none; margin: 0; padding: 0; }
  .list > li + li { margin-top: 0.35rem; }
  .hero-row { width: 100%; text-align: left; display: flex; gap: 0.6rem; align-items: baseline; flex-wrap: wrap; }
  .hero-row.active { border-color: var(--accent); }
  .head { padding-bottom: 0; }
  .duo { display: grid; grid-template-columns: minmax(0, 1fr); gap: 1rem; align-items: start; }
  @media (min-width: 1100px) {
    .duo.open { grid-template-columns: minmax(16rem, 22rem) minmax(0, 1fr); }
    .duo.open .find { max-height: calc(100dvh - 14rem); overflow-y: auto; }
  }
  @media (max-width: 1099px) { .duo.open .find { display: none; } }
  .dot { width: 0.55rem; height: 0.55rem; border-radius: 50%; background: #5fbf6a; display: inline-block; }
  .tag.guest { border-color: var(--line); color: var(--muted); }
  .tag { font-size: 0.75rem; border: 1px solid var(--accent); color: var(--accent); border-radius: 6px; padding: 0 0.35rem; margin-left: 0.4rem; }
  .grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(min(240px, 100%), 1fr)); gap: 0.75rem; }
  .tool { border: 1px solid var(--line); border-radius: 10px; padding: 0.75rem; }
  .tool input[type='number'] { width: 8rem; }
  .inv { display: inline-flex; gap: 0.5rem; align-items: center; flex-wrap: wrap; }
  label { display: inline-flex; gap: 0.35rem; align-items: center; }
</style>
